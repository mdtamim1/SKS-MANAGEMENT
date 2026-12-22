import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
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
    const tabs = [
      (Icons.home_outlined, 'Home'),
      (Icons.work_outline, 'Jobs'),
      (Icons.receipt_long_outlined, 'Expenses'),
      (Icons.payments_outlined, 'Payouts'),
      (Icons.person_outline, 'Me'),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: SksColors.managerSlate,
        foregroundColor: const Color(0xFFFFFFFF),
        title: Row(
          children: [
            const SksLogo(size: 28, variant: SksLogoVariant.reversed),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.portalManager,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            const SyncStatusPill(),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () {
              showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (ctx) => const SizedBox(
                  height: 540,
                  child: NotificationsInboxView(
                    canScanOverdue: false,
                    canDispatch: true,
                  ),
                ),
              );
            },
            icon: Badge(
              isLabelVisible: ref.watch(unreadNotificationCountProvider) > 0,
              label: Text('${ref.watch(unreadNotificationCountProvider)}'),
              child: const Icon(Icons.notifications_none_outlined),
            ),
          ),
          IconButton(
            tooltip: l10n.languageSwitch,
            onPressed: () => ref.read(localeProvider.notifier).toggle(),
            icon: const Icon(Icons.translate),
          ),
          IconButton(
            tooltip: l10n.signOutAction,
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: switch (_selectedIdx) {
        0 => _ManagerHomeTab(
            auth: widget.auth,
            onSwitchTab: (i) => setState(() => _selectedIdx = i),
          ),
        1 => const WorkIncomeView(isManager: true),
        2 => const ExpensesInvestmentsView(isManager: true),
        3 => _ManagerMoneyAndPayoutsTab(currentUserId: widget.auth.profile.id),
        _ => _ManagerMeTab(auth: widget.auth),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIdx,
        onDestinationSelected: (idx) => setState(() => _selectedIdx = idx),
        destinations: [
          for (final t in tabs)
            NavigationDestination(icon: Icon(t.$1), label: t.$2),
        ],
      ),
    );
  }
}

class _ManagerMoneyAndPayoutsTab extends ConsumerStatefulWidget {
  const _ManagerMoneyAndPayoutsTab({required this.currentUserId});
  final String currentUserId;

  @override
  ConsumerState<_ManagerMoneyAndPayoutsTab> createState() =>
      _ManagerMoneyAndPayoutsTabState();
}

class _ManagerMoneyAndPayoutsTabState
    extends ConsumerState<_ManagerMoneyAndPayoutsTab> {
  int _subTab = 0; // 0 = Staff Payouts & Advances, 1 = Wallets, 2 = My Requests

  @override
  Widget build(BuildContext context) {
    final approvals =
        ref.watch(approvalsProvider).asData?.value ?? const <ApprovalItem>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: SegmentedButton<int>(
            segments: [
              const ButtonSegment(value: 0, label: Text('Payouts & Advances')),
              const ButtonSegment(value: 1, label: Text('Wallets')),
              ButtonSegment(
                value: 2,
                label: Text('My Approvals (${approvals.length})'),
              ),
            ],
            selected: {_subTab},
            onSelectionChanged: (s) => setState(() => _subTab = s.first),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (_subTab) {
            0 => PayrollAndDrawingsView(
                currentUserId: widget.currentUserId,
                isManager: true,
              ),
            1 => const WalletsMoneyView(isManager: true),
            _ => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (approvals.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'No high-value requests awaiting Owner review.',
                        ),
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
                            status: a.status == 'pending'
                                ? 'pending_approval'
                                : a.status,
                          ),
                        ),
                      ),
                ],
              ),
          },
        ),
      ],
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
                    'Daily Operations & Field Hishab • ${auth.session.slot.dbValue}',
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
                        label: const Text('New Job'),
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
                        label: const Text('Staff Payouts'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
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
                  'RECENT JOBS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: SksColors.textMuted,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => onSwitchTab(1),
                child: const Text('All Jobs'),
              ),
            ],
          ),
          if (jobs.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text('No jobs visible yet.'),
              ),
            )
          else
            for (final j in jobs.take(4))
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text('${j.jobCode} • ${j.title}'),
                  subtitle: Text('Rev ${j.revenue.format()} • Due ${j.due.format()}'),
                  trailing: StatusBadge(status: j.status),
                  onTap: () => onSwitchTab(1),
                ),
              ),
        ],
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
    final staffList =
        ref.watch(staffFinancialsProvider).asData?.value ?? const <StaffFinancialSummary>[];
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
                      Text('Total Earned: ${selfFin.totalEarned.format()}'),
                      Text('Payable: ${selfFin.payable.format()}'),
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
