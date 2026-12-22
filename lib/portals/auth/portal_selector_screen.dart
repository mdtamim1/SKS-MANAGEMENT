import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/theme/sks_tokens.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/tactile_3d_card.dart';

class PortalSelectorScreen extends ConsumerStatefulWidget {
  const PortalSelectorScreen({
    super.key,
    required this.allowSuperAdminPortal,
    this.initialPortal,
    this.errorMessage,
  });

  final bool allowSuperAdminPortal;
  final AppRole? initialPortal;
  final String? errorMessage;

  @override
  ConsumerState<PortalSelectorScreen> createState() =>
      _PortalSelectorScreenState();
}

class _PortalSelectorScreenState extends ConsumerState<PortalSelectorScreen> {
  late AppRole _selectedPortal;
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  String? _localError;

  @override
  void initState() {
    super.initState();
    _selectedPortal = widget.initialPortal ?? AppRole.owner;
    if (!widget.allowSuperAdminPortal && _selectedPortal == AppRole.superAdmin) {
      _selectedPortal = AppRole.owner;
    }
    _localError = widget.errorMessage;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final email = _emailCtrl.text.trim();
    final pass = _passwordCtrl.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _localError = 'Please enter a valid work email.');
      return;
    }
    if (pass.length < 8) {
      setState(() => _localError = 'Password must be at least 8 characters.');
      return;
    }
    setState(() => _localError = null);
    ref.read(authControllerProvider.notifier).signIn(
          email: email,
          password: pass,
          portal: _selectedPortal,
        );
  }

  Future<void> _showForgotPasswordDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final ctrl = TextEditingController(text: _emailCtrl.text.trim());
    final sent = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.forgotPassword),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.emailAddress,
          decoration: InputDecoration(labelText: l10n.workEmailLabel),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().isNotEmpty) {
                await ref
                    .read(authRepositoryProvider)
                    .sendPasswordReset(ctrl.text.trim());
                if (ctx.mounted) Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Send Reset Link'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('If the email exists, a reset link has been sent.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;

    final portals = <AppRole>[
      AppRole.owner,
      AppRole.manager,
      AppRole.staff,
      if (widget.allowSuperAdminPortal) AppRole.superAdmin,
    ];

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 860;
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isWide ? 960 : 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildHeader(context, l10n),
                      const SizedBox(height: 24),
                      if (isWide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 5,
                              child: _buildPortalGrid(context, l10n, portals),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              flex: 5,
                              child: _buildLoginPanel(
                                context,
                                l10n,
                                isLoading,
                              ),
                            ),
                          ],
                        )
                      else ...[
                        _buildPortalGrid(context, l10n, portals),
                        const SizedBox(height: 20),
                        _buildLoginPanel(context, l10n, isLoading),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, AppLocalizations l10n) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          const SksLogo(size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.appTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  l10n.appSubtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          OutlinedButton(
            onPressed: () => ref.read(localeProvider.notifier).toggle(),
            child: Text(l10n.languageSwitch),
          ),
        ],
      ),
    );
  }

  Widget _buildPortalGrid(
    BuildContext context,
    AppLocalizations l10n,
    List<AppRole> portals,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.selectPortalHeading,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              '3D Tilt • Tap',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final role in portals) ...[
          _PortalOptionCard(
            role: role,
            selected: _selectedPortal == role,
            onTap: () => setState(() {
              _selectedPortal = role;
              _localError = null;
            }),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildLoginPanel(
    BuildContext context,
    AppLocalizations l10n,
    bool isLoading,
  ) {
    final (portalTitle, accentColor) = switch (_selectedPortal) {
      AppRole.owner => (l10n.portalOwner, SksColors.inkNavy),
      AppRole.manager => (l10n.portalManager, SksColors.managerSlate),
      AppRole.staff => (l10n.portalStaff, SksColors.positive),
      AppRole.superAdmin => (l10n.portalAdmin, SksColors.charcoalInk),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 28,
                  color: _selectedPortal == AppRole.owner
                      ? SksColors.brass
                      : accentColor,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        portalTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        l10n.selectPortalHint,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.lock_outline, size: 20),
              ],
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: l10n.workEmailLabel,
                hintText: 'name@sksmanagement.bd',
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passwordCtrl,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => isLoading ? null : _submit(),
              decoration: InputDecoration(
                labelText: l10n.passwordLabel,
                suffixIcon: IconButton(
                  tooltip: _obscurePassword ? 'Show' : 'Hide',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: SksColors.surfaceAlt,
                borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                border: Border.all(color: SksColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.devices_outlined,
                    size: 16,
                    color: SksColors.brass,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.slotPolicyNotice,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: SksColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_localError != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: SksColors.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(color: SksColors.negative),
                ),
                child: Text(
                  _localError!,
                  style: const TextStyle(
                    color: SksColors.negative,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: accentColor),
              onPressed: isLoading ? null : _submit,
              child: isLoading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFFFFFFF),
                      ),
                    )
                  : Text('${l10n.signInAction} →'),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _showForgotPasswordDialog,
                child: Text(l10n.forgotPassword),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PortalOptionCard extends StatelessWidget {
  const _PortalOptionCard({
    required this.role,
    required this.selected,
    required this.onTap,
  });

  final AppRole role;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (title, subtitle, accent, icon) = switch (role) {
      AppRole.owner => (
        l10n.portalOwner,
        l10n.portalOwnerSub,
        SksColors.brass,
        Icons.verified_user_outlined,
      ),
      AppRole.manager => (
        l10n.portalManager,
        l10n.portalManagerSub,
        SksColors.managerSteel,
        Icons.engineering_outlined,
      ),
      AppRole.staff => (
        l10n.portalStaff,
        l10n.portalStaffSub,
        SksColors.positive,
        Icons.badge_outlined,
      ),
      AppRole.superAdmin => (
        l10n.portalAdmin,
        l10n.portalAdminSub,
        SksColors.warning,
        Icons.admin_panel_settings_outlined,
      ),
    };

    final bgColor = selected
        ? (role == AppRole.manager ? SksColors.managerSlate : SksColors.inkNavy)
        : SksColors.surface;
    final titleColor = selected ? const Color(0xFFFFFFFF) : SksColors.textPrimary;
    final subColor = selected
        ? const Color(0xFFD9D6CE)
        : SksColors.textSecondary;

    return Tactile3dCard(
      onTap: onTap,
      backgroundColor: bgColor,
      borderColor: selected ? accent : SksColors.border,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      front: Row(
        children: [
          Container(
            width: 4,
            height: 36,
            color: accent,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                        ),
                        child: const Text(
                          'ACTIVE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: SksColors.inkNavy,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: subColor),
                ),
              ],
            ),
          ),
          Icon(icon, color: selected ? accent : SksColors.textSecondary),
        ],
      ),
    );
  }
}
