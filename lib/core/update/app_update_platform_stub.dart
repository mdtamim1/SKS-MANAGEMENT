import 'app_update_models.dart';

bool get isAndroidSelfUpdaterSupported => false;

Future<InstalledAppVersion?> getInstalledAppVersion() async => null;

Future<bool> canRequestPackageInstalls() async => false;

Future<void> openInstallPermissionSettings() async {}

Future<String> downloadVerifiedApk({
  required AppReleaseInfo release,
  required InstalledAppVersion installed,
  required void Function(int receivedBytes, int totalBytes, double bytesPerSec)
      onProgress,
  required void Function() onVerifying,
}) async {
  throw UnsupportedError('In-app APK update is only supported on Android.');
}

Future<void> launchApkInstaller(String apkPath) async {
  throw UnsupportedError('In-app APK update is only supported on Android.');
}
