import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../../shared/widgets/tactile_3d_card.dart';
import '../../domain/unified_models.dart';
import '../unified_providers.dart';
import '../widgets/unified_dialogs.dart';

class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key, required this.onNavigate});

  /// 0=Dashboard, 1=Owner, 2=Manager, 3=Staff, 4=Work's, 5=Bill & Expenses
  final ValueChanged<int> onNavigate;

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  int _analyticsDays = 7; // 7 or 30 days

  @override
  Widget build(BuildContext context) {
    final boxAsync = ref.watch(companyBoxProvider);
    final cashflowAsync = ref.watch(dailyCashflowProvider);
    final owners =
        ref.watch(ownerSummariesProvider).asData?.value ??
            const <OwnerLedgerSummary>[];
    final works =
        ref.watch(worksSummariesProvider).asData?.value ??
            const <WorkLedgerSummary>[];
    final box = boxAsync.asData?.value ?? CompanyBoxDashboard.empty;
    final series = cashflowAsync.asData?.value ?? const <DailyCashflowPoint>[];

    final slice = _analyticsDays == 7 && series.length > 7
        ? series.sublist(series.length - 7)
        : series;

    final periodIncome = _analyticsDays == 7 ? box.income7dPaisa : box.income30dPaisa;
    final periodExpense =
        _analyticsDays == 7 ? box.expense7dPaisa : box.expense30dPaisa;
    final periodDeposit =
        _analyticsDays == 7 ? box.deposit7dPaisa : box.deposit30dPaisa;
    final periodNet = periodIncome - periodExpense;

    final mergedPositive = box.mergedNetProfitPaisa >= 0;

    return RefreshIndicator(
      onRefresh: () async {
        invalidateAllUnifiedProviders(ref.invalidate);
        await ref.read(companyBoxProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (boxAsync.isLoading || cashflowAsync.isLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(),
            ),

          // 1. Company Capital Cash Box (মূলধনের বাক্স)
          Tactile3dCard(
            backgroundColor: SksColors.inkNavy,
            borderColor: SksColors.brass,
            front: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'COMPANY CAPITAL BOX • মূলধনের বাক্স (STOCK CASH)',
                          style: TextStyle(
                            color: SksColors.brassDark,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          box.companyCash.format(),
                          style: TextStyle(
                            color: box.companyCashBalancePaisa < 0
                                ? SksColors.negativeDark
                                : const Color(0xFFFFFFFF),
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Cash In ${box.totalCashIn.format()}  −  Cash Out ${box.totalCashOut.format()}',
                          style: const TextStyle(
                            color: SksColors.textSecondaryDark,
                            fontSize: 12.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: SksColors.brass,
                          ),
                          onPressed: owners.isEmpty
                              ? () => widget.onNavigate(1)
                              : () => showOwnerTxnDialog(
                                    context,
                                    ref,
                                    owner: owners.first,
                                    initialType: 'deposit',
                                  ),
                          icon: const Icon(Icons.add, size: 16),
                          label: Text(
                            owners.isEmpty ? 'Add Owner First' : 'Owner Deposit',
                          ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: SksColors.managerSlate,
                            foregroundColor: const Color(0xFFFFFFFF),
                            side: const BorderSide(color: Color(0x55FFFFFF)),
                          ),
                          onPressed: () => showCreateWorkDialog(
                            context,
                            ref,
                            owners: owners,
                          ),
                          icon: const Icon(Icons.work_outline, size: 16),
                          label: const Text('New Work'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: SksColors.managerSlate,
                            foregroundColor: const Color(0xFFFFFFFF),
                            side: const BorderSide(color: Color(0x55FFFFFF)),
                          ),
                          onPressed: () => showAddBillExpenseDialog(
                            context,
                            ref,
                            initialSector: 'bill',
                            owners: owners,
                          ),
                          icon: const Icon(Icons.receipt_long_outlined, size: 16),
                          label: const Text('Bill / Expense'),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            back: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CASH BOX BREAKDOWN',
                  style: TextStyle(
                    color: SksColors.brassDark,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Total Collected from Works: ${Money(box.totalWorkCollectedPaisa).format()}',
                  style: const TextStyle(color: Color(0xFFFFFFFF)),
                ),
                Text(
                  'Staff & Manager Salaries Paid: ${Money(box.totalStaffPaidPaisa).format()}',
                  style: const TextStyle(color: SksColors.textSecondaryDark),
                ),
                Text(
                  'Bills (${Money(box.totalBillsPaisa).format()}) + Expenses (${Money(box.totalCompanyExpensesPaisa).format()})',
                  style: const TextStyle(color: SksColors.textSecondaryDark),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 2. Due & Loss Snapshot Row
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 900
                  ? 4
                  : constraints.maxWidth >= 560
                      ? 2
                      : 1;
              final w = (constraints.maxWidth - (cols - 1) * 12) / cols;
              final cards = [
                (
                  'CLIENT RECEIVABLE DUE (বাকি পাওনা)',
                  box.clientDueTotal.format(),
                  box.clientDueTotalPaisa > 0
                      ? SksColors.warning
                      : SksColors.positive,
                  () => widget.onNavigate(4),
                ),
                (
                  'PENDING SALARIES & UNPAID BILLS (দেনা)',
                  box.payableDueTotal.format(),
                  box.totalPayableDuePaisa > 0
                      ? SksColors.negative
                      : SksColors.positive,
                  () => widget.onNavigate(3),
                ),
                (
                  'COMPANY INVEST & OVERHEAD',
                  box.totalCompanyInvest.format(),
                  SksColors.warning,
                  () => widget.onNavigate(5),
                ),
                (
                  mergedPositive
                      ? 'OVERALL NET PROFIT (+লাভ)'
                      : 'OVERALL NET LOSS (−লস)',
                  box.mergedNetProfit.format(showPlusSign: true),
                  mergedPositive ? SksColors.positive : SksColors.negative,
                  () => widget.onNavigate(4),
                ),
              ];
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final c in cards)
                    SizedBox(
                      width: w,
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
                          onTap: c.$4,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.$1,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: SksColors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  c.$2,
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: c.$3,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),

          const SizedBox(height: 16),

          // 3. Invest vs Profit Linked Merge Card (ইনভেস্ট + প্রফিট মার্জ)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.merge_type_outlined,
                          color: SksColors.brass, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'INVEST VS PROFIT MERGE • খরচ ও প্রফিট লিংকড হিসাব',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, c) {
                      final wide = c.maxWidth >= 700;
                      final colW = wide ? (c.maxWidth - 24) / 3 : c.maxWidth;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          SizedBox(
                            width: colW,
                            child: _MergeBox(
                              title: '1. INVEST & COMPANY COSTS (খরচ খাতা)',
                              amount: box.totalCompanyInvest,
                              color: SksColors.warning,
                              bg: SksColors.warningBg,
                              subtitle:
                                  'Bills ${Money(box.totalBillsPaisa).format()} • Exp ${Money(box.totalCompanyExpensesPaisa).format()} • Salary ${Money(box.totalStaffPaidPaisa).format()}',
                            ),
                          ),
                          SizedBox(
                            width: colW,
                            child: _MergeBox(
                              title: "2. WORK'S PROFIT LEDGER (কাজের প্রফিট)",
                              amount: box.totalWorkProfit,
                              color: box.totalWorkProfitPaisa >= 0
                                  ? SksColors.positive
                                  : SksColors.negative,
                              bg: box.totalWorkProfitPaisa >= 0
                                  ? SksColors.positiveBg
                                  : SksColors.negativeBg,
                              subtitle:
                                  'Contract ${Money(box.totalWorksContractPaisa).format()} − Work Cost ${Money(box.totalWorkExpensePaisa).format()}',
                            ),
                          ),
                          SizedBox(
                            width: colW,
                            child: _MergeBox(
                              title: mergedPositive
                                  ? '3. MERGED NET PROFIT (প্রফিট − খরচ)'
                                  : '3. MERGED NET LOSS (ঘাটতি / লস)',
                              amount: box.mergedNetProfit,
                              showPlusSign: true,
                              color: mergedPositive
                                  ? SksColors.positive
                                  : SksColors.negative,
                              bg: mergedPositive
                                  ? SksColors.positiveBg
                                  : SksColors.negativeBg,
                              subtitle:
                                  'All-In Spend (Work+Bills+Salary): ${Money(box.totalAllInvestPaisa).format()}',
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // 4. 7-Day & 30-Day Income vs Expense Analytics Chart
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'INCOME & EXPENSE ANALYTICS (${_analyticsDays == 7 ? 'LAST 7 DAYS' : 'LAST 30 DAYS'})',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const Text(
                            '৭ দিন এবং ১ মাসের আয় ও ব্যয়ের তুলনামূলক চার্ট',
                            style: TextStyle(
                              fontSize: 12,
                              color: SksColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 7, label: Text('7 Days (৭ দিন)')),
                          ButtonSegment(value: 30, label: Text('1 Month (১ মাস)')),
                        ],
                        selected: {_analyticsDays},
                        onSelectionChanged: (s) =>
                            setState(() => _analyticsDays = s.first),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _StatPill(
                        'Work Income',
                        Money(periodIncome).format(),
                        SksColors.positive,
                      ),
                      _StatPill(
                        'Total Expense',
                        Money(periodExpense).format(),
                        SksColors.negative,
                      ),
                      _StatPill(
                        'Owner Deposits',
                        Money(periodDeposit).format(),
                        SksColors.inkNavy,
                      ),
                      _StatPill(
                        'Period Net',
                        Money(periodNet).format(showPlusSign: true),
                        periodNet >= 0 ? SksColors.positive : SksColors.negative,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 170,
                    child: slice.isEmpty
                        ? const Center(child: Text('No activity data yet.'))
                        : _IncomeExpenseChart(points: slice),
                  ),
                ],
              ),
            ),
          ),

          if (works.isNotEmpty) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "RECENT WORK'S SNAPSHOT",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: SksColors.textMuted,
                          ),
                        ),
                        TextButton(
                          onPressed: () => widget.onNavigate(4),
                          child: const Text("Open Work's"),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final w in works.take(4))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${w.workCode} • ${w.title}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Contract ${w.contractAmount.format()} − Cost ${w.totalExpense.format()} • Due ${w.clientDue.format()}',
                        ),
                        trailing: Text(
                          w.netProfit.format(showPlusSign: true),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: w.netProfitPaisa >= 0
                                ? SksColors.positive
                                : SksColors.negative,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        onTap: () => widget.onNavigate(4),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MergeBox extends StatelessWidget {
  const _MergeBox({
    required this.title,
    required this.amount,
    required this.color,
    required this.bg,
    required this.subtitle,
    this.showPlusSign = false,
  });

  final String title;
  final Money amount;
  final Color color;
  final Color bg;
  final String subtitle;
  final bool showPlusSign;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            amount.format(showPlusSign: showPlusSign),
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 11.5, color: SksColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: SksColors.surfaceAlt,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: SksColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: SksColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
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

class _IncomeExpenseChart extends StatelessWidget {
  const _IncomeExpenseChart({required this.points});
  final List<DailyCashflowPoint> points;

  @override
  Widget build(BuildContext context) {
    var maxVal = 100; // avoid divide-by-zero
    for (final p in points) {
      maxVal = math.max(maxVal, math.max(p.incomePaisa, p.expensePaisa));
    }

    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final p in points)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Tooltip(
                      message:
                          '${p.dayDate}\nIncome: ${Money(p.incomePaisa).format()}\nExpense: ${Money(p.expensePaisa).format()}',
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: FractionallySizedBox(
                              heightFactor: (p.incomePaisa / maxVal).clamp(0.04, 1.0),
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.incomePaisa > 0
                                      ? SksColors.positive
                                      : SksColors.border,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 1.5),
                          Expanded(
                            child: FractionallySizedBox(
                              heightFactor:
                                  (p.expensePaisa / maxVal).clamp(0.04, 1.0),
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: p.expensePaisa > 0
                                      ? SksColors.negative
                                      : SksColors.border,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              points.first.dayDate,
              style: const TextStyle(fontSize: 10.5, color: SksColors.textMuted),
            ),
            const Row(
              children: [
                Icon(Icons.square, size: 10, color: SksColors.positive),
                SizedBox(width: 4),
                Text('Income', style: TextStyle(fontSize: 11)),
                SizedBox(width: 12),
                Icon(Icons.square, size: 10, color: SksColors.negative),
                SizedBox(width: 4),
                Text('Expense', style: TextStyle(fontSize: 11)),
              ],
            ),
            Text(
              points.last.dayDate,
              style: const TextStyle(fontSize: 10.5, color: SksColors.textMuted),
            ),
          ],
        ),
      ],
    );
  }
}
