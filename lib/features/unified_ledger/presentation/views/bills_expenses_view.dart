import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/auth/auth_controller.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../domain/unified_models.dart';
import '../unified_providers.dart';
import '../widgets/unified_dialogs.dart';

class BillsExpensesView extends ConsumerStatefulWidget {
  const BillsExpensesView({super.key});

  @override
  ConsumerState<BillsExpensesView> createState() => _BillsExpensesViewState();
}

class _BillsExpensesViewState extends ConsumerState<BillsExpensesView> {
  String _sectorFilter = 'all'; // 'all' | 'bill' | 'expense'

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final isGuest = ref.watch(isReadOnlyGuestProvider);
    final itemsAsync = ref.watch(billsExpensesProvider);
    final items = itemsAsync.asData?.value ?? const <BillExpenseRecord>[];
    final owners =
        ref.watch(ownerSummariesProvider).asData?.value ??
            const <OwnerLedgerSummary>[];
    final box =
        ref.watch(companyBoxProvider).asData?.value ?? CompanyBoxDashboard.empty;

    final filtered = items.where((i) {
      if (_sectorFilter != 'all' && i.sector != _sectorFilter) return false;
      return true;
    }).toList();

    final billsTotal = items
        .where((i) => i.sector == 'bill')
        .fold<int>(0, (s, i) => s + i.amountPaisa);
    final expensesTotal = items
        .where((i) => i.sector == 'expense')
        .fold<int>(0, (s, i) => s + i.amountPaisa);
    final unpaidTotal = items
        .where((i) => !i.isPaid)
        .fold<int>(0, (s, i) => s + i.amountPaisa);

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'all', label: Text('All')),
                  ButtonSegment(value: 'bill', label: Text('Monthly Bills')),
                  ButtonSegment(
                      value: 'expense', label: Text('Company Expenses')),
                ],
                selected: {_sectorFilter},
                onSelectionChanged: (s) =>
                    setState(() => _sectorFilter = s.first),
              ),
              if (!isGuest)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => showAddBillExpenseDialog(
                        context,
                        ref,
                        initialSector: 'bill',
                        owners: owners,
                      ),
                      icon: const Icon(Icons.bolt_outlined, size: 16),
                      label: const Text('Add Bill'),
                    ),
                    FilledButton.icon(
                      onPressed: () => showAddBillExpenseDialog(
                        context,
                        ref,
                        initialSector: 'expense',
                        owners: owners,
                      ),
                      icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                      label: const Text('Add Expense'),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          color: p.surfaceAlt,
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _SectorStat('SECTOR A: MONTHLY BILLS', Money(billsTotal), p.warning),
              _SectorStat(
                  'SECTOR B: COMPANY EXPENSES', Money(expensesTotal), p.accentInk),
              _SectorStat(
                'UNPAID / PREVIOUS DUE',
                Money(unpaidTotal),
                unpaidTotal > 0 ? p.negative : p.positive,
              ),
              _SectorStat(
                'LINKED DASHBOARD MERGE (PROFIT − INVEST)',
                box.mergedNetProfit,
                box.mergedNetProfitPaisa >= 0 ? p.positive : p.negative,
                showPlus: true,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (itemsAsync.isLoading) const LinearProgressIndicator(),
        Expanded(
          child: filtered.isEmpty && !itemsAsync.isLoading
              ? Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.receipt_long_outlined,
                              size: 40, color: p.brass),
                          const SizedBox(height: 10),
                          const Text(
                            'No Bills or Expenses Yet',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Track recurring non-refundable monthly bills or company purchases and link directly to Dashboard.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final item = filtered[idx];
                    final isBill = item.sector == 'bill';
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isBill ? p.warningBg : p.surfaceAlt,
                          foregroundColor: isBill ? p.warning : p.accentInk,
                          child: Icon(
                            isBill
                                ? Icons.electric_bolt_outlined
                                : Icons.inventory_2_outlined,
                            size: 18,
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color:
                                    item.isPaid ? p.positiveBg : p.negativeBg,
                                borderRadius:
                                    BorderRadius.circular(SksSpacing.radiusSm),
                              ),
                              child: Text(
                                item.isPaid ? 'PAID' : 'UNPAID DUE',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: item.isPaid ? p.positive : p.negative,
                                ),
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          '${isBill ? 'Bill' : 'Expense'} • ${item.category} • ${item.txDate} • ${item.paymentSource.replaceAll('_', ' ')}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!item.isPaid && !isGuest) ...[
                              TextButton(
                                onPressed: () => showMarkBillPaidDialog(
                                  context,
                                  ref,
                                  bill: item,
                                  owners: owners,
                                ),
                                child: const Text('Mark Paid'),
                              ),
                            ],
                            Text(
                              item.amount.format(),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (!isGuest)
                              IconButton(
                                tooltip: 'Delete entry (Google Authenticator)',
                                icon:
                                    const Icon(Icons.delete_outline, size: 18),
                                onPressed: () => showVerifyTotpDeleteDialog(
                                  context,
                                  ref,
                                  entityType: 'bill_expense',
                                  entryId: item.id,
                                  entryTitle: item.title,
                                  amountText: item.amount.format(),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SectorStat extends StatelessWidget {
  const _SectorStat(this.label, this.money, this.color,
      {this.showPlus = false});

  final String label;
  final Money money;
  final Color color;
  final bool showPlus;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: p.textMuted,
            ),
          ),
          Text(
            money.format(showPlusSign: showPlus),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
