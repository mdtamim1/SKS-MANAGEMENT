import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/sks_tokens.dart';
import '../../core/update/app_update_models.dart';
import '../../core/update/app_update_service.dart';

/// Shows the Android in-app update dialog & live high-speed downloader.
Future<void> showAndroidUpdateSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: const Color(0x00000000),
    builder: (_) => const _AndroidUpdateSheet(),
  );
}

class _AndroidUpdateSheet extends ConsumerStatefulWidget {
  const _AndroidUpdateSheet();

  @override
  ConsumerState<_AndroidUpdateSheet> createState() =>
      _AndroidUpdateSheetState();
}

class _AndroidUpdateSheetState extends ConsumerState<_AndroidUpdateSheet>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final prog = ref.read(appUpdateControllerProvider);
      if (prog.phase == AppUpdatePhase.permissionRequired) {
        ref
            .read(appUpdateControllerProvider.notifier)
            .resumeInstallAfterPermission();
      }
    }
  }

  String _fmtMb(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

  String _fmtSpeed(double bps) {
    if (bps <= 0) return 'Starting...';
    final mbps = bps / (1024 * 1024);
    if (mbps >= 1) return '${mbps.toStringAsFixed(1)} MB/s';
    final kbps = bps / 1024;
    return '${kbps.toStringAsFixed(0)} KB/s';
  }

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    final prog = ref.watch(appUpdateControllerProvider);
    final release = prog.availableRelease;
    final installed = prog.installed;
    final isMandatory = release?.isMandatory ?? false;

    final busy = prog.phase == AppUpdatePhase.downloading ||
        prog.phase == AppUpdatePhase.verifying;

    return PopScope(
      canPop: !isMandatory && !busy,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: p.brass.withValues(alpha: 0.65), width: 1.4),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D000000),
              blurRadius: 28,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE2C27E), Color(0xFF9A7B3F)],
                      ),
                    ),
                    child: const Icon(
                      Icons.system_update_rounded,
                      color: SksColors.inkNavy,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isBn
                              ? 'অ্যাপের নতুন আপডেট এসেছে'
                              : 'New App Update Available',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          release != null
                              ? 'v${installed?.versionName ?? '1.0.0'}  →  v${release.versionName} (${release.fileSizeBytes != null ? _fmtMb(release.fileSizeBytes!) : 'APK'})'
                              : (isBn ? 'আপডেট যাচাই হচ্ছে...' : 'Checking update...'),
                          style: TextStyle(
                            color: p.brass,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (release?.releaseNotes != null &&
                  release!.releaseNotes!.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.surfaceAlt,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    release.releaseNotes!,
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
              if (prog.phase == AppUpdatePhase.downloading ||
                  prog.phase == AppUpdatePhase.verifying) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: prog.phase == AppUpdatePhase.verifying
                        ? null
                        : prog.fraction,
                    color: p.brass,
                    backgroundColor: p.surfaceAlt,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        prog.phase == AppUpdatePhase.verifying
                            ? (isBn ? 'ফাইল যাচাই হচ্ছে...' : 'Verifying APK...')
                            : '${_fmtMb(prog.receivedBytes)}${prog.totalBytes > 0 ? ' / ${_fmtMb(prog.totalBytes)}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      prog.phase == AppUpdatePhase.verifying
                          ? 'SHA-256'
                          : _fmtSpeed(prog.bytesPerSecond),
                      style: TextStyle(
                        color: p.brass,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
              if (prog.phase == AppUpdatePhase.permissionRequired) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.warningBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.warning.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    isBn
                        ? 'আপডেট ইনস্টল করতে ফোনের "Install unknown apps" অনুমতি অন করে দিন।'
                        : 'Enable "Allow from this source" permission once to install the downloaded update.',
                    style: TextStyle(color: p.warning, fontSize: 12.5),
                  ),
                ),
              ],
              if (prog.phase == AppUpdatePhase.error &&
                  prog.errorMessage != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.negativeBg,
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: p.negative.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    prog.errorMessage!,
                    style: TextStyle(color: p.negative, fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  if (!isMandatory && !busy)
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 14,
                          ),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(isBn ? 'পরে' : 'Later'),
                        ),
                      ),
                    ),
                  if (!isMandatory && !busy) const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 14,
                        ),
                      ),
                      onPressed: busy
                          ? null
                          : () async {
                              HapticFeedback.mediumImpact();
                              final ctrl = ref.read(
                                  appUpdateControllerProvider.notifier);
                              if (prog.phase ==
                                  AppUpdatePhase.permissionRequired) {
                                await ctrl.openInstallPermissionSettings();
                              } else if (prog.phase ==
                                  AppUpdatePhase.installing) {
                                await ctrl.resumeInstallAfterPermission();
                              } else {
                                await ctrl.downloadAndInstall();
                              }
                            },
                      icon: Icon(
                        prog.phase == AppUpdatePhase.permissionRequired
                            ? Icons.security_update_good_rounded
                            : Icons.download_rounded,
                        size: 18,
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          prog.phase == AppUpdatePhase.downloading
                              ? (isBn ? 'ডাউনলোড হচ্ছে...' : 'Downloading...')
                              : prog.phase == AppUpdatePhase.verifying
                                  ? (isBn ? 'যাচাই হচ্ছে...' : 'Verifying...')
                                  : prog.phase ==
                                          AppUpdatePhase.permissionRequired
                                      ? (isBn
                                          ? 'অনুমতি দিন ও ইনস্টল'
                                          : 'Allow & Install')
                                      : prog.phase == AppUpdatePhase.installing
                                          ? (isBn ? 'ইনস্টল করুন' : 'Install APK')
                                          : (isBn
                                              ? 'ডাউনলোড ও ইনস্টল'
                                              : 'Download & Install'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
