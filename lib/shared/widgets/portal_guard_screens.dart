import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/theme/sks_tokens.dart';
import '../../l10n/app_localizations.dart';
import 'sks_logo.dart';

class UseAndroidAppScreen extends StatelessWidget {
  const UseAndroidAppScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SksLogo(size: 44),
                    const SizedBox(height: 16),
                    Text(
                      l10n.useAndroidAppTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.useAndroidAppBody,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthWrongPortalScreen extends ConsumerWidget {
  const AuthWrongPortalScreen({super.key, required this.state});
  final AuthWrongPortal state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final p = SksPalette.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.negativeBg,
                        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                        border: Border.all(color: p.negative),
                      ),
                      child: Text(
                        '${state.attemptedPortal.dbValue.toUpperCase()} ≠ ${state.actualRole.dbValue.toUpperCase()}',
                        style: TextStyle(
                          color: p.negative,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      l10n.wrongPortalTitle,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.wrongPortalBody,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => ref
                            .read(authControllerProvider.notifier)
                            .returnToPortalSelector(),
                        child: Text(l10n.signInAgain),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DisplacedSessionScreen extends ConsumerWidget {
  const DisplacedSessionScreen({super.key, required this.state});
  final AuthDisplaced state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final info = state.info;
    final p = SksPalette.of(context);
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.devices_other_outlined,
                          color: p.negative,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.sessionDisplacedTitle,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      l10n.sessionDisplacedBody,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: p.surfaceAlt,
                        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                        border: Border.all(color: p.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reason: ${info.reason}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (info.deviceLabel != null)
                            Text(
                              'Slot: ${info.deviceLabel}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          Text(
                            'Time: ${info.revokedAt.toLocal().toIso8601String()}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => ref
                            .read(authControllerProvider.notifier)
                            .returnToPortalSelector(),
                        child: Text(l10n.signInAgain),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MfaGateScreen extends ConsumerStatefulWidget {
  const MfaGateScreen({super.key, required this.state});
  final AuthMfaRequired state;

  @override
  ConsumerState<MfaGateScreen> createState() => _MfaGateScreenState();
}

class _MfaGateScreenState extends ConsumerState<MfaGateScreen> {
  final _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  String? _extractRawSvg(String? dataUri) {
    if (dataUri == null || dataUri.isEmpty) return null;
    const utf8Prefix = 'data:image/svg+xml;utf-8,';
    const b64Prefix = 'data:image/svg+xml;base64,';
    if (dataUri.startsWith(utf8Prefix)) {
      final body = dataUri.substring(utf8Prefix.length);
      return body.contains('%3C') || body.contains('%3c')
          ? Uri.decodeComponent(body)
          : body;
    }
    if (dataUri.startsWith(b64Prefix)) {
      try {
        return utf8.decode(base64Decode(dataUri.substring(b64Prefix.length)));
      } catch (_) {
        return null;
      }
    }
    final idx = dataUri.indexOf('<svg');
    if (idx >= 0) return dataUri.substring(idx);
    try {
      final decoded = Uri.decodeComponent(dataUri);
      final i2 = decoded.indexOf('<svg');
      if (i2 >= 0) return decoded.substring(i2);
    } catch (_) {}
    return null;
  }

  void _submit() {
    final fid = widget.state.factorId;
    if (fid == null) return;
    ref.read(authControllerProvider.notifier).verifyMfa(
          factorId: fid,
          code: _codeController.text,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final p = SksPalette.of(context);
    final rawSvg = _extractRawSvg(widget.state.qrSvgDataUri);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                children: [
                  const SksLogo(size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.appTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dark / Light',
                    onPressed: () =>
                        ref.read(themeModeProvider.notifier).toggle(),
                    icon: const Icon(Icons.contrast_outlined, size: 19),
                  ),
                  const SizedBox(width: 4),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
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
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: SksColors.inkNavy,
                                    borderRadius: BorderRadius.circular(
                                      SksSpacing.radiusMd,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.verified_user_outlined,
                                    color: p.brass,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        widget.state.needsEnrollment
                                            ? l10n.mfaSetupTitle
                                            : l10n.mfaVerifyTitle,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge,
                                      ),
                                      Text(
                                        'Google Authenticator • 2FA Required',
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
                            const SizedBox(height: 12),
                            Text(
                              widget.state.needsEnrollment
                                  ? l10n.mfaSetupBody
                                  : 'Open Google Authenticator on your phone and enter the current 6-digit verification code to access the panel.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            if (rawSvg != null) ...[
                              const SizedBox(height: 16),
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFFFF),
                                    borderRadius: BorderRadius.circular(
                                      SksSpacing.radiusMd,
                                    ),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: SvgPicture.string(
                                    rawSvg,
                                    width: 180,
                                    height: 180,
                                  ),
                                ),
                              ),
                            ],
                            if (widget.state.totpSecret != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: p.surfaceAlt,
                                  borderRadius: BorderRadius.circular(
                                    SksSpacing.radiusSm,
                                  ),
                                  border: Border.all(color: p.border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: SelectableText(
                                        'Key: ${widget.state.totpSecret}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Copy secret key',
                                      onPressed: () {
                                        Clipboard.setData(
                                          ClipboardData(
                                            text: widget.state.totpSecret!,
                                          ),
                                        );
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text('Setup key copied.'),
                                          ),
                                        );
                                      },
                                      icon: const Icon(Icons.copy, size: 18),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            if (widget.state.errorMessage != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: p.negativeBg,
                                  borderRadius: BorderRadius.circular(
                                    SksSpacing.radiusSm,
                                  ),
                                  border: Border.all(
                                    color: p.negative.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Text(
                                  widget.state.errorMessage!,
                                  style: TextStyle(
                                    color: p.negative,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            TextField(
                              controller: _codeController,
                              autofocus: true,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: l10n.mfaCodeLabel,
                                prefixIcon: const Icon(
                                  Icons.security_outlined,
                                  size: 18,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                OutlinedButton(
                                  onPressed: () => ref
                                      .read(authControllerProvider.notifier)
                                      .signOut(),
                                  child: Text(l10n.signOutAction),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: widget.state.factorId == null
                                        ? null
                                        : _submit,
                                    icon: const Icon(
                                      Icons.verified_outlined,
                                      size: 18,
                                    ),
                                    label: Text(l10n.verifyCodeAction),
                                  ),
                                ),
                              ],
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
