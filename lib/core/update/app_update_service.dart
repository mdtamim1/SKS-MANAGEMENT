import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../auth/auth_controller.dart';
import 'app_update_models.dart';
import 'app_update_platform_stub.dart'
    if (dart.library.io) 'app_update_platform_io.dart' as platform;

/// Selects the highest-version release, preferring [preferredAbi] on version ties.
AppReleaseInfo? selectBestAndroidRelease(
  List<dynamic> rows, {
  String preferredAbi = 'arm64-v8a',
  int minExclusiveVersionCode = 0,
}) {
  if (rows.isEmpty) return null;
  final parsed = rows
      .whereType<Map<String, dynamic>>()
      .map(AppReleaseInfo.fromJson)
      .where((r) => r.versionCode > minExclusiveVersionCode)
      .toList();
  if (parsed.isEmpty) return null;

  parsed.sort((a, b) {
    final vcCmp = b.versionCode.compareTo(a.versionCode);
    if (vcCmp != 0) return vcCmp;
    final aExact = a.abi == preferredAbi ? 0 : 1;
    final bExact = b.abi == preferredAbi ? 0 : 1;
    return aExact.compareTo(bExact);
  });
  return parsed.first;
}

/// Fetches the latest active Android APK metadata from `public.app_releases`.
Future<AppReleaseInfo?> fetchLatestAndroidRelease(
  SupabaseClient client, {
  String preferredAbi = 'arm64-v8a',
  int minExclusiveVersionCode = 0,
}) async {
  final rows = await client
      .from('app_releases')
      .select()
      .eq('platform', 'android')
      .eq('is_active', true)
      .inFilter('abi', [preferredAbi, 'universal'])
      .order('version_code', ascending: false)
      .limit(8);

  return selectBestAndroidRelease(
    rows,
    preferredAbi: preferredAbi,
    minExclusiveVersionCode: minExclusiveVersionCode,
  );
}

class AppUpdateController extends Notifier<AppUpdateProgress> {
  bool _autoPromptedOnce = false;

  @override
  AppUpdateProgress build() => AppUpdateProgress(
        startupCheckDone: !platform.isAndroidSelfUpdaterSupported,
      );

  bool get isSupported => platform.isAndroidSelfUpdaterSupported;
  bool get hasAutoPrompted => _autoPromptedOnce;
  void markAutoPrompted() => _autoPromptedOnce = true;

  Future<AppReleaseInfo?> checkForUpdate({bool silent = true}) async {
    if (!platform.isAndroidSelfUpdaterSupported) {
      state = state.copyWith(startupCheckDone: true);
      return null;
    }

    if (!silent) {
      state = state.copyWith(
        phase: AppUpdatePhase.checking,
        errorMessage: null,
      );
    }

    InstalledAppVersion? installed;
    AppReleaseInfo? cachedMandatory;

    try {
      installed = await platform.getInstalledAppVersion();
      if (installed == null) {
        state = state.copyWith(startupCheckDone: true);
        return null;
      }

      cachedMandatory =
          await platform.loadPendingMandatoryRelease(installed.updateDir);
      if (cachedMandatory != null &&
          cachedMandatory.versionCode <= installed.versionCode) {
        await platform.clearPendingMandatoryRelease(installed.updateDir);
        cachedMandatory = null;
      }

      final client = ref.read(supabaseClientProvider);
      var latest = await fetchLatestAndroidRelease(
        client,
        preferredAbi: installed.abi,
        minExclusiveVersionCode: installed.versionCode,
      );
      if (latest == null) {
        await platform.clearPendingMandatoryRelease(installed.updateDir);
        state = AppUpdateProgress(
          phase: AppUpdatePhase.upToDate,
          installed: installed,
          startupCheckDone: true,
        );
        return null;
      }

      // Attach binary delta patch if an exact match exists for this installed APK.
      if (installed.apkSha256 != null && installed.apkSha256!.isNotEmpty) {
        final patchRows = await client
            .from('app_release_patches')
            .select()
            .eq('release_id', latest.id)
            .eq('from_apk_sha256', installed.apkSha256!)
            .limit(1);
        if (patchRows.isNotEmpty) {
          latest = latest.copyWith(
            deltaPatch: AppPatchInfo.fromJson(patchRows.first),
          );
        }
      }

      if (latest.isMandatory) {
        await platform.savePendingMandatoryRelease(installed.updateDir, latest);
      } else {
        await platform.clearPendingMandatoryRelease(installed.updateDir);
      }

      state = AppUpdateProgress(
        phase: AppUpdatePhase.available,
        installed: installed,
        availableRelease: latest,
        totalBytes: latest.effectiveDownloadBytes ?? 0,
        startupCheckDone: true,
        usingDeltaPatch: latest.deltaPatch != null,
      );
      return latest;
    } catch (e) {
      if (cachedMandatory != null &&
          installed != null &&
          cachedMandatory.isMandatory &&
          cachedMandatory.versionCode > installed.versionCode) {
        state = AppUpdateProgress(
          phase: AppUpdatePhase.available,
          installed: installed,
          availableRelease: cachedMandatory,
          totalBytes: cachedMandatory.effectiveDownloadBytes ?? 0,
          startupCheckDone: true,
          usingDeltaPatch: cachedMandatory.deltaPatch != null,
        );
        return cachedMandatory;
      }

      if (!silent) {
        state = state.copyWith(
          phase: AppUpdatePhase.error,
          installed: installed,
          errorMessage: e.toString(),
          startupCheckDone: true,
        );
      } else {
        state = state.copyWith(
          installed: installed,
          startupCheckDone: true,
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

    final patch = release.deltaPatch;
    final useDelta = patch != null;

    state = state.copyWith(
      phase: AppUpdatePhase.downloading,
      installed: installed,
      receivedBytes: 0,
      totalBytes: useDelta
          ? patch.patchSizeBytes
          : (release.fileSizeBytes ?? 0),
      bytesPerSecond: 0,
      usingDeltaPatch: useDelta,
      errorMessage: null,
    );

    try {
      String finalApkPath;
      if (useDelta) {
        try {
          final patchTarget =
              '${installed.updateDir}/patch-v${release.versionCode}.bsdiff';
          final downloadedPatchPath = await platform.downloadVerifiedUpdateFile(
            url: patch.patchUrl,
            targetPath: patchTarget,
            installed: installed,
            expectApkMagic: false,
            expectedSha256: patch.patchSha256,
            fallbackSizeBytes: patch.patchSizeBytes,
            onProgress: (received, total, bps) {
              state = state.copyWith(
                phase: AppUpdatePhase.downloading,
                receivedBytes: received,
                totalBytes: total,
                bytesPerSecond: bps,
                usingDeltaPatch: true,
              );
            },
            onVerifying: () {
              state = state.copyWith(
                phase: AppUpdatePhase.verifying,
                usingDeltaPatch: true,
              );
            },
          );

          state = state.copyWith(
            phase: AppUpdatePhase.patching,
            usingDeltaPatch: true,
          );
          finalApkPath = await platform.applyDeltaPatchAndVerify(
            release: release,
            installed: installed,
            patchPath: downloadedPatchPath,
          );
        } catch (_) {
          // Seamless fallback to full split APK if device APK cannot be patched.
          finalApkPath = await _downloadFullApk(release, installed);
        }
      } else {
        finalApkPath = await _downloadFullApk(release, installed);
      }

      state = state.copyWith(downloadedApkPath: finalApkPath);
      await _triggerInstall(finalApkPath);
    } catch (e) {
      state = state.copyWith(
        phase: AppUpdatePhase.error,
        errorMessage: e.toString(),
      );
    }
  }

  Future<String> _downloadFullApk(
    AppReleaseInfo release,
    InstalledAppVersion installed,
  ) {
    state = state.copyWith(
      phase: AppUpdatePhase.downloading,
      receivedBytes: 0,
      totalBytes: release.fileSizeBytes ?? 0,
      bytesPerSecond: 0,
      usingDeltaPatch: false,
      errorMessage: null,
    );
    return platform.downloadVerifiedUpdateFile(
      url: release.apkUrl,
      targetPath: '${installed.updateDir}/sks-v${release.versionCode}.apk',
      installed: installed,
      expectApkMagic: true,
      expectedSha256: release.sha256,
      fallbackSizeBytes: release.fileSizeBytes,
      onProgress: (received, total, bps) {
        state = state.copyWith(
          phase: AppUpdatePhase.downloading,
          receivedBytes: received,
          totalBytes: total,
          bytesPerSecond: bps,
          usingDeltaPatch: false,
        );
      },
      onVerifying: () {
        state = state.copyWith(
          phase: AppUpdatePhase.verifying,
          usingDeltaPatch: false,
        );
      },
    );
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

/// Public active release feed used by Web Login "Download Our Apps" CTA.
final latestAndroidReleaseProvider = FutureProvider<AppReleaseInfo?>((ref) async {
  try {
    final client = ref.read(supabaseClientProvider);
    return await fetchLatestAndroidRelease(client);
  } catch (_) {
    return null;
  }
});
