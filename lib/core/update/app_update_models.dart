class InstalledAppVersion {
  const InstalledAppVersion({
    required this.versionCode,
    required this.versionName,
    required this.updateDir,
  });

  final int versionCode;
  final String versionName;
  final String updateDir;
}

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.id,
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    this.sha256,
    this.fileSizeBytes,
    this.releaseNotes,
    this.isMandatory = false,
    this.publishedAt,
  });

  final String id;
  final int versionCode;
  final String versionName;
  final String apkUrl;
  final String? sha256;
  final int? fileSizeBytes;
  final String? releaseNotes;
  final bool isMandatory;
  final String? publishedAt;

  factory AppReleaseInfo.fromJson(Map<String, dynamic> j) => AppReleaseInfo(
        id: j['id'].toString(),
        versionCode: (j['version_code'] as num).toInt(),
        versionName: j['version_name'] as String,
        apkUrl: j['apk_url'] as String,
        sha256: j['sha256'] as String?,
        fileSizeBytes: (j['file_size_bytes'] as num?)?.toInt(),
        releaseNotes: j['release_notes'] as String?,
        isMandatory: (j['is_mandatory'] as bool?) ?? false,
        publishedAt: j['published_at'] as String?,
      );
}

enum AppUpdatePhase {
  idle,
  checking,
  available,
  upToDate,
  downloading,
  verifying,
  permissionRequired,
  installing,
  error,
}

class AppUpdateProgress {
  const AppUpdateProgress({
    this.phase = AppUpdatePhase.idle,
    this.installed,
    this.availableRelease,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.bytesPerSecond = 0,
    this.downloadedApkPath,
    this.errorMessage,
  });

  final AppUpdatePhase phase;
  final InstalledAppVersion? installed;
  final AppReleaseInfo? availableRelease;
  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final String? downloadedApkPath;
  final String? errorMessage;

  double? get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;

  AppUpdateProgress copyWith({
    AppUpdatePhase? phase,
    InstalledAppVersion? installed,
    AppReleaseInfo? availableRelease,
    int? receivedBytes,
    int? totalBytes,
    double? bytesPerSecond,
    String? downloadedApkPath,
    String? errorMessage,
  }) =>
      AppUpdateProgress(
        phase: phase ?? this.phase,
        installed: installed ?? this.installed,
        availableRelease: availableRelease ?? this.availableRelease,
        receivedBytes: receivedBytes ?? this.receivedBytes,
        totalBytes: totalBytes ?? this.totalBytes,
        bytesPerSecond: bytesPerSecond ?? this.bytesPerSecond,
        downloadedApkPath: downloadedApkPath ?? this.downloadedApkPath,
        errorMessage: errorMessage,
      );
}
