import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/money/money.dart';
import '../../core/theme/sks_tokens.dart';
import '../../features/ledger/data/csv_export_stub.dart'
    if (dart.library.js_interop) '../../features/ledger/data/csv_export_web.dart';
import '../../features/ledger/domain/ledger_models.dart';
import '../../features/ledger/presentation/ledger_providers.dart';
import '../../features/ledger/presentation/views/expenses_investments_view.dart';
import '../../features/ledger/presentation/views/owner_overview_view.dart';
import '../../features/ledger/presentation/views/people_directory_view.dart';
import '../../features/ledger/presentation/views/wallets_money_view.dart';
import '../../features/ledger/presentation/views/work_income_view.dart';
import '../../features/ledger/presentation/widgets/attribution_chip.dart';
import '../../features/ledger/presentation/widgets/command_palette_dialog.dart';
import '../../features/ledger/presentation/widgets/expense_dialogs.dart';
import '../../features/ledger/presentation/widgets/job_dialogs.dart';
import '../../features/notifications/presentation/notification_providers.dart';
import '../../features/notifications/presentation/views/notifications_inbox_view.dart';
import '../../features/workforce/presentation/views/approvals_and_audit_view.dart';
import '../../features/workforce/presentation/views/payroll_and_drawings_view.dart';
import '../../features/workforce/presentation/workforce_providers.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/sync_status_pill.dart';

class OwnerShell extends ConsumerStatefulWidget {
  const OwnerShell({super.key, required this.auth});
  final AuthAuthenticated auth;

  @override
  ConsumerState<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends ConsumerState<OwnerShell> {
  int _selectedIdx = 0;
  String? _focusJobId;

  void _navigateTo(int navIdx, {String? jobId}) {
    setState(() {
      _selectedIdx = navIdx;
      _focusJobId = jobId;
    });
  }

  void _openCommandPalette() {
    final jobs = ref.read(jobsProvider).asData?.value ?? const <JobProfitSummary>[];
    final expenses =
        ref.read(expensesProvider).asData?.value ?? const <ExpenseRecord>[];
    final people =
        ref.read(directoryProfilesProvider(null)).asData?.value ??
            const <UserProfile>[];

    showCommandPaletteDialog(
      context,
      jobs: jobs,
      expenses: expenses,
      people: people,
      onNavigate: _navigateTo,
      onNewJob: () => showCreateJobDialog(context, ref),
      onNewExpense: () =>
          showCreateExpenseDialog(context, ref, isManager: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(ledgerRealtimeSyncProvider);
    final pendingApprovals = ref.watch(pendingApprovalCountProvider);
    final unreadNotifs = ref.watch(unreadNotificationCountProvider);

    final l10n = AppLocalizations.of(context)!;
    final items = [
      (Icons.dashboard_outlined, l10n.navOverview), // 0
      (Icons.account_balance_outlined, l10n.navOwners), // 1
      (Icons.engineering_outlined, l10n.navManagers), // 2
      (Icons.groups_outlined, l10n.navStaff), // 3
      (Icons.trending_up_outlined, l10n.navWorkIncome), // 4
      (Icons.receipt_long_outlined, l10n.navWorkExpenses), // 5
      (Icons.account_balance_wallet_outlined, l10n.navWallets), // 6
      (Icons.payments_outlined, l10n.navPayroll), // 7
      (
        Icons.notifications_none_outlined,
        unreadNotifs > 0
            ? '${l10n.navNotifications} ($unreadNotifs)'
            : l10n.navNotifications,
      ), // 8
      (
        Icons.fact_check_outlined,
        pendingApprovals > 0
            ? '${l10n.navAudit} ($pendingApprovals)'
            : l10n.navAudit,
      ), // 9
    ];

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _openCommandPalette,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _openCommandPalette,
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 900;
            if (isDesktop) {
              return Scaffold(
                body: Row(
                  children: [
                    _buildDesktopSidebar(context, l10n, items),
                    Expanded(
                      child: Column(
                        children: [
                          _buildTopBar(context, l10n, isDesktop: true),
                          Expanded(child: _buildActiveView(context, l10n)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }

            final mobileSelectedIdx = switch (_selectedIdx) {
              0 => 0,
              4 => 1,
              5 => 2,
              6 => 3,
              _ => 4,
            };

            return Scaffold(
              appBar: PreferredSize(
                preferredSize: const Size.fromHeight(60),
                child: _buildTopBar(context, l10n, isDesktop: false),
              ),
              body: _buildActiveView(context, l10n),
              bottomNavigationBar: NavigationBar(
                selectedIndex: mobileSelectedIdx,
                onDestinationSelected: (idx) {
                  switch (idx) {
                    case 0:
                      _navigateTo(0);
                    case 1:
                      _navigateTo(4);
                    case 2:
                      _navigateTo(5);
                    case 3:
                      _navigateTo(6);
                    case 4:
                      _showMoreMenu(context, items);
                  }
                },
                destinations: [
                  NavigationDestination(
                    icon: Icon(items[0].$1),
                    label: l10n.navOverview,
                  ),
                  NavigationDestination(
                    icon: Icon(items[4].$1),
                    label: 'Work',
                  ),
                  NavigationDestination(
                    icon: Icon(items[5].$1),
                    label: 'Vouchers',
                  ),
                  NavigationDestination(
                    icon: Icon(items[6].$1),
                    label: 'Wallets',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.menu),
                    label: 'More',
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _showMoreMenu(
    BuildContext context,
    List<(IconData, String)> items,
  ) {
    final extraIndices = [1, 2, 3, 7, 8, 9];
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'MORE WORKSPACE MODULES',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: SksColors.textMuted,
                  ),
                ),
              ),
            ),
            for (final idx in extraIndices)
              ListTile(
                leading: Icon(items[idx].$1),
                title: Text(items[idx].$2),
                selected: _selectedIdx == idx,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _navigateTo(idx);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveView(BuildContext context, AppLocalizations l10n) {
    return switch (_selectedIdx) {
      0 => OwnerOverviewView(onNavigate: _navigateTo),
      1 => const PeopleDirectoryView(roleFilter: AppRole.owner),
      2 => const PeopleDirectoryView(roleFilter: AppRole.manager),
      3 => const PeopleDirectoryView(roleFilter: AppRole.staff),
      4 => WorkIncomeView(
          isManager: false,
          initialSelectedJobId: _focusJobId,
        ),
      5 => const ExpensesInvestmentsView(isManager: false),
      6 => const WalletsMoneyView(isManager: false),
      7 => PayrollAndDrawingsView(
          currentUserId: widget.auth.profile.id,
          isManager: false,
        ),
      8 => const NotificationsInboxView(
          canScanOverdue: true,
          canDispatch: true,
        ),
      9 => ApprovalsAndAuditView(
          currentUserId: widget.auth.profile.id,
          isSuperAdmin: false,
          extraReportHeader: const _ReportsAndPnlView(),
        ),
      _ => OwnerOverviewView(onNavigate: _navigateTo),
    };
  }

  Widget _buildDesktopSidebar(
    BuildContext context,
    AppLocalizations l10n,
    List<(IconData, String)> items,
  ) {
    return Container(
      width: 248,
      color: SksColors.inkNavy,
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
                        'OWNER PORTAL',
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
          const Divider(color: SksColors.borderDark, height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final active = _selectedIdx == i;
                return InkWell(
                  onTap: () => _navigateTo(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? const Color(0x1AFFFFFF)
                          : const Color(0x00000000),
                      border: Border(
                        left: BorderSide(
                          color: active
                              ? SksColors.brassDark
                              : const Color(0x00000000),
                          width: 3,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          items[i].$1,
                          size: 18,
                          color: active
                              ? SksColors.brassDark
                              : SksColors.textSecondaryDark,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            items[i].$2,
                            style: TextStyle(
                              color: active
                                  ? const Color(0xFFFFFFFF)
                                  : SksColors.textSecondaryDark,
                              fontWeight:
                                  active ? FontWeight.w600 : FontWeight.w400,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Text(
              '${widget.auth.profile.fullName}\n${widget.auth.profile.staffCode} • ${widget.auth.session.slot.dbValue}',
              style: const TextStyle(
                color: SksColors.textSecondaryDark,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    AppLocalizations l10n, {
    required bool isDesktop,
  }) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        children: [
          if (!isDesktop) ...[
            const SksLogo(size: 30),
            const SizedBox(width: 10),
          ],
          const SyncStatusPill(),
          const SizedBox(width: 10),
          if (isDesktop)
            OutlinedButton.icon(
              onPressed: _openCommandPalette,
              icon: const Icon(Icons.search, size: 16),
              label: const Text('Command Search (Ctrl+K)'),
            )
          else
            IconButton(
              tooltip: 'Command Search',
              onPressed: _openCommandPalette,
              icon: const Icon(Icons.search),
            ),
          const Spacer(),
          IconButton(
            tooltip: l10n.navNotifications,
            onPressed: () => _navigateTo(8),
            icon: Badge(
              isLabelVisible: ref.watch(unreadNotificationCountProvider) > 0,
              label: Text('${ref.watch(unreadNotificationCountProvider)}'),
              child: const Icon(Icons.notifications_none_outlined, size: 19),
            ),
          ),
          IconButton(
            tooltip: 'Toggle Light / Dark Theme',
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 18,
            ),
          ),
          OutlinedButton(
            onPressed: () => ref.read(localeProvider.notifier).toggle(),
            child: Text(l10n.languageSwitch),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout, size: 16),
            label: Text(isDesktop ? l10n.signOutAction : 'Exit'),
          ),
        ],
      ),
    );
  }
}

class _ReportsAndPnlView extends ConsumerWidget {
  const _ReportsAndPnlView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pnl = ref.watch(companyPnlProvider).asData?.value ?? CompanyPnlSummary.empty;
    final jobs = ref.watch(jobsProvider).asData?.value ?? const <JobProfitSummary>[];
    final expenses =
        ref.watch(expensesProvider).asData?.value ?? const <ExpenseRecord>[];
    final sectors =
        ref.watch(expenseSectorsProvider).asData?.value ?? const <ExpenseSector>[];
    final sectorMap = <String, String>{for (final s in sectors) s.id: s.nameEn};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () async {
                final csv = buildJobsCsv(jobs);
                await downloadCsvFile('sks_company_jobs_pnl.csv', csv);
              },
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Export Jobs P&L CSV'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final csv = buildExpensesCsv(expenses, sectorMap);
                await downloadCsvFile('sks_company_vouchers.csv', csv);
              },
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Export Vouchers CSV'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'COMPANY P&L STATEMENT & FREE CASH BRIDGE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: SksColors.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                _PnlLine('Total Job Profit (Σ P_j)', Money(pnl.totalJobProfitPaisa)),
                _PnlLine(
                  'Less: Non-Job Operating Expenses',
                  Money(-pnl.nonJobOperatingExpensesPaisa),
                ),
                _PnlLine(
                  'Less: Non-Job Payroll',
                  Money(-pnl.nonJobPayrollPaisa),
                ),
                const Divider(height: 16),
                _PnlLine(
                  'Net Company Profit',
                  Money(pnl.netCompanyProfitPaisa),
                  bold: true,
                ),
                const Divider(height: 20),
                _PnlLine('Total Cash Across Wallets', Money(pnl.totalWalletCashPaisa)),
                _PnlLine(
                  'Less: Unpaid Staff Payables',
                  Money(-pnl.unpaidStaffPayablesPaisa),
                ),
                _PnlLine(
                  'Less: Undrawn Owner Obligations',
                  Money(-pnl.undrawnOwnerObligationsPaisa),
                ),
                const Divider(height: 16),
                _PnlLine(
                  'Company Free Cash (Cap on Owner Profit Allocations)',
                  Money(pnl.companyFreeCashPaisa),
                  bold: true,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PnlLine extends StatelessWidget {
  const _PnlLine(this.label, this.amount, {this.bold = false});
  final String label;
  final Money amount;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            amount.format(showPlusSign: amount.isNegative),
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
