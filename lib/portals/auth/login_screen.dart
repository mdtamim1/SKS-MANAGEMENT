import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/theme/sks_tokens.dart';
import '../../core/update/apk_web_download_stub.dart'
    if (dart.library.js_interop) '../../core/update/apk_web_download_web.dart'
    as apk_dl;
import '../../core/update/app_update_models.dart';
import '../../core/update/app_update_service.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/tactile_3d_card.dart';

/// Clean Single-Operator Login screen (Login-only, zero public sign-up, zero portal split).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.errorMessage});

  final String? errorMessage;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _downloadingApp = false;
  String? _localError;

  static const _fallbackReleasesUrl =
      'https://github.com/mdtamim1/SKS-MANAGEMENT/releases/latest';

  Future<void> _downloadAndroidApp(AppReleaseInfo? cachedRelease) async {
    if (_downloadingApp) return;
    setState(() => _downloadingApp = true);
    try {
      var release = cachedRelease;
      release ??= await ref
          .refresh(latestAndroidReleaseProvider.future)
          .timeout(const Duration(seconds: 4), onTimeout: () => null);

      if (release != null) {
        apk_dl.triggerBrowserUrlDownload(
          release.apkUrl,
          downloadFilename:
              'sks-management-v${release.versionName}-${release.abi}.apk',
        );
      } else {
        apk_dl.triggerBrowserUrlDownload(_fallbackReleasesUrl);
      }

      if (mounted) {
        final isBn = Localizations.localeOf(context).languageCode == 'bn';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              release != null
                  ? (isBn
                      ? 'SKS MANAGEMENT v${release.versionName} APK ডাউনলোড শুরু হয়েছে...'
                      : 'Downloading SKS MANAGEMENT v${release.versionName} APK...')
                  : (isBn
                      ? 'অ্যাপ ডাউনলোড পেজ খোলা হয়েছে।'
                      : 'Opened latest Android APK releases page.'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingApp = false);
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _localError = null);
    await ref.read(authControllerProvider.notifier).signInUnified(
          email: _emailCtrl.text.trim(),
          password: _passwordCtrl.text,
        );
  }

  Future<void> _showForgotPasswordDialog() async {
    final resetEmailCtrl = TextEditingController(text: _emailCtrl.text.trim());
    final sent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Operator Password'),
        content: TextField(
          controller: resetEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Operator Email',
            hintText: 'admin@sksmedia.com',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final e = resetEmailCtrl.text.trim();
              if (e.isEmpty || !e.contains('@')) return;
              await ref.read(authRepositoryProvider).sendPasswordReset(e);
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );
    resetEmailCtrl.dispose();
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password reset email dispatched if registered.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final p = SksPalette.of(context);
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;
    final errorMsg =
        _localError ??
        widget.errorMessage ??
        (authState is AuthSignedOut ? authState.errorMessage : null);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                children: [
                  const SksLogo(size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.appTitle,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          l10n.phaseNoticeBody,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dark / Light',
                    onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
                    icon: const Icon(Icons.contrast_outlined, size: 19),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => ref.read(localeProvider.notifier).toggle(),
                    child: Text(l10n.languageSwitch),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Tactile3dCard(
                      padding: const EdgeInsets.all(28),
                      borderColor: p.brass.withValues(alpha: 0.45),
                      front: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: SksColors.inkNavy,
                                    borderRadius: BorderRadius.circular(
                                      SksSpacing.radiusMd,
                                    ),
                                    border: Border.all(
                                      color: p.brass.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  padding: const EdgeInsets.all(8),
                                  child: const SksLogo(
                                    size: 28,
                                    variant: SksLogoVariant.reversed,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        l10n.signInAction,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      Text(
                                        'Single-Operator Control • Google Auth 2FA',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: p.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            if (errorMsg != null && errorMsg.isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: p.negativeBg,
                                  borderRadius:
                                      BorderRadius.circular(SksSpacing.radiusSm),
                                  border: Border.all(
                                    color: p.negative.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  errorMsg,
                                  style: TextStyle(
                                    color: p.negative,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            TextFormField(
                              controller: _emailCtrl,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              decoration: InputDecoration(
                                labelText: l10n.workEmailLabel,
                                prefixIcon: const Icon(
                                  Icons.alternate_email_outlined,
                                  size: 18,
                                ),
                              ),
                              validator: (v) {
                                final t = v?.trim() ?? '';
                                if (t.isEmpty || !t.contains('@')) {
                                  return 'Enter valid email';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _passwordCtrl,
                              obscureText: _obscurePassword,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: l10n.passwordLabel,
                                prefixIcon: const Icon(
                                  Icons.lock_outline,
                                  size: 18,
                                ),
                                suffixIcon: IconButton(
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    size: 19,
                                  ),
                                ),
                              ),
                              validator: (v) =>
                                  (v == null || v.isEmpty) ? 'Enter password' : null,
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: isLoading ? null : _submit,
                              icon: isLoading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Color(0xFFFFFFFF),
                                      ),
                                    )
                                  : const Icon(Icons.login_outlined, size: 18),
                              label: Text(l10n.signInAction),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              key: const Key('view_as_guest_button'),
                              onPressed: isLoading
                                  ? null
                                  : () => ref
                                      .read(authControllerProvider.notifier)
                                      .enterGuestMode(),
                              icon: const Icon(Icons.visibility_outlined, size: 18),
                              label: Text(
                                Localizations.localeOf(context).languageCode == 'bn'
                                    ? 'গেস্ট হিসেবে দেখুন (শুধু ভিউ)'
                                    : 'View as Guest (Read-Only)',
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              Localizations.localeOf(context).languageCode == 'bn'
                                  ? 'গেস্ট মোডে সব তথ্য দেখতে পারবেন, কিন্তু কোনো এডিট বা লেনদেন করা যাবে না'
                                  : 'Guest can view all panels • Editing, adding & deleting disabled',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 11,
                                color: p.textMuted,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  'Desktop + Android Sync',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                TextButton(
                                  onPressed: isLoading
                                      ? null
                                      : _showForgotPasswordDialog,
                                  child: Text(l10n.forgotPassword),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Divider(height: 1, color: p.border),
                            const SizedBox(height: 12),
                            Consumer(
                              builder: (context, ref, _) {
                                final release = ref
                                    .watch(latestAndroidReleaseProvider)
                                    .asData
                                    ?.value;
                                final isBn =
                                    Localizations.localeOf(context)
                                            .languageCode ==
                                        'bn';
                                final sizeLabel = release?.fileSizeBytes != null
                                    ? ' • ${(release!.fileSizeBytes! / (1024 * 1024)).toStringAsFixed(1)} MB'
                                    : '';
                                final badgeText = release != null
                                    ? 'Android APK • v${release.versionName}$sizeLabel'
                                    : 'Android APK';

                                return InkWell(
                                  key: const Key('download_our_apps_button'),
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: (isLoading || _downloadingApp)
                                      ? null
                                      : () => _downloadAndroidApp(release),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.surfaceAlt,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: p.brass.withValues(alpha: 0.45),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 36,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            color: SksColors.inkNavy,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: const Icon(
                                            Icons.android_rounded,
                                            color: Color(0xFF45C18A),
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                isBn
                                                    ? 'আমাদের অ্যাপ ডাউনলোড করুন'
                                                    : 'Download Our Apps',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textPrimary,
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              Text(
                                                badgeText,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: p.textSecondary,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (_downloadingApp)
                                          const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        else
                                          Icon(
                                            Icons.download_rounded,
                                            color: p.brass,
                                            size: 20,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
