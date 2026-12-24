import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/sks_tokens.dart';
import '../../core/update/app_update_models.dart';
import '../../core/update/app_update_service.dart';
import '../../shared/widgets/sks_logo.dart';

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

/// Brief sleek brand lock while checking for required updates on cold boot.
class StartupUpdateCheckingScreen extends StatelessWidget {
  const StartupUpdateCheckingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [SksColors.inkNavy, Color(0xFF0E1B31), Color(0xFF14243D)],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SksLogo(size: 64, variant: SksLogoVariant.reversed),
                const SizedBox(height: 18),
                const Text(
                  'SKS MANAGEMENT',
                  style: TextStyle(
                    color: Color(0xFFFFFFFF),
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 18),
                const SizedBox(
                  width: 140,
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    color: Color(0xFFE2C27E),
                    backgroundColor: Color(0x33FFFFFF),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  isBn ? 'আপডেট যাচাই করা হচ্ছে...' : 'Checking for updates...',
                  style: const TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Unbypassable full-screen lock when a mandatory update exists.
class MandatoryUpdateBlockingScreen extends ConsumerWidget {
  const MandatoryUpdateBlockingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBn = Localizations.localeOf(context).languageCode == 'bn';
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [SksColors.inkNavy, Color(0xFF0B1628), Color(0xFF152642)],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SksLogo(size: 56, variant: SksLogoVariant.reversed),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x2AE2C27E),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0x88E2C27E),
                          ),
                        ),
                        child: Text(
                          isBn
                              ? 'বাধ্যতামূলক আপডেট • আনলক করতে আপডেট দিন'
                              : 'MANDATORY UPDATE REQUIRED',
                          style: const TextStyle(
                            color: Color(0xFFE2C27E),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const _UpdatePanelCard(mandatoryFullscreen: true),
                      const SizedBox(height: 14),
                      Text(
                        isBn
                            ? 'নিরাপত্তা ও হিসাবের মিল নিশ্চিত করতে এই আপডেট ছাড়া অ্যাপ খোলা যাবে না।'
                            : 'This update must be installed before opening the app.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0x99FFFFFF),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AndroidUpdateSheet extends StatelessWidget {
  const _AndroidUpdateSheet();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: SafeArea(
        top: false,
        child: _UpdatePanelCard(mandatoryFullscreen: false),
      ),
    );
  }
}

class _UpdatePanelCard extends ConsumerStatefulWidget {
  const _UpdatePanelCard({required this.mandatoryFullscreen});

  final bool mandatoryFullscreen;

  @override
  ConsumerState<_UpdatePanelCard> createState() => _UpdatePanelCardState();
}

class _UpdatePanelCardState extends ConsumerState<_UpdatePanelCard>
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

  String _fmtSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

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
    final isMandatory =
        widget.mandatoryFullscreen || (release?.isMandatory ?? false);

    final busy = prog.phase == AppUpdatePhase.downloading ||
        prog.phase == AppUpdatePhase.verifying ||
        prog.phase == AppUpdatePhase.patching;

    final effectiveBytes = release?.effectiveDownloadBytes;
    final deltaPatch = release?.deltaPatch;

    return PopScope(
      canPop: !isMandatory && !busy,
      child: Container(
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
                            ? 'v${installed?.versionName ?? '1.0.0'}  →  v${release.versionName} (${effectiveBytes != null ? _fmtSize(effectiveBytes) : 'APK'})'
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
            if (deltaPatch != null) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: p.positiveBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.positive.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.bolt_rounded, size: 16, color: p.positive),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        release?.fileSizeBytes != null
                            ? (isBn
                                ? 'স্মার্ট ডেল্টা আপডেট: ${_fmtSize(deltaPatch.patchSizeBytes)} (পূর্ণ অ্যাপ ${_fmtSize(release!.fileSizeBytes!)})'
                                : 'Smart Delta Update: ${_fmtSize(deltaPatch.patchSizeBytes)} (vs ${_fmtSize(release!.fileSizeBytes!)} full)')
                            : (isBn
                                ? 'স্মার্ট ডেল্টা আপডেট: ${_fmtSize(deltaPatch.patchSizeBytes)}'
                                : 'Smart Delta Update: ${_fmtSize(deltaPatch.patchSizeBytes)}'),
                        style: TextStyle(
                          color: p.positive,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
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
                prog.phase == AppUpdatePhase.verifying ||
                prog.phase == AppUpdatePhase.patching) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 8,
                  value: (prog.phase == AppUpdatePhase.verifying ||
                          prog.phase == AppUpdatePhase.patching)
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
                      prog.phase == AppUpdatePhase.patching
                          ? (isBn
                              ? 'স্মার্ট প্যাচ তৈরি হচ্ছে...'
                              : 'Applying delta patch...')
                          : prog.phase == AppUpdatePhase.verifying
                              ? (isBn
                                  ? 'ফাইল যাচাই হচ্ছে...'
                                  : 'Verifying file...')
                              : '${_fmtSize(prog.receivedBytes)}${prog.totalBytes > 0 ? ' / ${_fmtSize(prog.totalBytes)}' : ''}',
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
                    prog.phase == AppUpdatePhase.patching
                        ? 'PATCH'
                        : prog.phase == AppUpdatePhase.verifying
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
                      : 'Enable "Allow from this source" permission once to install the update.',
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
                  border: Border.all(color: p.negative.withValues(alpha: 0.5)),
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
                            final ctrl =
                                ref.read(appUpdateControllerProvider.notifier);
                            if (prog.phase ==
                                AppUpdatePhase.permissionRequired) {
                              await ctrl.openInstallPermissionSettings();
                            } else if (prog.phase == AppUpdatePhase.installing) {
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
                                : prog.phase == AppUpdatePhase.patching
                                    ? (isBn ? 'প্যাচ হচ্ছে...' : 'Patching...')
                                    : prog.phase ==
                                            AppUpdatePhase.permissionRequired
                                        ? (isBn
                                            ? 'অনুমতি দিন ও ইনস্টল'
                                            : 'Allow & Install')
                                        : prog.phase ==
                                                AppUpdatePhase.installing
                                            ? (isBn
                                                ? 'ইনস্টল করুন'
                                                : 'Install APK')
                                            : (isBn
                                                ? 'আপডেট ও ইনস্টল'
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
    );
  }
}
