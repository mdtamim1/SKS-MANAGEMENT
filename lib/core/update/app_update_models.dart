class InstalledAppVersion {
  const InstalledAppVersion({
    required this.versionCode,
    required this.versionName,
    required this.updateDir,
    this.abi = 'arm64-v8a',
    this.installedApkPath,
    this.apkSha256,
  });

  final int versionCode;
  final String versionName;
  final String updateDir;
  final String abi;
  final String? installedApkPath;
  final String? apkSha256;
}

class AppPatchInfo {
  const AppPatchInfo({
    required this.id,
    required this.abi,
    required this.fromVersionCode,
    required this.fromApkSha256,
    required this.patchUrl,
    required this.patchSha256,
    required this.patchSizeBytes,
  });

  final String id;
  final String abi;
  final int fromVersionCode;
  final String fromApkSha256;
  final String patchUrl;
  final String patchSha256;
  final int patchSizeBytes;

  factory AppPatchInfo.fromJson(Map<String, dynamic> j) => AppPatchInfo(
        id: j['id'].toString(),
        abi: (j['abi'] as String?) ?? 'arm64-v8a',
        fromVersionCode: (j['from_version_code'] as num).toInt(),
        fromApkSha256: (j['from_apk_sha256'] as String).toLowerCase(),
        patchUrl: j['patch_url'] as String,
        patchSha256: (j['patch_sha256'] as String).toLowerCase(),
        patchSizeBytes: (j['patch_size_bytes'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'abi': abi,
        'from_version_code': fromVersionCode,
        'from_apk_sha256': fromApkSha256,
        'patch_url': patchUrl,
        'patch_sha256': patchSha256,
        'patch_size_bytes': patchSizeBytes,
      };
}

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.id,
    this.abi = 'universal',
    required this.versionCode,
    required this.versionName,
    required this.apkUrl,
    this.sha256,
    this.fileSizeBytes,
    this.releaseNotes,
    this.isMandatory = false,
    this.publishedAt,
    this.deltaPatch,
  });

  final String id;
  final String abi;
  final int versionCode;
  final String versionName;
  final String apkUrl;
  final String? sha256;
  final int? fileSizeBytes;
  final String? releaseNotes;
  final bool isMandatory;
  final String? publishedAt;
  final AppPatchInfo? deltaPatch;

  bool get isDeltaAvailable => deltaPatch != null;
  int? get effectiveDownloadBytes => deltaPatch?.patchSizeBytes ?? fileSizeBytes;

  AppReleaseInfo copyWith({
    AppPatchInfo? deltaPatch,
    bool clearDelta = false,
  }) =>
      AppReleaseInfo(
        id: id,
        abi: abi,
        versionCode: versionCode,
        versionName: versionName,
        apkUrl: apkUrl,
        sha256: sha256,
        fileSizeBytes: fileSizeBytes,
        releaseNotes: releaseNotes,
        isMandatory: isMandatory,
        publishedAt: publishedAt,
        deltaPatch: clearDelta ? null : (deltaPatch ?? this.deltaPatch),
      );

  factory AppReleaseInfo.fromJson(Map<String, dynamic> j) => AppReleaseInfo(
        id: j['id'].toString(),
        abi: (j['abi'] as String?) ?? 'universal',
        versionCode: (j['version_code'] as num).toInt(),
        versionName: j['version_name'] as String,
        apkUrl: j['apk_url'] as String,
        sha256: (j['sha256'] as String?)?.toLowerCase(),
        fileSizeBytes: (j['file_size_bytes'] as num?)?.toInt(),
        releaseNotes: j['release_notes'] as String?,
        isMandatory: (j['is_mandatory'] as bool?) ?? false,
        publishedAt: j['published_at'] as String?,
        deltaPatch: j['delta_patch'] is Map<String, dynamic>
            ? AppPatchInfo.fromJson(j['delta_patch'] as Map<String, dynamic>)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'abi': abi,
        'version_code': versionCode,
        'version_name': versionName,
        'apk_url': apkUrl,
        'sha256': sha256,
        'file_size_bytes': fileSizeBytes,
        'release_notes': releaseNotes,
        'is_mandatory': isMandatory,
        'published_at': publishedAt,
        if (deltaPatch != null) 'delta_patch': deltaPatch!.toJson(),
      };
}

enum AppUpdatePhase {
  idle,
  checking,
  available,
  upToDate,
  downloading,
  verifying,
  patching,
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
    this.startupCheckDone = false,
    this.usingDeltaPatch = false,
  });

  final AppUpdatePhase phase;
  final InstalledAppVersion? installed;
  final AppReleaseInfo? availableRelease;
  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final String? downloadedApkPath;
  final String? errorMessage;
  final bool startupCheckDone;
  final bool usingDeltaPatch;

  double? get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;

  bool get isMandatoryLocked =>
      availableRelease != null &&
      availableRelease!.isMandatory &&
      installed != null &&
      availableRelease!.versionCode > installed!.versionCode;

  AppUpdateProgress copyWith({
    AppUpdatePhase? phase,
    InstalledAppVersion? installed,
    AppReleaseInfo? availableRelease,
    int? receivedBytes,
    int? totalBytes,
    double? bytesPerSecond,
    String? downloadedApkPath,
    String? errorMessage,
    bool? startupCheckDone,
    bool? usingDeltaPatch,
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
        startupCheckDone: startupCheckDone ?? this.startupCheckDone,
        usingDeltaPatch: usingDeltaPatch ?? this.usingDeltaPatch,
      );
}
