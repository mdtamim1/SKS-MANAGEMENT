import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'app_update_models.dart';

const _channel = MethodChannel('sks_management/app_updater');
const _lockFileName = 'pending_mandatory_release.json';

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
    abi: (raw['abi'] as String?) ?? 'arm64-v8a',
    installedApkPath: raw['installedApkPath'] as String?,
    apkSha256: (raw['installedApkSha256'] as String?)?.toLowerCase(),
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

Future<AppReleaseInfo?> loadPendingMandatoryRelease(String updateDir) async {
  if (!Platform.isAndroid) return null;
  try {
    final file = File('$updateDir/$_lockFileName');
    if (!await file.exists()) return null;
    final jsonMap = jsonDecode(await file.readAsString());
    if (jsonMap is! Map<String, dynamic>) return null;
    return AppReleaseInfo.fromJson(jsonMap);
  } catch (_) {
    return null;
  }
}

Future<void> savePendingMandatoryRelease(
  String updateDir,
  AppReleaseInfo release,
) async {
  if (!Platform.isAndroid) return;
  try {
    final dir = Directory(updateDir);
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File('$updateDir/$_lockFileName');
    await file.writeAsString(jsonEncode(release.toJson()), flush: true);
  } catch (_) {}
}

Future<void> clearPendingMandatoryRelease(String updateDir) async {
  if (!Platform.isAndroid) return;
  try {
    final file = File('$updateDir/$_lockFileName');
    if (await file.exists()) await file.delete();
  } catch (_) {}
}

Future<void> cleanupStaleUpdateFiles(String updateDir) async {
  final dir = Directory(updateDir);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
    return;
  }
  await for (final entity in dir.list()) {
    if (entity is File &&
        (entity.path.endsWith('.apk') ||
            entity.path.endsWith('.bsdiff') ||
            entity.path.endsWith('.part'))) {
      try {
        await entity.delete();
      } catch (_) {}
    }
  }
}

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
  await cleanupStaleUpdateFiles(installed.updateDir);

  final partPath = '$targetPath.part';
  final partFile = File(partPath);
  if (await partFile.exists()) {
    await partFile.delete();
  }

  final uri = Uri.parse(url);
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
        : (fallbackSizeBytes ?? 0);

    var received = 0;
    var windowBytes = 0;
    var speedBps = 0.0;
    var lastTick = DateTime.now();
    final headerCheck = <int>[];

    final sink = partFile.openWrite();
    try {
      await for (final chunk in resp) {
        if (headerCheck.length < 8) {
          for (final b in chunk) {
            if (headerCheck.length < 8) headerCheck.add(b);
          }
        }
        sink.add(chunk);
        received += chunk.length;
        windowBytes += chunk.length;

        final now = DateTime.now();
        final elapsedMs = now.difference(lastTick).inMilliseconds;
        if (elapsedMs >= 220) {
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

    if (expectApkMagic) {
      if (received < 1024 * 100 ||
          headerCheck.length < 2 ||
          headerCheck[0] != 0x50 ||
          headerCheck[1] != 0x4B) {
        await partFile.delete();
        throw const FormatException(
          'Downloaded file is not a valid APK package.',
        );
      }
    } else {
      const bsdiffMagic = [0x42, 0x53, 0x44, 0x49, 0x46, 0x46, 0x34, 0x30];
      final validPatch = headerCheck.length >= 8 &&
          List.generate(8, (i) => headerCheck[i] == bsdiffMagic[i])
              .every((ok) => ok);
      if (!validPatch) {
        await partFile.delete();
        throw const FormatException(
          'Downloaded patch does not have a valid BSDIFF40 header.',
        );
      }
    }

    final cleanSha = expectedSha256?.trim().toLowerCase();
    if (cleanSha != null && cleanSha.isNotEmpty) {
      final actualSha = (await _channel.invokeMethod<String>(
        'sha256File',
        {'path': partPath},
      ))
          ?.trim()
          .toLowerCase();
      if (actualSha != cleanSha) {
        await partFile.delete();
        throw const FormatException(
          'Update file checksum verification failed. Please retry.',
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

Future<String> applyDeltaPatchAndVerify({
  required AppReleaseInfo release,
  required InstalledAppVersion installed,
  required String patchPath,
}) async {
  final outApkPath = '${installed.updateDir}/sks-v${release.versionCode}.apk';
  final patchFile = File(patchPath);

  final actualApkSha = (await _channel.invokeMethod<String>(
    'applyBsdiffPatch',
    {
      'oldApkPath': installed.installedApkPath,
      'patchPath': patchPath,
      'outApkPath': outApkPath,
    },
  ))
      ?.trim()
      .toLowerCase();

  try {
    if (await patchFile.exists()) await patchFile.delete();
  } catch (_) {}

  final expectedSha = release.sha256?.trim().toLowerCase();
  if (expectedSha != null &&
      expectedSha.isNotEmpty &&
      actualApkSha != expectedSha) {
    final outFile = File(outApkPath);
    if (await outFile.exists()) await outFile.delete();
    throw const FormatException('Reconstructed APK checksum mismatch.');
  }
  return outApkPath;
}

Future<void> launchApkInstaller(String apkPath) async {
  await _channel.invokeMethod<void>('installApk', {'path': apkPath});
}
