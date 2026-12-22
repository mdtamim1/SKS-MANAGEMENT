import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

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
                        color: SksColors.negativeBg,
                        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                        border: Border.all(color: SksColors.negative),
                      ),
                      child: Text(
                        '${state.attemptedPortal.dbValue.toUpperCase()} ≠ ${state.actualRole.dbValue.toUpperCase()}',
                        style: const TextStyle(
                          color: SksColors.negative,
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
                        const Icon(
                          Icons.devices_other_outlined,
                          color: SksColors.negative,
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
                        color: SksColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                        border: Border.all(color: SksColors.border),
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
    if (dataUri == null) return null;
    const prefix = 'data:image/svg+xml;utf-8,';
    if (dataUri.startsWith(prefix)) {
      return dataUri.substring(prefix.length);
    }
    final idx = dataUri.indexOf('<svg');
    return idx >= 0 ? dataUri.substring(idx) : null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rawSvg = _extractRawSvg(widget.state.qrSvgDataUri);

    return Scaffold(
      body: Center(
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
                        const SksLogo(size: 36),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            widget.state.needsEnrollment
                                ? l10n.mfaSetupTitle
                                : l10n.mfaVerifyTitle,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.state.needsEnrollment
                          ? l10n.mfaSetupBody
                          : 'Enter the current 6-digit code from your authenticator app.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    if (rawSvg != null) ...[
                      const SizedBox(height: 16),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFFFF),
                            borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                            border: Border.all(color: SksColors.border),
                          ),
                          child: SvgPicture.string(rawSvg, width: 180, height: 180),
                        ),
                      ),
                    ],
                    if (widget.state.totpSecret != null) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Secret: ${widget.state.totpSecret}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy secret',
                            onPressed: () => Clipboard.setData(
                              ClipboardData(text: widget.state.totpSecret!),
                            ),
                            icon: const Icon(Icons.copy, size: 18),
                          ),
                        ],
                      ),
                    ],
                    if (widget.state.errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        widget.state.errorMessage!,
                        style: const TextStyle(color: SksColors.negative, fontSize: 13),
                      ),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      controller: _codeController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: InputDecoration(labelText: l10n.mfaCodeLabel),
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
                          child: FilledButton(
                            onPressed: widget.state.factorId == null
                                ? null
                                : () => ref
                                    .read(authControllerProvider.notifier)
                                    .verifyMfa(
                                      factorId: widget.state.factorId!,
                                      code: _codeController.text,
                                    ),
                            child: Text(l10n.verifyCodeAction),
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
    );
  }
}
