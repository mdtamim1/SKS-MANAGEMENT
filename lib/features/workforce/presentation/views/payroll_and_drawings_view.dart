import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../ledger/domain/ledger_models.dart';
import '../../../ledger/presentation/ledger_providers.dart';
import '../../../ledger/presentation/widgets/attribution_chip.dart';
import '../../../ledger/presentation/widgets/tallykhata_summary_banners.dart';
import '../../../notifications/presentation/notification_providers.dart';
import '../../domain/workforce_models.dart';
import '../widgets/payroll_dialogs.dart';
import '../workforce_providers.dart';

class PayrollAndDrawingsView extends ConsumerStatefulWidget {
  const PayrollAndDrawingsView({
    super.key,
    required this.currentUserId,
    required this.isManager,
  });

  final String currentUserId;
  final bool isManager;

  @override
  ConsumerState<PayrollAndDrawingsView> createState() =>
      _PayrollAndDrawingsViewState();
}

class _PayrollAndDrawingsViewState
    extends ConsumerState<PayrollAndDrawingsView> {
  int _tabIdx = 0; // 0 = Staff Compensation, 1 = Owner Drawings

  @override
  Widget build(BuildContext context) {
    final staffAsync = ref.watch(staffFinancialsProvider);
    final payouts =
        ref.watch(payoutsProvider(null)).asData?.value ?? const <PayoutRecord>[];
    final advances =
        ref.watch(advancesProvider(null)).asData?.value ?? const <AdvanceRecord>[];
    final ownerTx =
        ref.watch(ownerTransactionsProvider).asData?.value ??
            const <OwnerTransactionRecord>[];
    final wallets =
        ref.watch(walletsProvider).asData?.value ?? const <WalletBalance>[];
    final owners =
        ref.watch(ownerPositionsProvider).asData?.value ?? const <OwnerPosition>[];

    final staff = staffAsync.asData?.value ?? const <StaffFinancialSummary>[];
    final staffNameMap = <String, String>{
      for (final s in staff) s.profileId: '${s.fullName} (${s.staffCode})',
    };
    final staffMap = <String, StaffFinancialSummary>{
      for (final s in staff) s.profileId: s,
    };
    final ownerNameMap = <String, String>{
      for (final o in owners) o.ownerId: '${o.fullName} (${o.staffCode})',
    };

    final totalPayables = staff.fold<int>(0, (sum, s) => sum + s.payablePaisa);
    final totalPaidAll = staff.fold<int>(0, (sum, s) => sum + s.totalPaidPaisa);
    final totalAdvances =
        staff.fold<int>(0, (sum, s) => sum + s.remainingAdvancePaisa);
    final payrollTargets = widget.isManager
        ? staff
            .where((s) => s.role == 'staff' && s.profileId != widget.currentUserId)
            .toList()
        : staff;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!widget.isManager)
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Staff & Manager Payroll')),
                    ButtonSegment(value: 1, label: Text('Owner Drawings')),
                  ],
                  selected: {_tabIdx},
                  onSelectionChanged: (s) => setState(() => _tabIdx = s.first),
                ),
              if (_tabIdx == 0) ...[
                FilledButton.icon(
                  onPressed: payrollTargets.isEmpty
                      ? null
                      : () => showRunPayrollDialog(
                            context,
                            ref,
                            staffList: payrollTargets,
                          ),
                  icon: const Icon(Icons.calendar_month_outlined, size: 16),
                  label: const Text('Run Monthly Payroll'),
                ),
                OutlinedButton.icon(
                  onPressed: staff.isEmpty
                      ? null
                      : () => showGiveAdvanceDialog(
                            context,
                            ref,
                            staffList: staff,
                            wallets: wallets,
                            currentUserId: widget.currentUserId,
                          ),
                  icon: const Icon(Icons.fast_forward_outlined, size: 16),
                  label: const Text('Give Advance'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: SksColors.brass),
                  onPressed: staff.isEmpty
                      ? null
                      : () => showExecutePayoutDialog(
                            context,
                            ref,
                            staffList: staff,
                            wallets: wallets,
                            currentUserId: widget.currentUserId,
                          ),
                  icon: const Icon(Icons.payments_outlined, size: 16),
                  label: const Text('Execute Payout'),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: owners.isEmpty
                      ? null
                      : () => showRecordDrawingDialog(
                            context,
                            ref,
                            owners: owners,
                            wallets: wallets,
                            currentUserId: widget.currentUserId,
                          ),
                  icon: const Icon(Icons.account_balance_wallet_outlined, size: 16),
                  label: const Text('Record Owner Drawing'),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        if (staffAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: _tabIdx == 1 && !widget.isManager
              ? _OwnerDrawingsTab(
                  owners: owners,
                  drawings:
                      ownerTx.where((t) => t.txType == 'drawing').toList(),
                  ownerNameMap: ownerNameMap,
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const PendingSalaryOverviewBanner(),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        _KpiBox(
                          'PENDING SALARIES (PAYABLE)',
                          Money(totalPayables),
                          totalPayables > 0
                              ? SksColors.warning
                              : SksColors.positive,
                        ),
                        _KpiBox(
                          'TOTAL SALARIES PAID',
                          Money(totalPaidAll),
                          SksColors.positive,
                        ),
                        _KpiBox(
                          'OUTSTANDING ADVANCES',
                          Money(totalAdvances),
                          SksColors.inkNavy,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'STAFF & MANAGER BALANCES (TAP FOR FULL FINANCIAL PROFILE)',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: SksColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (staff.isEmpty)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('No active staff or manager profiles yet.'),
                        ),
                      )
                    else
                      for (final s in staff)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            onTap: () => showStaffProfileSheet(
                              context,
                              ref,
                              summary: s,
                              wallets: wallets,
                              currentUserId: widget.currentUserId,
                              isManager: widget.isManager,
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${s.fullName} (${s.staffCode} • ${formatRoleShort(s.role)})',
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                StatusBadge(status: s.status),
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Rate: ${s.currentMonthlyRate.format()} • Pending: ${s.payable.format()} • Paid: ${s.totalPaid.format()} • Adv: ${s.remainingAdvance.format()}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    if (!widget.isManager ||
                                        (s.role == 'staff' &&
                                            s.profileId != widget.currentUserId))
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () => showSetSalaryRateDialog(
                                          context,
                                          ref,
                                          person: s,
                                        ),
                                        icon: const Icon(Icons.edit_note, size: 15),
                                        label: const Text('Set Rate'),
                                      ),
                                    if (s.profileId != widget.currentUserId &&
                                        s.payablePaisa > 0)
                                      FilledButton.tonalIcon(
                                        style: FilledButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 4,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () => showExecutePayoutDialog(
                                          context,
                                          ref,
                                          staffList: staff,
                                          wallets: wallets,
                                          currentUserId: widget.currentUserId,
                                          initialPerson: s,
                                        ),
                                        icon: const Icon(
                                          Icons.payments_outlined,
                                          size: 15,
                                        ),
                                        label: const Text('Pay Now'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text(
                                  'PAYABLE',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: SksColors.textMuted,
                                  ),
                                ),
                                Text(
                                  s.payable.format(),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: s.payablePaisa > 0
                                        ? SksColors.warning
                                        : SksColors.positive,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    const SizedBox(height: 18),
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
                          child: Text('No payouts executed yet.'),
                        ),
                      )
                    else
                      for (final p in payouts.take(15))
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${p.payoutNo} • ${staffNameMap[p.personId] ?? p.personId}',
                                        style: const TextStyle(fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    Text(
                                      'Cash ${p.cashPaid.format()}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        final rec = staffMap[p.personId];
                                        ref
                                            .read(payslipPdfServiceProvider)
                                            .shareOrDownloadPayslip(
                                              payout: p,
                                              recipientName: rec?.fullName ?? p.personId,
                                              recipientStaffCode: rec?.staffCode ?? '',
                                              designation: rec?.designation,
                                            );
                                      },
                                      icon: const Icon(
                                        Icons.picture_as_pdf_outlined,
                                        size: 15,
                                      ),
                                      label: const Text('PDF Slip'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    StatusBadge(status: p.status),
                                    Text(
                                      '${p.payoutDate} • ${p.channel} • Gross ${p.grossSettled.format()} (Adv rec ${p.advanceRecovered.format()})',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                AttributionChip(
                                  createdByName: p.createdByName,
                                  createdByRole: p.createdByRole,
                                  lastEditedByName: p.lastEditedByName,
                                  lastEditedByRole: p.lastEditedByRole,
                                  lastEditedAt: p.lastEditedAt,
                                  version: p.version,
                                  compact: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                    if (advances.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      const Text(
                        'RECENT ADVANCES ISSUED',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: SksColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final a in advances.take(10))
                        Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            dense: true,
                            title: Text(staffNameMap[a.personId] ?? a.personId),
                            subtitle: Text('${a.advanceDate} • ${a.notes ?? 'Advance'}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StatusBadge(status: a.status),
                                const SizedBox(width: 8),
                                Text(
                                  a.amount.format(),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: [FontFeature.tabularFigures()],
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
      ],
    );
  }
}

class _OwnerDrawingsTab extends StatelessWidget {
  const _OwnerDrawingsTab({
    required this.owners,
    required this.drawings,
    required this.ownerNameMap,
  });

  final List<OwnerPosition> owners;
  final List<OwnerTransactionRecord> drawings;
  final Map<String, String> ownerNameMap;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'OWNER COMPANY BALANCES (ACCOUNT B)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final o in owners)
              SizedBox(
                width: 245,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          o.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'B: ${o.b.format(showPlusSign: true)}',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          'Total Drawings: ${Money(o.totalDrawingsPaisa).format()}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: SksColors.textSecondary,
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
        const Text(
          'DRAWING HISTORY',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (drawings.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No owner drawings recorded yet.'),
            ),
          )
        else
          for (final d in drawings)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${d.txNo} • ${ownerNameMap[d.ownerId] ?? d.ownerId}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          d.amount.format(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusBadge(status: d.status),
                        Text(d.txDate, style: const TextStyle(fontSize: 12)),
                        if (d.notes != null)
                          Text(
                            d.notes!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: SksColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    AttributionChip(
                      createdByName: d.createdByName,
                      createdByRole: d.createdByRole,
                      lastEditedByName: d.lastEditedByName,
                      lastEditedByRole: d.lastEditedByRole,
                      lastEditedAt: d.lastEditedAt,
                      version: d.version,
                      compact: true,
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _KpiBox extends StatelessWidget {
  const _KpiBox(this.label, this.amount, this.color);
  final String label;
  final Money amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 245,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: SksColors.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                amount.format(),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: color,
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
