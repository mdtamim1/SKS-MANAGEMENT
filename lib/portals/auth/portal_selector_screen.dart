import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/theme/sks_tokens.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/sync_status_pill.dart';
import '../../shared/widgets/tactile_3d_card.dart';

enum _LandingSection { dashboard, ownerPanel, managerPanel, staffPanel, adminPanel }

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
  late _LandingSection _activeSection;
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
    _activeSection = switch (widget.initialPortal) {
      AppRole.owner => _LandingSection.ownerPanel,
      AppRole.manager => _LandingSection.managerPanel,
      AppRole.staff => _LandingSection.staffPanel,
      AppRole.superAdmin => widget.allowSuperAdminPortal
          ? _LandingSection.adminPanel
          : _LandingSection.dashboard,
      null => _LandingSection.dashboard,
    };
    _localError = widget.errorMessage;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _selectSection(_LandingSection section) {
    setState(() {
      _activeSection = section;
      _localError = null;
      switch (section) {
        case _LandingSection.dashboard:
          break;
        case _LandingSection.ownerPanel:
          _selectedPortal = AppRole.owner;
        case _LandingSection.managerPanel:
          _selectedPortal = AppRole.manager;
        case _LandingSection.staffPanel:
          _selectedPortal = AppRole.staff;
        case _LandingSection.adminPanel:
          if (widget.allowSuperAdminPortal) {
            _selectedPortal = AppRole.superAdmin;
          }
      }
    });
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

    final navEntries = <(_LandingSection, IconData, String, Color)>[
      (
        _LandingSection.dashboard,
        Icons.dashboard_outlined,
        l10n.navOverview,
        SksColors.brass,
      ),
      (
        _LandingSection.ownerPanel,
        Icons.verified_user_outlined,
        l10n.panelOwner,
        SksColors.brass,
      ),
      (
        _LandingSection.managerPanel,
        Icons.engineering_outlined,
        l10n.panelManager,
        SksColors.managerSteel,
      ),
      (
        _LandingSection.staffPanel,
        Icons.badge_outlined,
        l10n.panelStaff,
        SksColors.positive,
      ),
      if (widget.allowSuperAdminPortal)
        (
          _LandingSection.adminPanel,
          Icons.admin_panel_settings_outlined,
          'Admin Panel',
          SksColors.warning,
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 860;
        if (isWide) {
          return Scaffold(
            body: Row(
              children: [
                _buildLeftSidebar(context, l10n, navEntries),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopBar(
                        context,
                        l10n,
                        showMenuButton: false,
                        compactBar: false,
                      ),
                      Expanded(
                        child: _buildMainWorkspace(
                          context,
                          l10n,
                          portals,
                          isLoading,
                          isWide: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: _buildTopBar(
              context,
              l10n,
              showMenuButton: true,
              compactBar: constraints.maxWidth < 480,
            ),
          ),
          drawer: Drawer(
            child: _buildLeftSidebar(
              context,
              l10n,
              navEntries,
              closeDrawerOnTap: true,
            ),
          ),
          body: Column(
            children: [
              _buildMobilePanelRail(navEntries),
              Expanded(
                child: _buildMainWorkspace(
                  context,
                  l10n,
                  portals,
                  isLoading,
                  isWide: false,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLeftSidebar(
    BuildContext context,
    AppLocalizations l10n,
    List<(_LandingSection, IconData, String, Color)> entries, {
    bool closeDrawerOnTap = false,
  }) {
    return Container(
      width: 248,
      color: SksColors.inkNavy,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const SksLogo(size: 34, variant: SksLogoVariant.reversed),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.appTitle,
                          style: const TextStyle(
                            color: Color(0xFFFFFFFF),
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const Text(
                          'TALLYKHATA ERP',
                          style: TextStyle(
                            color: SksColors.brassDark,
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: SksColors.borderDark, height: 1),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Text(
                'ACCESS MODULES',
                style: TextStyle(
                  color: SksColors.textSecondaryDark,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  for (final item in entries)
                    InkWell(
                      onTap: () {
                        _selectSection(item.$1);
                        if (closeDrawerOnTap && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: _activeSection == item.$1
                              ? const Color(0x1FFFFFFF)
                              : const Color(0x00000000),
                          border: Border(
                            left: BorderSide(
                              color: _activeSection == item.$1
                                  ? item.$4
                                  : const Color(0x00000000),
                              width: 3,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              item.$2,
                              size: 18,
                              color: _activeSection == item.$1
                                  ? item.$4
                                  : SksColors.textSecondaryDark,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.$3,
                                style: TextStyle(
                                  color: _activeSection == item.$1
                                      ? const Color(0xFFFFFFFF)
                                      : SksColors.textSecondaryDark,
                                  fontWeight: _activeSection == item.$1
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 16,
                              color: _activeSection == item.$1
                                  ? item.$4
                                  : SksColors.textSecondaryDark,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                '1 Mobile + 1 Desktop Lock\nTallyKhata Work & Payroll Sync',
                style: TextStyle(
                  color: SksColors.textSecondaryDark,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobilePanelRail(
    List<(_LandingSection, IconData, String, Color)> entries,
  ) {
    return Container(
      width: double.infinity,
      color: SksColors.inkNavy,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final item in entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  onTap: () => _selectSection(item.$1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _activeSection == item.$1
                          ? item.$4
                          : const Color(0x1AFFFFFF),
                      borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          item.$2,
                          size: 14,
                          color: _activeSection == item.$1
                              ? SksColors.inkNavy
                              : const Color(0xFFFFFFFF),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.$3,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: _activeSection == item.$1
                                ? SksColors.inkNavy
                                : const Color(0xFFFFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    AppLocalizations l10n, {
    required bool showMenuButton,
    required bool compactBar,
  }) {
    final badgeTitle = switch (_activeSection) {
      _LandingSection.dashboard => 'TALLYKHATA BUSINESS DASHBOARD',
      _LandingSection.ownerPanel => l10n.panelOwner.toUpperCase(),
      _LandingSection.managerPanel => l10n.panelManager.toUpperCase(),
      _LandingSection.staffPanel => l10n.panelStaff.toUpperCase(),
      _LandingSection.adminPanel => 'SUPER ADMIN CONTROL CENTER',
    };

    return Container(
      height: 60,
      padding: EdgeInsets.symmetric(horizontal: compactBar ? 8 : 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        children: [
          if (showMenuButton)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Panels',
                visualDensity:
                    compactBar ? VisualDensity.compact : VisualDensity.standard,
                onPressed: () => Scaffold.of(ctx).openDrawer(),
                icon: const Icon(Icons.menu),
              ),
            ),
          if (showMenuButton && !compactBar) ...[
            const SksLogo(size: 28),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              badgeTitle,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          const SizedBox(width: 6),
          if (!compactBar) ...[
            const SyncStatusPill(),
            const SizedBox(width: 6),
          ],
          OutlinedButton(
            style: compactBar
                ? OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  )
                : null,
            onPressed: () => ref.read(localeProvider.notifier).toggle(),
            child: Text(compactBar ? 'EN/বাং' : l10n.languageSwitch),
          ),
        ],
      ),
    );
  }

  Widget _buildMainWorkspace(
    BuildContext context,
    AppLocalizations l10n,
    List<AppRole> portals,
    bool isLoading, {
    required bool isWide,
  }) {
    if (_activeSection != _LandingSection.dashboard) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => _selectSection(_LandingSection.dashboard),
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: Text(l10n.navOverview),
                  ),
                ),
                const SizedBox(height: 8),
                _buildLoginPanel(context, l10n, isLoading),
              ],
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: isWide ? 1040 : 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TallyKhataOverviewStrip(
                onSelectSection: _selectSection,
                l10n: l10n,
              ),
              const SizedBox(height: 20),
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
                      child: _buildLoginPanel(context, l10n, isLoading),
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
                hintText: 'name@sksmedia.com',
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

class _TallyKhataOverviewStrip extends StatelessWidget {
  const _TallyKhataOverviewStrip({
    required this.onSelectSection,
    required this.l10n,
  });

  final ValueChanged<_LandingSection> onSelectSection;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        'Our Works • আমাদের কাজসমূহ',
        'Work Bites • Invest vs Profit Auto-Calc',
        Icons.work_outline,
        SksColors.inkNavy,
        _LandingSection.managerPanel,
      ),
      (
        'Company Cash & Equity',
        'Wallets • Partner Q + পাওনা / − দেনা',
        Icons.account_balance_wallet_outlined,
        SksColors.brass,
        _LandingSection.ownerPanel,
      ),
      (
        '1st-of-Month Auto Payroll',
        'Pending Salary Alerts • Owner & Manager Pay',
        Icons.payments_outlined,
        SksColors.positive,
        _LandingSection.staffPanel,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          color: SksColors.inkNavy,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(Icons.auto_graph_outlined,
                    color: SksColors.brassDark, size: 28),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SKS MANAGEMENT • TallyKhata Ledger',
                      style: const TextStyle(
                        color: Color(0xFFFFFFFF),
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      l10n.phaseNoticeBody,
                      style: const TextStyle(
                        color: SksColors.textSecondaryDark,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: SksColors.brass,
                      ),
                      onPressed: () =>
                          onSelectSection(_LandingSection.ownerPanel),
                      child: Text(l10n.panelOwner),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: SksColors.managerSlate,
                        foregroundColor: const Color(0xFFFFFFFF),
                        side: const BorderSide(color: Color(0x66FFFFFF)),
                      ),
                      onPressed: () =>
                          onSelectSection(_LandingSection.managerPanel),
                      child: Text(l10n.panelManager),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        backgroundColor: SksColors.managerSlate,
                        foregroundColor: const Color(0xFFFFFFFF),
                        side: const BorderSide(color: Color(0x66FFFFFF)),
                      ),
                      onPressed: () =>
                          onSelectSection(_LandingSection.staffPanel),
                      child: Text(l10n.panelStaff),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, c) {
            final itemW = c.maxWidth >= 720
                ? (c.maxWidth - 24) / 3
                : c.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final item in cards)
                  SizedBox(
                    width: itemW,
                    child: Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                        onTap: () => onSelectSection(item.$5),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: SksColors.surfaceAlt,
                                  borderRadius:
                                      BorderRadius.circular(SksSpacing.radiusSm),
                                ),
                                child: Icon(item.$3, color: item.$4, size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.$1,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.$2,
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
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
