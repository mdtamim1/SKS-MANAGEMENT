import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
        Padding(
          padding: const EdgeInsets.all(14),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'all', label: Text('All (সব)')),
                  ButtonSegment(
                      value: 'bill', label: Text('Bills (ভাড়া/কারেন্ট/নেট)')),
                  ButtonSegment(
                      value: 'expense',
                      label: Text('Expenses (টেবিল/মনিটর/ক্রয়)')),
                ],
                selected: {_sectorFilter},
                onSelectionChanged: (s) =>
                    setState(() => _sectorFilter = s.first),
              ),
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
                    label: const Text('+ Add Bill'),
                  ),
                  FilledButton.icon(
                    onPressed: () => showAddBillExpenseDialog(
                      context,
                      ref,
                      initialSector: 'expense',
                      owners: owners,
                    ),
                    icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                    label: const Text('+ Add Expense'),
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
          color: SksColors.surfaceAlt,
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _SectorStat('SECTOR A: MONTHLY BILLS (বিদ্যুৎ/ভাড়া/নেট)',
                  Money(billsTotal), SksColors.warning),
              _SectorStat('SECTOR B: COMPANY EXPENSES (ক্রয়/সরঞ্জাম)',
                  Money(expensesTotal), SksColors.inkNavy),
              _SectorStat(
                'UNPAID / PREVIOUS DUE',
                Money(unpaidTotal),
                unpaidTotal > 0 ? SksColors.negative : SksColors.positive,
              ),
              _SectorStat(
                'LINKED DASHBOARD MERGE (PROFIT − INVEST)',
                box.mergedNetProfit,
                box.mergedNetProfitPaisa >= 0
                    ? SksColors.positive
                    : SksColors.negative,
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
                          const Icon(Icons.receipt_long_outlined,
                              size: 40, color: SksColors.brass),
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
                            'মাসিক বিল (কারেন্ট/ভাড়া/নেট) অথবা কোম্পানির কেনাকাটা (টেবিল/মনিটর) যোগ করুন — ড্যাশবোর্ডে সরাসরি লিংক হবে।',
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
                          backgroundColor: isBill
                              ? SksColors.warningBg
                              : SksColors.surfaceAlt,
                          foregroundColor:
                              isBill ? SksColors.warning : SksColors.inkNavy,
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
                                color: item.isPaid
                                    ? SksColors.positiveBg
                                    : SksColors.negativeBg,
                                borderRadius:
                                    BorderRadius.circular(SksSpacing.radiusSm),
                              ),
                              child: Text(
                                item.isPaid ? 'PAID' : 'UNPAID DUE',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: item.isPaid
                                      ? SksColors.positive
                                      : SksColors.negative,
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
                            if (!item.isPaid) ...[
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
                            IconButton(
                              tooltip: 'Delete entry',
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () async {
                                await ref
                                    .read(unifiedRepositoryProvider)
                                    .deleteBillExpense(item.id);
                                invalidateAllUnifiedProviders(ref.invalidate);
                              },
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: SksColors.textMuted,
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
