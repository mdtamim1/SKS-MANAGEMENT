import 'dart:io';

import 'package:flutter/services.dart';

import 'app_update_models.dart';

const _channel = MethodChannel('sks_management/app_updater');

bool get isAndroidSelfUpdaterSupported => Platform.isAndroid;

Future<InstalledAppVersion?> getInstalledAppVersion() async {
  if (!Platform.isAndroid) return null;
  final raw = await _channel.invokeMapMethod<String, dynamic>(
    'getAppVersionInfo',
  );
  if (raw == null) return null;
  return InstalledAppVersion(
    versionCode: (raw['versionCode'] as num).toInt(),
    versionName: raw['versionName'] as String,
    updateDir: raw['updateDir'] as String,
  );
}

Future<bool> canRequestPackageInstalls() async {
  if (!Platform.isAndroid) return false;
  return (await _channel.invokeMethod<bool>('canRequestPackageInstalls')) ??
      false;
}

Future<void> openInstallPermissionSettings() async {
  if (!Platform.isAndroid) return;
  await _channel.invokeMethod<void>('openInstallPermissionSettings');
}

Future<String> downloadVerifiedApk({
  required AppReleaseInfo release,
  required InstalledAppVersion installed,
  required void Function(int receivedBytes, int totalBytes, double bytesPerSec)
      onProgress,
  required void Function() onVerifying,
}) async {
  final dir = Directory(installed.updateDir);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }

  // Clean previous cached APK files before downloading the latest version.
  await for (final entity in dir.list()) {
    if (entity is File && entity.path.endsWith('.apk')) {
      try {
        await entity.delete();
      } catch (_) {}
    }
  }

  final targetPath = '${dir.path}/sks-v${release.versionCode}.apk';
  final partPath = '$targetPath.part';
  final partFile = File(partPath);
  if (await partFile.exists()) {
    await partFile.delete();
  }

  final uri = Uri.parse(release.apkUrl);
  if (uri.scheme != 'https') {
    throw const FormatException('Update URL must use HTTPS.');
  }

  final client = HttpClient()
    ..autoUncompress = false
    ..connectionTimeout = const Duration(seconds: 20);

  try {
    final req = await client.getUrl(uri);
    req.followRedirects = true;
    req.maxRedirects = 8;
    req.headers.set(
      HttpHeaders.acceptHeader,
      'application/vnd.android.package-archive, application/octet-stream',
    );
    req.headers.set(
      HttpHeaders.userAgentHeader,
      'SKS-MANAGEMENT-Android/${installed.versionCode}',
    );

    final resp = await req.close();
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw HttpException(
        'Download failed (HTTP ${resp.statusCode})',
        uri: uri,
      );
    }

    final expectedTotal = resp.contentLength > 0
        ? resp.contentLength
        : (release.fileSizeBytes ?? 0);

    var received = 0;
    var windowBytes = 0;
    var speedBps = 0.0;
    var lastTick = DateTime.now();
    final headerCheck = <int>[];

    final sink = partFile.openWrite();
    try {
      await for (final chunk in resp) {
        if (headerCheck.length < 2) {
          for (final b in chunk) {
            if (headerCheck.length < 2) headerCheck.add(b);
          }
        }
        sink.add(chunk);
        received += chunk.length;
        windowBytes += chunk.length;

        final now = DateTime.now();
        final elapsedMs = now.difference(lastTick).inMilliseconds;
        if (elapsedMs >= 250) {
          speedBps = (windowBytes * 1000.0) / elapsedMs;
          windowBytes = 0;
          lastTick = now;
          onProgress(received, expectedTotal, speedBps);
        }
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    onProgress(received, expectedTotal > 0 ? expectedTotal : received, speedBps);

    onVerifying();
    if (received < 1024 * 100 ||
        headerCheck.length < 2 ||
        headerCheck[0] != 0x50 ||
        headerCheck[1] != 0x4B) {
      await partFile.delete();
      throw const FormatException('Downloaded file is not a valid APK package.');
    }

    final expectedSha = release.sha256?.trim().toLowerCase();
    if (expectedSha != null && expectedSha.isNotEmpty) {
      final actualSha = (await _channel.invokeMethod<String>(
        'sha256File',
        {'path': partPath},
      ))
          ?.trim()
          .toLowerCase();
      if (actualSha != expectedSha) {
        await partFile.delete();
        throw const FormatException(
          'APK checksum verification failed. Please retry.',
        );
      }
    }

    final finalFile = File(targetPath);
    if (await finalFile.exists()) {
      await finalFile.delete();
    }
    await partFile.rename(targetPath);
    return targetPath;
  } finally {
    client.close(force: true);
  }
}

Future<void> launchApkInstaller(String apkPath) async {
  await _channel.invokeMethod<void>('installApk', {'path': apkPath});
}
