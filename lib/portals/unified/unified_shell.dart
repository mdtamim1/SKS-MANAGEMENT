import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/theme/sks_tokens.dart';
import '../../features/unified_ledger/domain/unified_models.dart';
import '../../features/unified_ledger/presentation/unified_providers.dart';
import '../../features/unified_ledger/presentation/views/bills_expenses_view.dart';
import '../../features/unified_ledger/presentation/views/dashboard_view.dart';
import '../../features/unified_ledger/presentation/views/monthly_audit_view.dart';
import '../../features/unified_ledger/presentation/views/owners_view.dart';
import '../../features/unified_ledger/presentation/views/workforce_ledger_view.dart';
import '../../features/unified_ledger/presentation/views/works_ledger_view.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/sync_status_pill.dart';

class UnifiedMainShell extends ConsumerStatefulWidget {
  const UnifiedMainShell({super.key, required this.auth});

  final AuthAuthenticated? auth;

  @override
  ConsumerState<UnifiedMainShell> createState() => _UnifiedMainShellState();
}

class _UnifiedMainShellState extends ConsumerState<UnifiedMainShell> {
  // 0: Dashboard, 1: Owner, 2: Manager, 3: Staff, 4: Work's, 5: Bill & Expenses, 6: Monthly Audit
  int _selectedIdx = 0;

  bool get _isGuest =>
      widget.auth == null || ref.read(isReadOnlyGuestProvider);

  @override
  void initState() {
    super.initState();
    if (widget.auth != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runAuto1stPayroll());
    }
  }

  Future<void> _runAuto1stPayroll() async {
    if (_isGuest) return;
    try {
      final count = await ref
          .read(unifiedRepositoryProvider)
          .ensureCurrentMonthPayroll();
      if (count > 0 && mounted) {
        invalidateAllUnifiedProviders(ref.invalidate);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '1st-of-month salaries added to pending due ($count updated).',
            ),
          ),
        );
      }
    } catch (_) {
      // Safe no-op in mocked widget tests or offline startup
    }
  }

  void _goTo(int idx) {
    setState(() => _selectedIdx = idx);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(unifiedRealtimeCoordinatorProvider);
    final l10n = AppLocalizations.of(context)!;
    final p = SksPalette.of(context);

    final mgrList =
        ref.watch(staffSummariesProvider('manager')).asData?.value ??
            const <StaffLedgerSummary>[];
    final stfList =
        ref.watch(staffSummariesProvider('staff')).asData?.value ??
            const <StaffLedgerSummary>[];
    final mgrPending = mgrList.where((x) => x.pendingBalancePaisa > 0).length;
    final stfPending = stfList.where((x) => x.pendingBalancePaisa > 0).length;

    final navItems = <(int, IconData, String, int)>[
      (0, Icons.dashboard_outlined, l10n.navOverview, 0),
      (1, Icons.account_balance_outlined, l10n.navOwners, 0),
      (2, Icons.engineering_outlined, l10n.navManagers, mgrPending),
      (3, Icons.badge_outlined, l10n.navStaff, stfPending),
      (4, Icons.work_outline, l10n.navWorkIncome, 0),
      (5, Icons.receipt_long_outlined, l10n.navWorkExpenses, 0),
      (6, Icons.assessment_outlined, l10n.navAudit, 0),
    ];

    final activeTitle = navItems
        .firstWhere((e) => e.$1 == _selectedIdx, orElse: () => navItems.first)
        .$3;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        final compactBar = constraints.maxWidth < 480;

        if (isDesktop) {
          return Scaffold(
            body: Row(
              children: [
                _buildSidebar(context, p, l10n, navItems, closeDrawer: false),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopBar(
                        context,
                        p,
                        l10n,
                        title: activeTitle,
                        showMenu: false,
                        compactBar: false,
                      ),
                      Expanded(child: _buildBody()),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(58),
            child: _buildTopBar(
              context,
              p,
              l10n,
              title: activeTitle,
              showMenu: true,
              compactBar: compactBar,
            ),
          ),
          drawer: Drawer(
            child: _buildSidebar(context, p, l10n, navItems, closeDrawer: true),
          ),
          body: Column(
            children: [
              _buildMobileModuleStrip(p, navItems),
              Expanded(child: _buildBody()),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody() => switch (_selectedIdx) {
        0 => DashboardView(onNavigate: _goTo),
        1 => const OwnersView(),
        2 => const WorkforceLedgerView(roleType: 'manager'),
        3 => const WorkforceLedgerView(roleType: 'staff'),
        4 => const WorksLedgerView(),
        5 => const BillsExpensesView(),
        _ => const MonthlyAuditView(),
      };

  Widget _buildSidebar(
    BuildContext context,
    SksPalette p,
    AppLocalizations l10n,
    List<(int, IconData, String, int)> items, {
    required bool closeDrawer,
  }) {
    return Container(
      width: 246,
      decoration: BoxDecoration(
        color: p.sidebarBg,
        border: Border(
          right: BorderSide(color: p.isDark ? p.border : SksColors.borderDark),
        ),
      ),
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
                            fontSize: 13.5,
                          ),
                        ),
                        const Text(
                          'BUSINESS LEDGER',
                          style: TextStyle(
                            color: SksColors.brassDark,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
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
                'MODULES',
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
                  for (final item in items)
                    InkWell(
                      onTap: () {
                        _goTo(item.$1);
                        if (closeDrawer && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: _selectedIdx == item.$1
                              ? const Color(0x1FFFFFFF)
                              : const Color(0x00000000),
                          border: Border(
                            left: BorderSide(
                              color: _selectedIdx == item.$1
                                  ? SksColors.brassDark
                                  : const Color(0x00000000),
                              width: 3,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              item.$2,
                              size: 19,
                              color: _selectedIdx == item.$1
                                  ? SksColors.brassDark
                                  : SksColors.textSecondaryDark,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                item.$3,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: _selectedIdx == item.$1
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: _selectedIdx == item.$1
                                      ? const Color(0xFFFFFFFF)
                                      : SksColors.textSecondaryDark,
                                ),
                              ),
                            ),
                            if (item.$4 > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: SksColors.warning,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${item.$4}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFFFFFFF),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(color: SksColors.borderDark, height: 1),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.auth?.profile.fullName ?? 'Guest Viewer',
                    style: const TextStyle(
                      color: Color(0xFFFFFFFF),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    widget.auth != null
                        ? '${widget.auth!.profile.email} • ${widget.auth!.session.slot.dbValue} • 2FA'
                        : 'Read-only access • View only',
                    style: const TextStyle(
                      color: SksColors.textSecondaryDark,
                      fontSize: 11,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileModuleStrip(
    SksPalette p,
    List<(int, IconData, String, int)> items,
  ) {
    return Container(
      height: 46,
      color: p.sidebarBg,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                onTap: () => _goTo(item.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: _selectedIdx == item.$1
                        ? SksColors.brassDark
                        : const Color(0x1FFFFFFF),
                    borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        item.$2,
                        size: 14,
                        color: _selectedIdx == item.$1
                            ? SksColors.inkNavy
                            : const Color(0xFFFFFFFF),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        item.$4 > 0 ? '${item.$3} (${item.$4})' : item.$3,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _selectedIdx == item.$1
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
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    SksPalette p,
    AppLocalizations l10n, {
    required String title,
    required bool showMenu,
    required bool compactBar,
  }) {
    return Container(
      height: 58,
      padding: EdgeInsets.symmetric(horizontal: compactBar ? 8 : 16),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          if (showMenu)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Menu',
                visualDensity: compactBar
                    ? VisualDensity.compact
                    : VisualDensity.standard,
                onPressed: () => Scaffold.of(ctx).openDrawer(),
                icon: const Icon(Icons.menu),
              ),
            ),
          Expanded(
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          if (widget.auth == null || ref.watch(isReadOnlyGuestProvider)) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: p.warningBg,
                borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                border: Border.all(color: p.warning.withValues(alpha: 0.45)),
              ),
              child: Text(
                'GUEST • VIEW ONLY',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: p.warning,
                ),
              ),
            ),
          ],
          if (!compactBar) ...[
            const SyncStatusPill(),
            const SizedBox(width: 8),
          ],
          IconButton(
            tooltip: p.isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
            visualDensity:
                compactBar ? VisualDensity.compact : VisualDensity.standard,
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              p.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              size: 19,
            ),
          ),
          OutlinedButton(
            style: compactBar
                ? OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  )
                : OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
            onPressed: () => ref.read(localeProvider.notifier).toggle(),
            child: Text(compactBar ? 'EN/BN' : l10n.languageSwitch),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: (widget.auth == null || ref.watch(isReadOnlyGuestProvider))
                ? 'Exit Guest & Sign In'
                : l10n.signOutAction,
            visualDensity:
                compactBar ? VisualDensity.compact : VisualDensity.standard,
            onPressed: () =>
                ref.read(authControllerProvider.notifier).signOut(),
            icon: Icon(
              (widget.auth == null || ref.watch(isReadOnlyGuestProvider))
                  ? Icons.login_outlined
                  : Icons.logout_outlined,
              size: 19,
            ),
          ),
        ],
      ),
    );
  }
}
