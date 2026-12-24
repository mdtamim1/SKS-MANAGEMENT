import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_controller.dart';
import 'app_update_models.dart';
import 'app_update_platform_stub.dart'
    if (dart.library.io) 'app_update_platform_io.dart' as platform;

class AppUpdateController extends Notifier<AppUpdateProgress> {
  bool _autoPromptedOnce = false;

  @override
  AppUpdateProgress build() => const AppUpdateProgress();

  bool get isSupported => platform.isAndroidSelfUpdaterSupported;
  bool get hasAutoPrompted => _autoPromptedOnce;
  void markAutoPrompted() => _autoPromptedOnce = true;

  Future<AppReleaseInfo?> checkForUpdate({bool silent = true}) async {
    if (!platform.isAndroidSelfUpdaterSupported) return null;

    if (!silent) {
      state = state.copyWith(
        phase: AppUpdatePhase.checking,
        errorMessage: null,
      );
    }

    try {
      final installed = await platform.getInstalledAppVersion();
      if (installed == null) return null;

      final client = ref.read(supabaseClientProvider);
      final rows = await client
          .from('app_releases')
          .select()
          .eq('platform', 'android')
          .eq('is_active', true)
          .order('version_code', ascending: false)
          .limit(1);

      if (rows.isEmpty) {
        state = AppUpdateProgress(
          phase: AppUpdatePhase.upToDate,
          installed: installed,
        );
        return null;
      }

      final latest = AppReleaseInfo.fromJson(rows.first);
      if (latest.versionCode > installed.versionCode) {
        state = AppUpdateProgress(
          phase: AppUpdatePhase.available,
          installed: installed,
          availableRelease: latest,
        );
        return latest;
      }

      state = AppUpdateProgress(
        phase: AppUpdatePhase.upToDate,
        installed: installed,
      );
      return null;
    } catch (e) {
      if (!silent) {
        state = state.copyWith(
          phase: AppUpdatePhase.error,
          errorMessage: e.toString(),
        );
      }
      return null;
    }
  }

  Future<void> downloadAndInstall() async {
    final release = state.availableRelease;
    final installed =
        state.installed ?? await platform.getInstalledAppVersion();
    if (release == null || installed == null) return;

    state = state.copyWith(
      phase: AppUpdatePhase.downloading,
      installed: installed,
      receivedBytes: 0,
      totalBytes: release.fileSizeBytes ?? 0,
      bytesPerSecond: 0,
      errorMessage: null,
    );

    try {
      final apkPath = await platform.downloadVerifiedApk(
        release: release,
        installed: installed,
        onProgress: (received, total, bps) {
          state = state.copyWith(
            phase: AppUpdatePhase.downloading,
            receivedBytes: received,
            totalBytes: total,
            bytesPerSecond: bps,
          );
        },
        onVerifying: () {
          state = state.copyWith(phase: AppUpdatePhase.verifying);
        },
      );

      state = state.copyWith(downloadedApkPath: apkPath);
      await _triggerInstall(apkPath);
    } catch (e) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> resumeInstallAfterPermission() async {
    final path = state.downloadedApkPath;
    if (path == null) return;
    await _triggerInstall(path);
  }

  Future<void> openInstallPermissionSettings() async {
    await platform.openInstallPermissionSettings();
  }

  Future<void> _triggerInstall(String apkPath) async {
    final allowed = await platform.canRequestPackageInstalls();
    if (!allowed) {
      state = state.copyWith(
        phase: AppUpdatePhase.permissionRequired,
        downloadedApkPath: apkPath,
      );
      return;
    }
    state = state.copyWith(
      phase: AppUpdatePhase.installing,
      downloadedApkPath: apkPath,
    );
    await platform.launchApkInstaller(apkPath);
  }
}

final appUpdateControllerProvider =
    NotifierProvider<AppUpdateController, AppUpdateProgress>(
  AppUpdateController.new,
);
