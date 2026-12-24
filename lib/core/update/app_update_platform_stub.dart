import 'app_update_models.dart';

bool get isAndroidSelfUpdaterSupported => false;

Future<InstalledAppVersion?> getInstalledAppVersion() async => null;

Future<bool> canRequestPackageInstalls() async => false;

Future<void> openInstallPermissionSettings() async {}

Future<AppReleaseInfo?> loadPendingMandatoryRelease(String updateDir) async =>
    null;

Future<void> savePendingMandatoryRelease(
  String updateDir,
  AppReleaseInfo release,
) async {}

Future<void> clearPendingMandatoryRelease(String updateDir) async {}

Future<String> downloadVerifiedUpdateFile({
  required String url,
  required String targetPath,
  required InstalledAppVersion installed,
  required bool expectApkMagic,
  String? expectedSha256,
  int? fallbackSizeBytes,
  required void Function(int receivedBytes, int totalBytes, double bytesPerSec)
      onProgress,
  required void Function() onVerifying,
}) async {
  throw UnsupportedError('In-app APK update is only supported on Android.');
}

Future<String> applyDeltaPatchAndVerify({
  required AppReleaseInfo release,
  required InstalledAppVersion installed,
  required String patchPath,
}) async {
  throw UnsupportedError('In-app APK update is only supported on Android.');
}

Future<void> launchApkInstaller(String apkPath) async {
  throw UnsupportedError('In-app APK update is only supported on Android.');
}
