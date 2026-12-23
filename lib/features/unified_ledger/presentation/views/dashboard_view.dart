import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../../shared/widgets/tactile_3d_card.dart';
import '../../domain/unified_models.dart';
import '../unified_providers.dart';

class DashboardView extends ConsumerStatefulWidget {
  const DashboardView({super.key, required this.onNavigate});

  /// 0=Dashboard, 1=Owner, 2=Manager, 3=Staff, 4=Work's, 5=Bill & Expenses, 6=Monthly Audit
  final ValueChanged<int> onNavigate;

  @override
  ConsumerState<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends ConsumerState<DashboardView> {
  int _analyticsRange = 7; // 7 = 7 Days, 30 = 1 Month, 365 = Yearly (#9)

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    final boxAsync = ref.watch(companyBoxProvider);
    final cashflowAsync = ref.watch(dailyCashflowProvider);
    final yearlyAsync = ref.watch(yearlyCashflowProvider);
    final works =
        ref.watch(worksSummariesProvider).asData?.value ??
            const <WorkLedgerSummary>[];
    final box = boxAsync.asData?.value ?? CompanyBoxDashboard.empty;
    final series = cashflowAsync.asData?.value ?? const <DailyCashflowPoint>[];
    final yearlySeries =
        yearlyAsync.asData?.value ?? const <YearlyCashflowPoint>[];

    final slice = _analyticsRange == 7 && series.length > 7
        ? series.sublist(series.length - 7)
        : series;

    final int periodIncome;
    final int periodExpense;
    if (_analyticsRange == 365) {
      periodIncome = box.income1yPaisa != 0
          ? box.income1yPaisa
          : yearlySeries.fold<int>(0, (s, y) => s + y.incomePaisa);
      periodExpense = box.expense1yPaisa != 0
          ? box.expense1yPaisa
          : yearlySeries.fold<int>(0, (s, y) => s + y.expensePaisa);
    } else if (_analyticsRange == 30) {
      periodIncome = box.income30dPaisa;
      periodExpense = box.expense30dPaisa;
    } else {
      periodIncome = box.income7dPaisa;
      periodExpense = box.expense7dPaisa;
    }
    final periodNet = periodIncome - periodExpense;
    final mergedPositive = box.mergedNetProfitPaisa >= 0;

    final chartBars = _analyticsRange == 365
        ? [
            for (final y in yearlySeries)
              _ChartBarPoint(
                label: y.monthLabel,
                tooltipTitle: y.monthLabel,
                incomePaisa: y.incomePaisa,
                expensePaisa: y.expensePaisa,
              ),
          ]
        : [
            for (final d in slice)
              _ChartBarPoint(
                label: d.dayDate,
                tooltipTitle: d.dayDate,
                incomePaisa: d.incomePaisa,
                expensePaisa: d.expensePaisa,
              ),
          ];

    return RefreshIndicator(
      onRefresh: () async {
        invalidateAllUnifiedProviders(ref.invalidate);
        await ref.read(companyBoxProvider.future);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (boxAsync.isLoading ||
              cashflowAsync.isLoading ||
              (_analyticsRange == 365 && yearlyAsync.isLoading))
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(),
            ),

          // 1. Company Capital Cash Box (#7: removed action buttons inside banner)
          Tactile3dCard(
            backgroundColor: p.heroBg,
            borderColor: p.brass,
            front: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'COMPANY CAPITAL BOX (STOCK CASH)',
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
                  'CLIENT RECEIVABLE DUE',
                  box.clientDueTotal.format(),
                  box.clientDueTotalPaisa > 0 ? p.warning : p.positive,
                  () => widget.onNavigate(4),
                ),
                (
                  'PENDING SALARIES & UNPAID BILLS',
                  box.payableDueTotal.format(),
                  box.totalPayableDuePaisa > 0 ? p.negative : p.positive,
                  () => widget.onNavigate(3),
                ),
                (
                  'COMPANY INVEST & OVERHEAD',
                  box.totalCompanyInvest.format(),
                  p.warning,
                  () => widget.onNavigate(5),
                ),
                (
                  mergedPositive ? 'OVERALL NET PROFIT' : 'OVERALL NET LOSS',
                  box.mergedNetProfit.format(showPlusSign: true),
                  mergedPositive ? p.positive : p.negative,
                  () => widget.onNavigate(6),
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
                          borderRadius:
                              BorderRadius.circular(SksSpacing.radiusMd),
                          onTap: c.$4,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.$1,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: p.textMuted,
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

          // 3. Invest vs Profit Linked Merge Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.merge_type_outlined, color: p.brass, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'INVEST VS PROFIT MERGE',
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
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
                              title: '1. INVEST & COMPANY COSTS',
                              amount: box.totalCompanyInvest,
                              color: p.warning,
                              bg: p.warningBg,
                              subtitle:
                                  'Bills ${Money(box.totalBillsPaisa).format()} • Exp ${Money(box.totalCompanyExpensesPaisa).format()} • Salary ${Money(box.totalStaffPaidPaisa).format()}',
                            ),
                          ),
                          SizedBox(
                            width: colW,
                            child: _MergeBox(
                              title: "2. WORK'S PROFIT LEDGER",
                              amount: box.totalWorkProfit,
                              color: box.totalWorkProfitPaisa >= 0
                                  ? p.positive
                                  : p.negative,
                              bg: box.totalWorkProfitPaisa >= 0
                                  ? p.positiveBg
                                  : p.negativeBg,
                              subtitle:
                                  'Contract ${Money(box.totalWorksContractPaisa).format()} − Work Cost ${Money(box.totalWorkExpensePaisa).format()}',
                            ),
                          ),
                          SizedBox(
                            width: colW,
                            child: _MergeBox(
                              title: mergedPositive
                                  ? '3. MERGED NET PROFIT'
                                  : '3. MERGED NET LOSS',
                              amount: box.mergedNetProfit,
                              showPlusSign: true,
                              color: mergedPositive ? p.positive : p.negative,
                              bg: mergedPositive ? p.positiveBg : p.negativeBg,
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

          // 4. 7-Day, 1-Month & Yearly Income vs Expense Analytics (#9)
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
                            'INCOME & EXPENSE ANALYTICS (${_analyticsRange == 7 ? 'LAST 7 DAYS' : _analyticsRange == 30 ? 'LAST 30 DAYS' : 'YEARLY (12 MONTHS)'})',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            _analyticsRange == 365
                                ? 'Monthly cash inflow vs company expenses & salaries (12 months)'
                                : 'Daily cash inflow vs company expenses & salaries',
                            style: TextStyle(
                              fontSize: 12,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 7, label: Text('7 Days')),
                          ButtonSegment(value: 30, label: Text('1 Month')),
                          ButtonSegment(value: 365, label: Text('Yearly')),
                        ],
                        selected: {_analyticsRange},
                        onSelectionChanged: (s) =>
                            setState(() => _analyticsRange = s.first),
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
                        p.positive,
                      ),
                      _StatPill(
                        'Total Expense',
                        Money(periodExpense).format(),
                        p.negative,
                      ),
                      _StatPill(
                        'Period Net',
                        Money(periodNet).format(showPlusSign: true),
                        periodNet >= 0 ? p.positive : p.negative,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 175,
                    child: chartBars.isEmpty
                        ? const Center(child: Text('No activity data yet.'))
                        : _IncomeExpenseChart(points: chartBars),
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
                        Text(
                          "RECENT WORK'S SNAPSHOT",
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: p.textMuted,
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
                                ? p.positive
                                : p.negative,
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
    final p = SksPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        border: Border.all(color: color.withValues(alpha: 0.4)),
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
            style: TextStyle(fontSize: 11.5, color: p.textSecondary),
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
    final p = SksPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: p.surfaceAlt,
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
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: p.textMuted,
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

class _ChartBarPoint {
  const _ChartBarPoint({
    required this.label,
    required this.tooltipTitle,
    required this.incomePaisa,
    required this.expensePaisa,
  });

  final String label;
  final String tooltipTitle;
  final int incomePaisa;
  final int expensePaisa;
}

class _IncomeExpenseChart extends StatelessWidget {
  const _IncomeExpenseChart({required this.points});
  final List<_ChartBarPoint> points;

  @override
  Widget build(BuildContext context) {
    final p = SksPalette.of(context);
    var maxVal = 100;
    for (final pt in points) {
      maxVal = math.max(maxVal, math.max(pt.incomePaisa, pt.expensePaisa));
    }

    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final pt in points)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Tooltip(
                      message:
                          '${pt.tooltipTitle}\nIncome: ${Money(pt.incomePaisa).format()}\nExpense: ${Money(pt.expensePaisa).format()}',
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: FractionallySizedBox(
                              heightFactor:
                                  (pt.incomePaisa / maxVal).clamp(0.04, 1.0),
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: pt.incomePaisa > 0
                                      ? p.positive
                                      : p.border,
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
                                  (pt.expensePaisa / maxVal).clamp(0.04, 1.0),
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: pt.expensePaisa > 0
                                      ? p.negative
                                      : p.border,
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
              points.first.label,
              style: TextStyle(fontSize: 10.5, color: p.textMuted),
            ),
            Row(
              children: [
                Icon(Icons.square, size: 10, color: p.positive),
                const SizedBox(width: 4),
                const Text('Income', style: TextStyle(fontSize: 11)),
                const SizedBox(width: 12),
                Icon(Icons.square, size: 10, color: p.negative),
                const SizedBox(width: 4),
                const Text('Expense', style: TextStyle(fontSize: 11)),
              ],
            ),
            Text(
              points.last.label,
              style: TextStyle(fontSize: 10.5, color: p.textMuted),
            ),
          ],
        ),
      ],
    );
  }
}
