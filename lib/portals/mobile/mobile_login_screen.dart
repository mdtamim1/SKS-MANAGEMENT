import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/theme/sks_tokens.dart';
import '../../core/update/app_update_service.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import 'mobile_update_sheet.dart';

/// Android-only executive login screen with a dark navy hero header and
/// animated bottom sheet form. Web keeps using `LoginScreen` unchanged.
class MobileLoginScreen extends ConsumerStatefulWidget {
  const MobileLoginScreen({super.key, this.errorMessage});

  final String? errorMessage;

  @override
  ConsumerState<MobileLoginScreen> createState() => _MobileLoginScreenState();
}

class _MobileLoginScreenState extends ConsumerState<MobileLoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  String? _localError;

  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  )..forward();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkStartupUpdate());
  }

  Future<void> _checkStartupUpdate() async {
    final ctrl = ref.read(appUpdateControllerProvider.notifier);
    if (!ctrl.isSupported || ctrl.hasAutoPrompted) return;
    ctrl.markAutoPrompted();
    final release = await ctrl.checkForUpdate(silent: true);
    if (release != null && !release.isMandatory && mounted) {
      await showAndroidUpdateSheet(context);
    }
  }
  @override
  void dispose() {
    _intro.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Animation<double> _interval(double begin, double end, Curve curve) =>
      CurvedAnimation(
        parent: _intro,
        curve: Interval(begin, end, curve: curve),
      );

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    HapticFeedback.mediumImpact();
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
    final errorMsg = _localError ??
        widget.errorMessage ??
        (authState is AuthSignedOut ? authState.errorMessage : null);

    final heroAnim = _interval(0.0, 0.65, Curves.easeOutCubic);
    final sheetAnim = _interval(0.22, 1.0, Curves.easeOutCubic);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: const Color(0x00000000),
        systemNavigationBarColor: p.surface,
        systemNavigationBarIconBrightness:
            p.isDark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: p.surface,
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0B1320), Color(0xFF152A4B), Color(0xFF0B1320)],
            ),
          ),
          child: Stack(
            children: [
              // Subtle brass ambient glow orb
              Positioned(
                top: -70,
                right: -50,
                child: Container(
                  width: 220,
                  height: 220,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        SksColors.brassDark.withValues(alpha: 0.24),
                        SksColors.brassDark.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
              Column(
                children: [
                  SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 14, 18),
                      child: FadeTransition(
                        opacity: heroAnim,
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0x18FFFFFF),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: const Color(0x28FFFFFF),
                                        ),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.sync_rounded,
                                            size: 13,
                                            color: SksColors.brassDark,
                                          ),
                                          SizedBox(width: 5),
                                          Flexible(
                                            child: Text(
                                              'Desktop + Android Sync',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Color(0xFFE8EEF5),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Material(
                                  color: const Color(0x1FFFFFFF),
                                  shape: const CircleBorder(
                                    side: BorderSide(color: Color(0x26FFFFFF)),
                                  ),
                                  child: InkWell(
                                    customBorder: const CircleBorder(),
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      ref
                                          .read(themeModeProvider.notifier)
                                          .toggle();
                                    },
                                    child: SizedBox(
                                      width: 36,
                                      height: 36,
                                      child: Icon(
                                        p.isDark
                                            ? Icons.light_mode_rounded
                                            : Icons.dark_mode_rounded,
                                        size: 18,
                                        color: const Color(0xFFFFFFFF),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFFFFFFF),
                                    side: const BorderSide(
                                      color: Color(0x3DFFFFFF),
                                    ),
                                    backgroundColor: const Color(0x14FFFFFF),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 7,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.selectionClick();
                                    ref.read(localeProvider.notifier).toggle();
                                  },
                                  child: Text(
                                    l10n.languageSwitch,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 22),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: const Color(0x14FFFFFF),
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: SksColors.brassDark
                                      .withValues(alpha: 0.55),
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x33C29F59),
                                    blurRadius: 24,
                                  ),
                                ],
                              ),
                              child: const SksLogo(
                                size: 42,
                                variant: SksLogoVariant.reversed,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              l10n.appTitle,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFFFFFFF),
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              l10n.phaseNoticeBody,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: SksColors.brassDark,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: FadeTransition(
                      opacity: sheetAnim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.14),
                          end: Offset.zero,
                        ).animate(sheetAnim),
                        child: Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: p.surface,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(30),
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x4D000000),
                                blurRadius: 26,
                                offset: Offset(0, -6),
                              ),
                            ],
                          ),
                          child: SafeArea(
                            top: false,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(22, 26, 22, 24),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      l10n.signInAction,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                            color: p.textPrimary,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Single-Operator Control • Google Auth 2FA',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 22),
                                    if (errorMsg != null &&
                                        errorMsg.isNotEmpty) ...[
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: p.negativeBg,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: p.negative
                                                .withValues(alpha: 0.5),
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
                                      autofillHints: const [
                                        AutofillHints.email,
                                      ],
                                      decoration: InputDecoration(
                                        labelText: l10n.workEmailLabel,
                                        prefixIcon: const Icon(
                                          Icons.alternate_email_outlined,
                                          size: 19,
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
                                      autofillHints: const [
                                        AutofillHints.password,
                                      ],
                                      onFieldSubmitted: (_) => _submit(),
                                      decoration: InputDecoration(
                                        labelText: l10n.passwordLabel,
                                        prefixIcon: const Icon(
                                          Icons.lock_outline,
                                          size: 19,
                                        ),
                                        suffixIcon: IconButton(
                                          onPressed: () => setState(
                                            () => _obscurePassword =
                                                !_obscurePassword,
                                          ),
                                          icon: Icon(
                                            _obscurePassword
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                            size: 19,
                                          ),
                                        ),
                                      ),
                                      validator: (v) => (v == null || v.isEmpty)
                                          ? 'Enter password'
                                          : null,
                                    ),
                                    const SizedBox(height: 22),
                                    SizedBox(
                                      height: 50,
                                      child: FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                        ),
                                        onPressed: isLoading ? null : _submit,
                                        icon: isLoading
                                            ? const SizedBox(
                                                width: 17,
                                                height: 17,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Color(0xFFFFFFFF),
                                                ),
                                              )
                                            : const Icon(
                                                Icons.login_rounded,
                                                size: 19,
                                              ),
                                        label: Text(
                                          l10n.signInAction,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      height: 46,
                                      child: OutlinedButton.icon(
                                        key: const Key('view_as_guest_button'),
                                        style: OutlinedButton.styleFrom(
                                          side: BorderSide(
                                            color: p.brass.withValues(alpha: 0.65),
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(14),
                                          ),
                                        ),
                                        onPressed: isLoading
                                            ? null
                                            : () {
                                                HapticFeedback.selectionClick();
                                                ref
                                                    .read(authControllerProvider
                                                        .notifier)
                                                    .enterGuestMode();
                                              },
                                        icon: Icon(
                                          Icons.visibility_outlined,
                                          size: 18,
                                          color: p.brass,
                                        ),
                                        label: Text(
                                          Localizations.localeOf(context)
                                                      .languageCode ==
                                                  'bn'
                                              ? 'গেস্ট হিসেবে দেখুন (শুধু ভিউ)'
                                              : 'View as Guest (Read-Only)',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      Localizations.localeOf(context)
                                                  .languageCode ==
                                              'bn'
                                          ? 'গেস্ট মোডে সব দেখা যাবে • কোনো এডিট বা লেনদেন করা যাবে না'
                                          : 'Guest can view all panels • No edits or transactions allowed',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: p.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                        onPressed: isLoading
                                            ? null
                                            : _showForgotPasswordDialog,
                                        child: Text(l10n.forgotPassword),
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
