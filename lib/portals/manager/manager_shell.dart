import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/money/money.dart';
import '../../core/theme/sks_tokens.dart';
import '../../features/ledger/domain/ledger_models.dart';
import '../../features/ledger/presentation/ledger_providers.dart';
import '../../features/ledger/presentation/views/expenses_investments_view.dart';
import '../../features/ledger/presentation/views/wallets_money_view.dart';
import '../../features/ledger/presentation/views/work_income_view.dart';
import '../../features/ledger/presentation/widgets/attribution_chip.dart';
import '../../features/ledger/presentation/widgets/expense_dialogs.dart';
import '../../features/ledger/presentation/widgets/job_dialogs.dart';
import '../../features/notifications/presentation/notification_providers.dart';
import '../../features/notifications/presentation/views/notifications_inbox_view.dart';
import '../../features/workforce/domain/workforce_models.dart';
import '../../features/workforce/presentation/views/payroll_and_drawings_view.dart';
import '../../features/workforce/presentation/widgets/payroll_dialogs.dart';
import '../../features/workforce/presentation/workforce_providers.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/sync_status_pill.dart';

class ManagerShell extends ConsumerStatefulWidget {
  const ManagerShell({super.key, required this.auth});
  final AuthAuthenticated auth;

  @override
  ConsumerState<ManagerShell> createState() => _ManagerShellState();
}

class _ManagerShellState extends ConsumerState<ManagerShell> {
  int _selectedIdx = 0;

  @override
  Widget build(BuildContext context) {
    ref.watch(ledgerRealtimeSyncProvider);

    final l10n = AppLocalizations.of(context)!;
    final unread = ref.watch(unreadNotificationCountProvider);
    final pendingStaffCount = (ref.watch(staffFinancialsProvider).asData?.value ??
            const <StaffFinancialSummary>[])
        .where((s) => s.payablePaisa > 0 && s.profileId != widget.auth.profile.id)
        .length;

    final items = <int, (IconData, String)>{
      0: (Icons.dashboard_outlined, l10n.navOverview),
      1: (Icons.work_outline, l10n.navWorkIncome),
      2: (Icons.receipt_long_outlined, 'Expenses & Vouchers'),
      3: (
        Icons.payments_outlined,
        pendingStaffCount > 0
            ? '${l10n.panelStaff} ($pendingStaffCount)'
            : l10n.panelStaff,
      ),
      4: (Icons.account_balance_wallet_outlined, l10n.navWallets),
      5: (
        Icons.notifications_none_outlined,
        unread > 0 ? '${l10n.navNotifications} ($unread)' : l10n.navNotifications,
      ),
      6: (Icons.fact_check_outlined, 'My Approvals'),
      7: (Icons.lock_outline, '${l10n.panelOwner} (Locked)'),
      8: (Icons.person_outline, 'My Profile'),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        if (isDesktop) {
          return Scaffold(
            body: Row(
              children: [
                _buildSidebar(context, l10n, items),
                Expanded(
                  child: Column(
                    children: [
                      _buildTopBar(context, l10n, isDesktop: true, unread: unread),
                      Expanded(child: _buildBody(context, l10n)),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        final bottomIdx = switch (_selectedIdx) {
          0 => 0,
          1 => 1,
          2 => 2,
          3 => 3,
          _ => 4,
        };

        return Scaffold(
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(60),
            child: _buildTopBar(context, l10n, isDesktop: false, unread: unread),
          ),
          drawer: Drawer(
            child: _buildSidebar(
              context,
              l10n,
              items,
              closeDrawerOnTap: true,
            ),
          ),
          body: _buildBody(context, l10n),
          bottomNavigationBar: NavigationBar(
            selectedIndex: bottomIdx,
            onDestinationSelected: (idx) {
              if (idx < 4) {
                setState(() => _selectedIdx = idx);
              } else {
                _showMoreSheet(context, items);
              }
            },
            destinations: [
              NavigationDestination(icon: Icon(items[0]!.$1), label: 'Dashboard'),
              NavigationDestination(icon: Icon(items[1]!.$1), label: 'Our Works'),
              NavigationDestination(icon: Icon(items[2]!.$1), label: 'Expenses'),
              NavigationDestination(icon: Icon(items[3]!.$1), label: 'Staff Pay'),
              const NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
            ],
          ),
        );
      },
    );
  }

  void _showMoreSheet(
    BuildContext context,
    Map<int, (IconData, String)> items,
  ) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final idx in [4, 5, 6, 7, 8])
              ListTile(
                leading: Icon(items[idx]!.$1),
                title: Text(items[idx]!.$2),
                selected: _selectedIdx == idx,
                onTap: () {
                  Navigator.of(ctx).pop();
                  setState(() => _selectedIdx = idx);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebar(
    BuildContext context,
    AppLocalizations l10n,
    Map<int, (IconData, String)> items, {
    bool closeDrawerOnTap = false,
  }) {
    final sections = <({String? header, List<int> indices})>[
      (header: null, indices: [0]),
      (header: l10n.panelOwner.toUpperCase(), indices: [7]),
      (header: l10n.panelManager.toUpperCase(), indices: [1, 2, 4, 6]),
      (header: l10n.panelStaff.toUpperCase(), indices: [3]),
      (header: 'ACCOUNT', indices: [5, 8]),
    ];

    return Container(
      width: 248,
      color: SksColors.managerSlate,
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
                          'MANAGER PORTAL',
                          style: TextStyle(
                            color: SksColors.brassDark,
                            fontWeight: FontWeight.w600,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: Color(0x33FFFFFF), height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (final sec in sections) ...[
                    if (sec.header != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          sec.header!,
                          style: const TextStyle(
                            color: SksColors.brassDark,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                    for (final i in sec.indices)
                      InkWell(
                        onTap: () {
                          setState(() => _selectedIdx = i);
                          if (closeDrawerOnTap && Navigator.of(context).canPop()) {
                            Navigator.of(context).pop();
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _selectedIdx == i
                                ? const Color(0x22FFFFFF)
                                : const Color(0x00000000),
                            border: Border(
                              left: BorderSide(
                                color: _selectedIdx == i
                                    ? SksColors.brassDark
                                    : const Color(0x00000000),
                                width: 3,
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                items[i]!.$1,
                                size: 18,
                                color: _selectedIdx == i
                                    ? SksColors.brassDark
                                    : const Color(0xFFD9D6CE),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  items[i]!.$2,
                                  style: TextStyle(
                                    color: _selectedIdx == i
                                        ? const Color(0xFFFFFFFF)
                                        : const Color(0xFFD9D6CE),
                                    fontWeight: _selectedIdx == i
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                '${widget.auth.profile.fullName}\n${widget.auth.profile.staffCode} • ${widget.auth.session.slot.dbValue}',
                style: const TextStyle(
                  color: Color(0xFFD9D6CE),
                  fontSize: 11.5,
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
    required bool isDesktop,
    required int unread,
  }) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: SksColors.managerSlate,
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Row(
        children: [
          if (!isDesktop)
            Builder(
              builder: (ctx) => IconButton(
                tooltip: 'Panels',
                color: const Color(0xFFFFFFFF),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
                icon: const Icon(Icons.menu),
              ),
            ),
          const SksLogo(size: 28, variant: SksLogoVariant.reversed),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.portalManager,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFFFFFFFF),
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SyncStatusPill(),
          const SizedBox(width: 8),
          IconButton(
            tooltip: l10n.navNotifications,
            color: const Color(0xFFFFFFFF),
            onPressed: () => setState(() => _selectedIdx = 5),
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_none_outlined),
            ),
          ),
          IconButton(
            tooltip: l10n.languageSwitch,
            color: const Color(0xFFFFFFFF),
            onPressed: () => ref.read(localeProvider.notifier).toggle(),
            icon: const Icon(Icons.translate),
          ),
          IconButton(
            tooltip: l10n.signOutAction,
            color: const Color(0xFFFFFFFF),
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(BuildContext context, AppLocalizations l10n) {
    return switch (_selectedIdx) {
      0 => _ManagerHomeTab(
          auth: widget.auth,
          onSwitchTab: (i) => setState(() => _selectedIdx = i),
        ),
      1 => const WorkIncomeView(isManager: true),
      2 => const ExpensesInvestmentsView(isManager: true),
      3 => PayrollAndDrawingsView(
          currentUserId: widget.auth.profile.id,
          isManager: true,
        ),
      4 => const WalletsMoneyView(isManager: true),
      5 => const NotificationsInboxView(
          canScanOverdue: false,
          canDispatch: true,
        ),
      6 => _ManagerApprovalsTab(),
      7 => _LockedOwnerPanelCard(
          onSwitchToOwner: () =>
              ref.read(authControllerProvider.notifier).signOut(),
        ),
      _ => _ManagerMeTab(auth: widget.auth),
    };
  }
}

class _ManagerApprovalsTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final approvals =
        ref.watch(approvalsProvider).asData?.value ?? const <ApprovalItem>[];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (approvals.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No high-value requests awaiting Owner review.'),
            ),
          )
        else
          for (final a in approvals)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text('${a.entityType.toUpperCase()} • ${a.amount.format()}'),
                subtitle: Text(
                  'Status: ${a.status}${a.decisionNote != null ? ' • ${a.decisionNote}' : ''}',
                ),
                trailing: StatusBadge(
                  status: a.status == 'pending' ? 'pending_approval' : a.status,
                ),
              ),
            ),
      ],
    );
  }
}

class _LockedOwnerPanelCard extends StatelessWidget {
  const _LockedOwnerPanelCard({required this.onSwitchToOwner});
  final VoidCallback onSwitchToOwner;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 42, color: SksColors.brass),
                const SizedBox(height: 12),
                Text(
                  'Owner Panel Restricted',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Owner equity splits, shared investments, and period locks require an Owner account.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onSwitchToOwner,
                  icon: const Icon(Icons.login, size: 16),
                  label: const Text('Sign Out & Open Owner Login'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ManagerHomeTab extends ConsumerWidget {
  const _ManagerHomeTab({required this.auth, required this.onSwitchTab});
  final AuthAuthenticated auth;
  final ValueChanged<int> onSwitchTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wallets =
        ref.watch(walletsProvider).asData?.value ?? const <WalletBalance>[];
    final jobs = ref.watch(jobsProvider).asData?.value ?? const <JobProfitSummary>[];
    final staffList = ref.watch(staffFinancialsProvider).asData?.value ??
        const <StaffFinancialSummary>[];
    final pendingStaff = staffList
        .where((s) =>
            s.payablePaisa > 0 &&
            s.status == 'active' &&
            s.profileId != auth.profile.id)
        .toList();
    final totalPending = pendingStaff.fold<int>(0, (s, p) => s + p.payablePaisa);
    final totalInvest = jobs.fold<int>(0, (s, j) => s + j.totalCostEPaisa);
    final totalProfit = jobs.fold<int>(0, (s, j) => s + j.netProfitPPaisa);

    return RefreshIndicator(
      onRefresh: () async => invalidateAllLedgerProviders(ref.invalidate),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${auth.profile.fullName} (${auth.profile.staffCode})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Manager Dashboard • Daily Works, Expenses & Joint Salary Control',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () => showCreateJobDialog(context, ref),
                        icon: const Icon(Icons.add_task_outlined, size: 16),
                        label: const Text('New Work Bite'),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: SksColors.managerSlate,
                        ),
                        onPressed: () => showCreateExpenseDialog(
                          context,
                          ref,
                          isManager: true,
                        ),
                        icon: const Icon(Icons.receipt_long_outlined, size: 16),
                        label: const Text('Operating Expense'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => onSwitchTab(3),
                        icon: const Icon(Icons.payments_outlined, size: 16),
                        label: const Text('Staff Salaries'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            color: pendingStaff.isEmpty
                ? SksColors.positiveBg
                : SksColors.warningBg,
            child: ListTile(
              leading: Icon(
                pendingStaff.isEmpty
                    ? Icons.check_circle_outline
                    : Icons.notifications_active_outlined,
                color: pendingStaff.isEmpty
                    ? SksColors.positive
                    : SksColors.warning,
              ),
              title: Text(
                pendingStaff.isEmpty
                    ? 'No pending employee salaries right now'
                    : '${pendingStaff.length} Employee Salary Pending • ${Money(totalPending).format()}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Monthly salaries arrive automatically on the 1st. Managers & Owners manage payouts together.',
              ),
              trailing: Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () async {
                      final res = await ref
                          .read(workforceRepositoryProvider)
                          .syncMonthlyPendingPayroll();
                      invalidateAllLedgerProviders(ref.invalidate);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Synced ${res['accrued_count']} monthly pending salary row(s).',
                            ),
                          ),
                        );
                      }
                    },
                    child: const Text('Sync Month'),
                  ),
                  FilledButton(
                    onPressed: () => onSwitchTab(3),
                    child: const Text('Pay Salaries'),
                  ),
                ],
              ),
            ),
          ),
          if (pendingStaff.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final s in pendingStaff.take(4))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('${s.fullName} (${s.staffCode})'),
                  subtitle: Text('Monthly Rate: ${s.currentMonthlyRate.format()}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        s.payable.format(),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: SksColors.warning,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => showExecutePayoutDialog(
                          context,
                          ref,
                          staffList: staffList,
                          wallets: wallets,
                          currentUserId: auth.profile.id,
                          initialPerson: s,
                        ),
                        child: const Text('Pay Now'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _MgrMetric('Our Works Count', '${jobs.length}'),
              _MgrMetric('Total Invest (E)', Money(totalInvest).format()),
              _MgrMetric('Auto Profit (P)', Money(totalProfit).format(showPlusSign: true)),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'AUTHORIZED WALLETS / PETTY CASH',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: SksColors.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          if (wallets.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('No custody wallets assigned to your account yet.'),
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final w in wallets)
                  SizedBox(
                    width: 210,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.name.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: SksColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              w.balance.format(),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'OUR WORKS — RECENT WORK BITES',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: SksColors.textMuted,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => onSwitchTab(1),
                child: const Text('All Works'),
              ),
            ],
          ),
          if (jobs.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('No works created yet.'),
              ),
            )
          else
            for (final j in jobs.take(4))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('${j.jobCode} • ${j.title}'),
                  subtitle: Text(
                    'Invest ${j.totalCost.format()} • Collected ${j.collected.format()} • Due ${j.due.format()}',
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        j.netProfit.format(showPlusSign: true),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: j.netProfitPPaisa >= 0
                              ? SksColors.positive
                              : SksColors.negative,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      StatusBadge(status: j.status),
                    ],
                  ),
                  onTap: () => onSwitchTab(1),
                ),
              ),
        ],
      ),
    );
  }
}

class _MgrMetric extends StatelessWidget {
  const _MgrMetric(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 190,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: SksColors.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ManagerMeTab extends ConsumerWidget {
  const _ManagerMeTab({required this.auth});
  final AuthAuthenticated auth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = auth.profile;
    final l10n = AppLocalizations.of(context)!;
    final staffList = ref.watch(staffFinancialsProvider).asData?.value ??
        const <StaffFinancialSummary>[];
    final selfFin = staffList.where((s) => s.profileId == p.id).firstOrNull;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${p.fullName} (${p.staffCode})',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text('Role: Manager • Email: ${p.email}'),
                if (p.phone != null) Text('Phone: ${p.phone}'),
                Text('Device Slot: ${auth.session.slot.dbValue}'),
                if (selfFin != null) ...[
                  const Divider(height: 20),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Text('Present Salary: ${selfFin.currentMonthlyRate.format()}'),
                      Text('Pending Salary: ${selfFin.payable.format()}'),
                      Text('Total Paid: ${selfFin.totalPaid.format()}'),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => ref.read(localeProvider.notifier).toggle(),
                      icon: const Icon(Icons.translate, size: 16),
                      label: Text(l10n.languageSwitch),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          ref.read(themeModeProvider.notifier).toggle(),
                      icon: const Icon(Icons.brightness_6_outlined, size: 16),
                      label: const Text('Theme'),
                    ),
                    FilledButton.icon(
                      onPressed: () =>
                          ref.read(authControllerProvider.notifier).signOut(),
                      icon: const Icon(Icons.logout, size: 16),
                      label: Text(l10n.signOutAction),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
