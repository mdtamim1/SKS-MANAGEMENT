import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../workforce/domain/workforce_models.dart';
import '../../domain/ledger_models.dart';
import 'attribution_chip.dart';

/// Top TallyKhata summary ribbon tying Our Works (Budget/Invest/Collected/Due/Profit)
/// directly to Company Free Cash and Staff & Manager Pending Salaries.
class TallyKhataWorkConnectionBar extends StatelessWidget {
  const TallyKhataWorkConnectionBar({
    super.key,
    required this.jobs,
    required this.pnl,
    required this.staff,
  });

  final List<JobProfitSummary> jobs;
  final CompanyPnlSummary pnl;
  final List<StaffFinancialSummary> staff;

  @override
  Widget build(BuildContext context) {
    final totalBudgetPaisa = jobs.fold<int>(0, (s, j) => s + j.agreedRevenuePaisa);
    final totalInvestPaisa = jobs.fold<int>(0, (s, j) => s + j.totalCostEPaisa);
    final totalCollectedPaisa = jobs.fold<int>(0, (s, j) => s + j.collectedPaisa);
    final totalDuePaisa = jobs.fold<int>(0, (s, j) => s + j.duePaisa);
    final totalProfitPaisa = jobs.fold<int>(0, (s, j) => s + j.netProfitPPaisa);
    final pendingSalariesPaisa =
        staff.fold<int>(0, (s, e) => s + (e.payablePaisa > 0 ? e.payablePaisa : 0));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: SksColors.surfaceAlt,
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _MiniMetricTile(
                label: 'WORKS',
                valueText: '${jobs.length}',
                color: SksColors.inkNavy,
              ),
              _MiniMetricTile(
                label: 'BUDGET (R)',
                valueText: Money(totalBudgetPaisa).format(),
                color: SksColors.inkNavy,
              ),
              _MiniMetricTile(
                label: 'WORK INVEST (E)',
                valueText: Money(totalInvestPaisa).format(),
                color: SksColors.warning,
              ),
              _MiniMetricTile(
                label: 'COLLECTED (C)',
                valueText: Money(totalCollectedPaisa).format(),
                color: SksColors.positive,
              ),
              _MiniMetricTile(
                label: 'CLIENT DUE (বাকি)',
                valueText: Money(totalDuePaisa).format(),
                color: totalDuePaisa > 0 ? SksColors.warning : SksColors.positive,
              ),
              _MiniMetricTile(
                label: 'AUTO PROFIT (P)',
                valueText: Money(totalProfitPaisa).format(showPlusSign: true),
                color: totalProfitPaisa >= 0 ? SksColors.positive : SksColors.negative,
              ),
              _MiniMetricTile(
                label: 'COMPANY CASH',
                valueText: Money(pnl.companyFreeCashPaisa).format(),
                color: pnl.companyFreeCashPaisa >= 0
                    ? SksColors.inkNavy
                    : SksColors.negative,
              ),
              _MiniMetricTile(
                label: 'PENDING SALARIES',
                valueText: Money(pendingSalariesPaisa).format(),
                color: pendingSalariesPaisa > 0
                    ? SksColors.warning
                    : SksColors.positive,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniMetricTile extends StatelessWidget {
  const _MiniMetricTile({
    required this.label,
    required this.valueText,
    required this.color,
  });

  final String label;
  final String valueText;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            valueText,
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

/// Responsive TallyKhata Work Bites Card Grid with quick +Invest, +Collect, +Bill, View Khata.
class WorkBiteGrid extends StatelessWidget {
  const WorkBiteGrid({
    super.key,
    required this.jobs,
    required this.agingByJob,
    required this.selectedJobId,
    required this.onSelect,
    required this.onAddInvest,
    required this.onCollect,
    required this.onAddBill,
  });

  final List<JobProfitSummary> jobs;
  final Map<String, ReceivableAgingItem> agingByJob;
  final String? selectedJobId;
  final ValueChanged<JobProfitSummary> onSelect;
  final ValueChanged<JobProfitSummary> onAddInvest;
  final ValueChanged<JobProfitSummary> onCollect;
  final ValueChanged<JobProfitSummary> onAddBill;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCols = constraints.maxWidth >= 680;
        final cardWidth =
            twoCols ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final job in jobs)
              SizedBox(
                width: cardWidth,
                child: _WorkBiteCard(
                  job: job,
                  aging: agingByJob[job.jobId],
                  selected: job.jobId == selectedJobId,
                  onTap: () => onSelect(job),
                  onAddInvest: () => onAddInvest(job),
                  onCollect: () => onCollect(job),
                  onAddBill: () => onAddBill(job),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WorkBiteCard extends StatelessWidget {
  const _WorkBiteCard({
    required this.job,
    required this.aging,
    required this.selected,
    required this.onTap,
    required this.onAddInvest,
    required this.onCollect,
    required this.onAddBill,
  });

  final JobProfitSummary job;
  final ReceivableAgingItem? aging;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onAddInvest;
  final VoidCallback onCollect;
  final VoidCallback onAddBill;

  @override
  Widget build(BuildContext context) {
    final profitPos = job.netProfitPPaisa >= 0;
    final marginPct = job.agreedRevenuePaisa > 0
        ? (job.netProfitPPaisa * 100 / job.agreedRevenuePaisa).toStringAsFixed(1)
        : '0.0';

    return Card(
      elevation: selected ? 3 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        side: BorderSide(
          color: selected ? SksColors.brass : Theme.of(context).dividerColor,
          width: selected ? 1.8 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          job.jobCode,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: SksColors.brass,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          job.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      StatusBadge(status: job.status),
                      if (aging != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          aging!.displayLabel,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: SksColors.negative,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: SksColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(color: SksColors.border),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _BiteAmount(
                            label: 'Budget (R)',
                            money: job.revenue,
                            color: SksColors.inkNavy,
                          ),
                        ),
                        Expanded(
                          child: _BiteAmount(
                            label: 'Invest (E)',
                            money: job.totalCost,
                            color: SksColors.warning,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _BiteAmount(
                            label: 'Collected (C)',
                            money: job.collected,
                            color: SksColors.positive,
                          ),
                        ),
                        Expanded(
                          child: _BiteAmount(
                            label: 'Due (বাকি)',
                            money: job.due,
                            color: job.duePaisa > 0
                                ? SksColors.warning
                                : SksColors.positive,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: profitPos ? SksColors.positiveBg : SksColors.negativeBg,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Auto Profit (P = R − E) • $marginPct%',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: profitPos ? SksColors.positive : SksColors.negative,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      job.netProfit.format(showPlusSign: true),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: profitPos ? SksColors.positive : SksColors.negative,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${job.workDate} • Hishab: ${job.createdByName}',
                style: const TextStyle(fontSize: 11, color: SksColors.textMuted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onAddInvest,
                    icon: const Icon(Icons.add_card_outlined, size: 14),
                    label: const Text('+ Invest'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onCollect,
                    icon: const Icon(Icons.payments_outlined, size: 14),
                    label: const Text('+ Collect'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onAddBill,
                    icon: const Icon(Icons.assignment_ind_outlined, size: 14),
                    label: const Text('+ Bill'),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onTap,
                    icon: const Icon(Icons.menu_book_outlined, size: 14),
                    label: const Text('View Khata'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BiteAmount extends StatelessWidget {
  const _BiteAmount({
    required this.label,
    required this.money,
    required this.color,
  });

  final String label;
  final Money money;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: SksColors.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(
          money.format(),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
