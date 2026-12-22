import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../data/csv_export_stub.dart'
    if (dart.library.js_interop) '../../data/csv_export_web.dart';
import '../../domain/ledger_models.dart';
import '../../../workforce/presentation/widgets/password_edit_dialog.dart';
import '../ledger_providers.dart';
import '../widgets/attribution_chip.dart';
import '../widgets/expense_dialogs.dart';
import '../widgets/wallet_and_settlement_dialogs.dart';

class ExpensesInvestmentsView extends ConsumerStatefulWidget {
  const ExpensesInvestmentsView({super.key, required this.isManager});
  final bool isManager;

  @override
  ConsumerState<ExpensesInvestmentsView> createState() =>
      _ExpensesInvestmentsViewState();
}

class _ExpensesInvestmentsViewState
    extends ConsumerState<ExpensesInvestmentsView> {
  String _treatmentFilter = 'all';
  String _statusFilter = 'all';
  String? _sectorFilter;
  int _tabIdx = 0; // 0 = Vouchers, 1 = Partner Split Matrix

  Future<void> _exportCsv(
    List<ExpenseRecord> expenses,
    Map<String, String> sectorNames,
  ) async {
    final csv = buildExpensesCsv(expenses, sectorNames);
    final downloaded = await downloadCsvFile(
      'sks_vouchers_${DateTime.now().millisecondsSinceEpoch}.csv',
      csv,
    );
    if (!mounted) return;
    if (downloaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Expense vouchers CSV exported.')),
      );
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Expense Vouchers CSV'),
        content: SizedBox(
          width: 480,
          height: 260,
          child: SingleChildScrollView(
            child: SelectableText(
              csv,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expensesAsync = ref.watch(expensesProvider);
    final sectors =
        ref.watch(expenseSectorsProvider).asData?.value ?? const <ExpenseSector>[];
    final owners =
        ref.watch(ownerPositionsProvider).asData?.value ?? const <OwnerPosition>[];
    final wallets =
        ref.watch(walletsProvider).asData?.value ?? const <WalletBalance>[];

    final sectorMap = <String, String>{
      for (final s in sectors) s.id: s.nameEn,
    };

    final allExpenses = expensesAsync.asData?.value ?? const <ExpenseRecord>[];
    final filtered = allExpenses.where((e) {
      if (_treatmentFilter != 'all' && e.treatment != _treatmentFilter) {
        return false;
      }
      if (_statusFilter != 'all' && e.status != _statusFilter) return false;
      if (_sectorFilter != null && e.sectorId != _sectorFilter) return false;
      return true;
    }).toList();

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
                    ButtonSegment(value: 0, label: Text('Vouchers & Expenses')),
                    ButtonSegment(
                      value: 1,
                      label: Text('Partner Investment Split & Settlement'),
                    ),
                  ],
                  selected: {_tabIdx},
                  onSelectionChanged: (s) => setState(() => _tabIdx = s.first),
                ),
              FilledButton.icon(
                onPressed: () => showCreateExpenseDialog(
                  context,
                  ref,
                  isManager: widget.isManager,
                ),
                icon: const Icon(Icons.add, size: 16),
                label: Text(
                  widget.isManager
                      ? 'New Operating Expense'
                      : 'New Expense / Shared Invest',
                ),
              ),
              if (_tabIdx == 0)
                OutlinedButton.icon(
                  onPressed: () => _exportCsv(filtered, sectorMap),
                  icon: const Icon(Icons.download_outlined, size: 16),
                  label: const Text('CSV'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (expensesAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: _tabIdx == 1 && !widget.isManager
              ? _PartnerMatrixTab(owners: owners, wallets: wallets)
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          if (!widget.isManager)
                            DropdownButton<String>(
                              value: _treatmentFilter,
                              items: const [
                                DropdownMenuItem(
                                  value: 'all',
                                  child: Text('All Treatments'),
                                ),
                                DropdownMenuItem(
                                  value: 'operating',
                                  child: Text('Operating Expense'),
                                ),
                                DropdownMenuItem(
                                  value: 'shared_investment',
                                  child: Text('Shared Investment'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  setState(() => _treatmentFilter = v);
                                }
                              },
                            ),
                          DropdownButton<String?>(
                            value: _sectorFilter,
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('All Sectors'),
                              ),
                              for (final s in sectors)
                                DropdownMenuItem<String?>(
                                  value: s.id,
                                  child: Text(s.nameEn),
                                ),
                            ],
                            onChanged: (v) => setState(() => _sectorFilter = v),
                          ),
                          DropdownButton<String>(
                            value: _statusFilter,
                            items: const [
                              DropdownMenuItem(value: 'all', child: Text('All Status')),
                              DropdownMenuItem(value: 'posted', child: Text('Posted')),
                              DropdownMenuItem(
                                value: 'pending_approval',
                                child: Text('Pending Approval'),
                              ),
                              DropdownMenuItem(value: 'rejected', child: Text('Rejected')),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _statusFilter = v);
                            },
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text('No expense vouchers match this filter.'),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(14),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, idx) {
                                final e = filtered[idx];
                                return Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                '${e.voucherNo} • ${e.title}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              e.amount.format(),
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            StatusBadge(status: e.status),
                                            _TreatmentPill(e.treatment),
                                            Text(
                                              '${sectorMap[e.sectorId] ?? 'Sector'} • ${e.expenseDate}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: SksColors.textSecondary,
                                              ),
                                            ),
                                            if (e.vendorName != null)
                                              Text(
                                                'Vendor: ${e.vendorName}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: SksColors.textMuted,
                                                ),
                                              ),
                                            if (e.voucherPhotoPath != null)
                                              OutlinedButton.icon(
                                                onPressed: () =>
                                                    showVoucherPhotoDialog(
                                                  context,
                                                  ref,
                                                  voucherNo: e.voucherNo,
                                                  storagePath: e.voucherPhotoPath!,
                                                ),
                                                icon: const Icon(
                                                  Icons.image_outlined,
                                                  size: 14,
                                                ),
                                                label: const Text('Receipt'),
                                              ),
                                            if (!e.isLocked && e.status != 'voided')
                                              OutlinedButton.icon(
                                                onPressed: () =>
                                                    showPasswordEditExpenseDialog(
                                                  context,
                                                  ref,
                                                  expense: e,
                                                ),
                                                icon: const Icon(
                                                  Icons.lock_open_outlined,
                                                  size: 14,
                                                ),
                                                label: const Text('Edit / Void'),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        AttributionChip(
                                          createdByName: e.createdByName,
                                          createdByRole: e.createdByRole,
                                          lastEditedByName: e.lastEditedByName,
                                          lastEditedByRole: e.lastEditedByRole,
                                          lastEditedAt: e.lastEditedAt,
                                          version: e.version,
                                          compact: true,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _TreatmentPill extends StatelessWidget {
  const _TreatmentPill(this.treatment);
  final String treatment;

  @override
  Widget build(BuildContext context) {
    final isShared = treatment == 'shared_investment';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isShared ? SksColors.inkNavy : SksColors.surfaceAlt,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(
          color: isShared ? SksColors.brass : SksColors.border,
        ),
      ),
      child: Text(
        isShared ? 'SHARED INVESTMENT' : 'OPERATING',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: isShared ? SksColors.brassDark : SksColors.textSecondary,
        ),
      ),
    );
  }
}

class _PartnerMatrixTab extends ConsumerWidget {
  const _PartnerMatrixTab({
    required this.owners,
    required this.wallets,
  });

  final List<OwnerPosition> owners;
  final List<WalletBalance> wallets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = suggestMinimumSettlements(owners);
    final totalQ = owners.fold<int>(0, (s, o) => s + o.partnerPositionQPaisa);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: () => showRecordSettlementDialog(
                context,
                ref,
                owners: owners,
                wallets: wallets,
              ),
              icon: const Icon(Icons.handshake_outlined, size: 16),
              label: const Text('Record Settlement / Capital Deposit'),
            ),
            OutlinedButton.icon(
              onPressed: owners.isEmpty
                  ? null
                  : () => showEditEquitySharesDialog(
                        context,
                        ref,
                        owners: owners,
                      ),
              icon: const Icon(Icons.percent, size: 16),
              label: const Text('Edit Equity % Split'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: SksColors.surfaceAlt,
            borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
            border: Border.all(color: SksColors.border),
          ),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Conservation Invariant (Σ Q_i = 0): + পাওনা means Partner paid more than their equity share and is owed reimbursement; − দেনা means Partner owes their co-partners.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'ΣQ = ${Money(totalQ).format(showPlusSign: true)}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: totalQ == 0 ? SksColors.positive : SksColors.negative,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Owner')),
                DataColumn(label: Text('Equity %'), numeric: true),
                DataColumn(label: Text('Investment Split Q_i'), numeric: true),
                DataColumn(label: Text('Status Label')),
                DataColumn(label: Text('Account B (Profit − Draw)'), numeric: true),
                DataColumn(label: Text('Net Position (Q+B)'), numeric: true),
              ],
              rows: [
                for (final o in owners)
                  DataRow(
                    cells: [
                      DataCell(Text('${o.fullName} (${o.staffCode})')),
                      DataCell(
                        Text(
                          '${o.equityPercent.toStringAsFixed(2)}%',
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          o.q.format(showPlusSign: true),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: o.partnerPositionQPaisa > 0
                                ? SksColors.positive
                                : o.partnerPositionQPaisa < 0
                                    ? SksColors.negative
                                    : SksColors.textSecondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          o.partnerPositionQPaisa > 0
                              ? '+ পাওনা (Owed)'
                              : o.partnerPositionQPaisa < 0
                                  ? '− দেনা (Owes)'
                                  : 'Settled',
                        ),
                      ),
                      DataCell(
                        Text(
                          o.b.format(showPlusSign: true),
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          o.net.format(showPlusSign: true),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'SUGGESTED MINIMUM PARTNER-TO-PARTNER TRANSFERS (ZEROES ALL Q_i)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: SksColors.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        if (suggestions.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('All partners are balanced (Q_i = ৳0.00).'),
            ),
          )
        else
          for (final s in suggestions)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.arrow_forward, color: SksColors.brass),
                title: Text('${s.fromOwnerName}  ->  ${s.toOwnerName}'),
                subtitle: const Text('Direct partner-to-partner transfer'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      Money(s.amountPaisa).format(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: () => showRecordSettlementDialog(
                        context,
                        ref,
                        owners: owners,
                        wallets: wallets,
                        initialTxType: 'partner_settlement',
                        initialOwnerId: s.fromOwnerId,
                        initialCounterpartyId: s.toOwnerId,
                        initialAmountPaisa: s.amountPaisa,
                      ),
                      child: const Text('Settle'),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
