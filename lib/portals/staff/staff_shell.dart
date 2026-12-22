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
  int _selectedIdx = 0;
  int _historyTab = 0;
  String? _nid;
  bool _showNid = false;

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
    final totalEarned = summary?.totalEarned ?? Money.zero;
    final advance = summary?.remainingAdvance ?? Money.zero;
    final payable = summary?.payable ?? Money.zero;
    final unreadCount = ref.watch(unreadNotificationCountProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const SksLogo(size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l10n.portalStaff,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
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
            onPressed: () => ref.read(authControllerProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: RefreshIndicator(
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
                        'শেষ বেতন • Last Salary',
                        lastSalary.format(),
                      ),
                      _MetricTile('মোট আয় • Total Earned', totalEarned.format()),
                      _MetricTile('বাকি অগ্রিম • Advance', advance.format()),
                      _MetricTile('বকেয়া • Payable', payable.format()),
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
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIdx,
        onDestinationSelected: (idx) => setState(() => _selectedIdx = idx),
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: unreadCount > 0,
              label: Text('$unreadCount'),
              child: const Icon(Icons.notifications_none_outlined),
            ),
            label: 'Alerts',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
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
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: SksColors.inkNavy,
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
