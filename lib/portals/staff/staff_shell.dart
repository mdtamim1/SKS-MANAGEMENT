import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/auth/auth_models.dart';
import '../../core/money/money.dart';
import '../../core/theme/sks_tokens.dart';
import '../../features/ledger/presentation/ledger_providers.dart';
import '../../features/ledger/presentation/widgets/attribution_chip.dart';
import '../../features/notifications/presentation/notification_providers.dart';
import '../../features/notifications/presentation/views/notifications_inbox_view.dart';
import '../../features/workforce/domain/workforce_models.dart';
import '../../features/workforce/presentation/workforce_providers.dart';
import '../../l10n/app_localizations.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/sync_status_pill.dart';

class StaffShell extends ConsumerStatefulWidget {
  const StaffShell({super.key, required this.auth});
  final AuthAuthenticated auth;

  @override
  ConsumerState<StaffShell> createState() => _StaffShellState();
}

class _StaffShellState extends ConsumerState<StaffShell> {
  int _selectedIdx = 0; // 0: Dashboard, 1: History, 2: Alerts, 3: Profile, 4: Locked
  int _historyTab = 0;
  String? _nid;
  bool _showNid = false;
  String _lockedTitle = '';

  @override
  void initState() {
    super.initState();
    _loadNid();
  }

  Future<void> _loadNid() async {
    try {
      final rows = await ref
          .read(supabaseClientProvider)
          .from('profile_sensitive_docs')
          .select('nid_number')
          .eq('profile_id', widget.auth.profile.id)
          .limit(1);
      if (mounted) {
        setState(() {
          _nid = rows.isNotEmpty ? rows.first['nid_number'] as String? : null;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(ledgerRealtimeSyncProvider);

    final l10n = AppLocalizations.of(context)!;
    final profile = widget.auth.profile;
    final uid = profile.id;

    final staffFinAsync = ref.watch(staffFinancialsProvider);
    final summary = staffFinAsync.asData?.value
        .where((s) => s.profileId == uid)
        .firstOrNull;
    final payouts =
        ref.watch(payoutsProvider(uid)).asData?.value ?? const <PayoutRecord>[];
    final accruals = ref.watch(payrollAccrualsProvider(uid)).asData?.value ??
        const <PayrollAccrualRecord>[];
    final advances =
        ref.watch(advancesProvider(uid)).asData?.value ?? const <AdvanceRecord>[];
    final entries = ref
            .watch(partyEntriesProvider((personId: uid, ledgerBook: null)))
            .asData
            ?.value ??
        const <PartyEntryRecord>[];

    final currentRate = summary?.currentMonthlyRate ?? Money.zero;
    final lastSalary = summary?.lastSalaryCash ?? Money.zero;
    final totalPaid = summary?.totalPaid ?? Money.zero;
    final advance = summary?.remainingAdvance ?? Money.zero;
    final payable = summary?.payable ?? Money.zero;
    final unreadCount = ref.watch(unreadNotificationCountProvider);

    Widget buildBody() {
      return RefreshIndicator(
        onRefresh: () async {
          invalidateAllLedgerProviders(ref.invalidate);
          await _loadNid();
        },
        child: switch (_selectedIdx) {
          0 => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${profile.fullName} (${profile.staffCode})',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${profile.designation ?? 'Staff'} • ${profile.email}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (_nid != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Text(
                                _showNid ? 'NID: $_nid' : 'NID: ••••••••',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () =>
                                    setState(() => _showNid = !_showNid),
                                child: Text(_showNid ? 'Hide' : 'View'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (payable.paisa > 0) ...[
                  Card(
                    color: SksColors.warningBg,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.notifications_active_outlined,
                            color: SksColors.warning,
                            size: 28,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${l10n.pendingSalaryLabel}: ${payable.format()}${summary?.latestPayrollMonth != null ? ' (${summary!.latestPayrollMonth})' : ''}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: SksColors.inkNavy,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'আপনার নির্ধারিত বেতন পেন্ডিং হিসেবে যুক্ত হয়েছে — কোম্পানি পরিশোধ করলে তা পরিশোধিত আয়ে যুক্ত হবে।',
                                  style: TextStyle(fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (staffFinAsync.isLoading)
                  const LinearProgressIndicator()
                else
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _MetricTile(
                        'বর্তমান বেতন • Present Salary',
                        currentRate.format(),
                      ),
                      _MetricTile(
                        '${l10n.pendingSalaryLabel} • Pending',
                        payable.format(),
                        accent: payable.paisa > 0 ? SksColors.warning : null,
                      ),
                      _MetricTile(
                        '${l10n.paidSalaryLabel} • Paid Total',
                        totalPaid.format(),
                        accent: SksColors.positive,
                      ),
                      _MetricTile(
                        'শেষ বেতন • Last Salary',
                        lastSalary.format(),
                      ),
                      _MetricTile('বাকি অগ্রিম • Advance', advance.format()),
                    ],
                  ),
                const SizedBox(height: 20),
                const Text(
                  'RECENT PAYOUT RECEIPTS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: SksColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                if (payouts.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text('No salary or bill payouts recorded yet.'),
                    ),
                  )
                else
                  for (final p in payouts.take(4))
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text('${p.payoutNo} • ${p.payoutKind}'),
                        subtitle: Text('${p.payoutDate} • ${p.channel}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              p.cashPaid.format(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            IconButton(
                              tooltip: 'PDF Payslip',
                              icon: const Icon(
                                Icons.picture_as_pdf_outlined,
                                size: 18,
                              ),
                              onPressed: () => ref
                                  .read(payslipPdfServiceProvider)
                                  .shareOrDownloadPayslip(
                                    payout: p,
                                    recipientName: profile.fullName,
                                    recipientStaffCode: profile.staffCode,
                                    designation: profile.designation,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          1 => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: SegmentedButton<int>(
                    segments: [
                      ButtonSegment(
                        value: 0,
                        label: Text('Payouts (${payouts.length})'),
                      ),
                      ButtonSegment(
                        value: 1,
                        label: Text('Payroll (${accruals.length})'),
                      ),
                      ButtonSegment(
                        value: 2,
                        label: Text('Advances (${advances.length})'),
                      ),
                      ButtonSegment(
                        value: 3,
                        label: Text('Ledger (${entries.length})'),
                      ),
                    ],
                    selected: {_historyTab},
                    onSelectionChanged: (s) =>
                        setState(() => _historyTab = s.first),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_historyTab == 0) ...[
                        if (payouts.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('No payouts yet.'),
                            ),
                          )
                        else
                          for (final p in payouts)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text('${p.payoutNo} • ${p.channel}'),
                                subtitle: Text(
                                  '${p.payoutDate} • Gross ${p.grossSettled.format()} − Adv ${p.advanceRecovered.format()}',
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          p.cashPaid.format(),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                        StatusBadge(status: p.status),
                                      ],
                                    ),
                                    IconButton(
                                      tooltip: 'PDF Payslip',
                                      icon: const Icon(
                                        Icons.picture_as_pdf_outlined,
                                        size: 18,
                                      ),
                                      onPressed: () => ref
                                          .read(payslipPdfServiceProvider)
                                          .shareOrDownloadPayslip(
                                            payout: p,
                                            recipientName: profile.fullName,
                                            recipientStaffCode: profile.staffCode,
                                            designation: profile.designation,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                      ] else if (_historyTab == 1) ...[
                        if (accruals.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('No monthly payroll accruals yet.'),
                            ),
                          )
                        else
                          for (final a in accruals)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text(
                                  '${a.payrollMonth} • ${a.workedDays}/${a.calendarDaysInMonth} days',
                                ),
                                subtitle: Text(
                                  'Prorated ${Money(a.proratedSalaryPaisa).format()} + Bonus ${Money(a.bonusPaisa).format()}',
                                ),
                                trailing: Text(
                                  a.grossAccrued.format(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                      ] else if (_historyTab == 2) ...[
                        if (advances.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('No salary advances issued.'),
                            ),
                          )
                        else
                          for (final a in advances)
                            Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                title: Text('${a.advanceDate} • ${a.notes ?? 'Advance'}'),
                                subtitle: StatusBadge(status: a.status),
                                trailing: Text(
                                  a.amount.format(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                      ] else ...[
                        if (entries.isEmpty)
                          const Card(
                            child: Padding(
                              padding: EdgeInsets.all(14),
                              child: Text('No personal ledger entries yet.'),
                            ),
                          )
                        else
                          for (final e in entries)
                            Card(
                              margin: const EdgeInsets.only(bottom: 6),
                              child: ListTile(
                                dense: true,
                                title: Text(e.description),
                                subtitle: Text('${e.entryDate} • ${e.ledgerBook}'),
                                trailing: Text(
                                  e.amount.format(showPlusSign: true),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: e.amountPaisa >= 0
                                        ? SksColors.positive
                                        : SksColors.negative,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          2 => const NotificationsInboxView(
              canScanOverdue: false,
              canDispatch: false,
            ),
          4 => Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Card(
                  margin: const EdgeInsets.all(24),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline,
                            size: 40, color: SksColors.brass),
                        const SizedBox(height: 12),
                        Text(
                          '$_lockedTitle Restricted',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Staff accounts can only view personal salary, pending dues, advances, and slips.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () =>
                              ref.read(authControllerProvider.notifier).signOut(),
                          icon: const Icon(Icons.login, size: 16),
                          label: const Text('Switch Account'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          _ => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${profile.fullName} (${profile.staffCode})',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text('Role: Staff • Email: ${profile.email}'),
                        if (profile.phone != null) Text('Phone: ${profile.phone}'),
                        Text('Device Slot: ${widget.auth.session.slot.dbValue}'),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () =>
                                  ref.read(localeProvider.notifier).toggle(),
                              icon: const Icon(Icons.translate, size: 16),
                              label: Text(l10n.languageSwitch),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  ref.read(themeModeProvider.notifier).toggle(),
                              icon: const Icon(
                                Icons.brightness_6_outlined,
                                size: 16,
                              ),
                              label: const Text('Theme'),
                            ),
                            FilledButton.icon(
                              onPressed: () => ref
                                  .read(authControllerProvider.notifier)
                                  .signOut(),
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
            ),
        },
      );
    }

    Widget buildSidebar({bool closeDrawer = false}) {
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
                    const SksLogo(size: 32, variant: SksLogoVariant.reversed),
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
                            'STAFF PORTAL',
                            style: TextStyle(
                              color: SksColors.positive,
                              fontWeight: FontWeight.w700,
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
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    _StaffNavRow(
                      icon: Icons.dashboard_outlined,
                      label: l10n.navOverview,
                      active: _selectedIdx == 0,
                      onTap: () {
                        setState(() => _selectedIdx = 0);
                        if (closeDrawer && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    _StaffNavRow(
                      icon: Icons.lock_outline,
                      label: '${l10n.panelOwner} (Locked)',
                      active: _selectedIdx == 4 && _lockedTitle == l10n.panelOwner,
                      onTap: () {
                        setState(() {
                          _selectedIdx = 4;
                          _lockedTitle = l10n.panelOwner;
                        });
                        if (closeDrawer && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    _StaffNavRow(
                      icon: Icons.lock_outline,
                      label: '${l10n.panelManager} (Locked)',
                      active: _selectedIdx == 4 && _lockedTitle == l10n.panelManager,
                      onTap: () {
                        setState(() {
                          _selectedIdx = 4;
                          _lockedTitle = l10n.panelManager;
                        });
                        if (closeDrawer && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    _StaffNavRow(
                      icon: Icons.history,
                      label: 'Salary & Advance History',
                      active: _selectedIdx == 1,
                      onTap: () {
                        setState(() => _selectedIdx = 1);
                        if (closeDrawer && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    _StaffNavRow(
                      icon: Icons.notifications_none_outlined,
                      label: unreadCount > 0
                          ? '${l10n.navNotifications} ($unreadCount)'
                          : l10n.navNotifications,
                      active: _selectedIdx == 2,
                      onTap: () {
                        setState(() => _selectedIdx = 2);
                        if (closeDrawer && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    _StaffNavRow(
                      icon: Icons.person_outline,
                      label: 'My Profile',
                      active: _selectedIdx == 3,
                      onTap: () {
                        setState(() => _selectedIdx = 3);
                        if (closeDrawer && Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        if (isDesktop) {
          return Scaffold(
            body: Row(
              children: [
                buildSidebar(),
                Expanded(
                  child: Column(
                    children: [
                      AppBar(
                        automaticallyImplyLeading: false,
                        title: Text(l10n.portalStaff),
                        actions: [
                          const SyncStatusPill(),
                          IconButton(
                            tooltip: l10n.languageSwitch,
                            onPressed: () =>
                                ref.read(localeProvider.notifier).toggle(),
                            icon: const Icon(Icons.translate),
                          ),
                          IconButton(
                            tooltip: l10n.signOutAction,
                            onPressed: () => ref
                                .read(authControllerProvider.notifier)
                                .signOut(),
                            icon: const Icon(Icons.logout),
                          ),
                        ],
                      ),
                      Expanded(child: buildBody()),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const SksLogo(size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    l10n.portalStaff,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SyncStatusPill(),
              ],
            ),
            actions: [
              IconButton(
                tooltip: l10n.languageSwitch,
                onPressed: () => ref.read(localeProvider.notifier).toggle(),
                icon: const Icon(Icons.translate),
              ),
              IconButton(
                tooltip: l10n.signOutAction,
                onPressed: () =>
                    ref.read(authControllerProvider.notifier).signOut(),
                icon: const Icon(Icons.logout),
              ),
            ],
          ),
          drawer: Drawer(child: buildSidebar(closeDrawer: true)),
          body: buildBody(),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _selectedIdx > 3 ? 0 : _selectedIdx,
            onDestinationSelected: (idx) => setState(() => _selectedIdx = idx),
            destinations: [
              const NavigationDestination(
                  icon: Icon(Icons.home_outlined), label: 'Dashboard'),
              const NavigationDestination(
                  icon: Icon(Icons.history), label: 'History'),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  label: Text('$unreadCount'),
                  child: const Icon(Icons.notifications_none_outlined),
                ),
                label: 'Alerts',
              ),
              const NavigationDestination(
                  icon: Icon(Icons.person_outline), label: 'Profile'),
            ],
          ),
        );
      },
    );
  }
}

class _StaffNavRow extends StatelessWidget {
  const _StaffNavRow({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: active ? const Color(0x1AFFFFFF) : const Color(0x00000000),
          border: Border(
            left: BorderSide(
              color: active ? SksColors.positive : const Color(0x00000000),
              width: 3,
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: active ? SksColors.positive : SksColors.textSecondaryDark,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: active
                      ? const Color(0xFFFFFFFF)
                      : SksColors.textSecondaryDark,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile(this.label, this.value, {this.accent});
  final String label;
  final String value;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: accent ?? SksColors.inkNavy,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
