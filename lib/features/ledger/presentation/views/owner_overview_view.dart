import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../../shared/widgets/tactile_3d_card.dart';
import '../../domain/ledger_models.dart';
import '../ledger_providers.dart';
import '../widgets/tallykhata_summary_banners.dart';
import '../widgets/attribution_chip.dart';
import '../widgets/expense_dialogs.dart';
import '../widgets/job_dialogs.dart';
import '../widgets/wallet_and_settlement_dialogs.dart';

class OwnerOverviewView extends ConsumerWidget {
  const OwnerOverviewView({
    super.key,
    required this.onNavigate,
  });

  final void Function(int navIdx, {String? jobId}) onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletsAsync = ref.watch(walletsProvider);
    final pnlAsync = ref.watch(companyPnlProvider);
    final ownersAsync = ref.watch(ownerPositionsProvider);
    final agingAsync = ref.watch(receivableAgingProvider);
    final expensesAsync = ref.watch(expensesProvider);

    final wallets = walletsAsync.asData?.value ?? const <WalletBalance>[];
    final pnl = pnlAsync.asData?.value ?? CompanyPnlSummary.empty;
    final owners = ownersAsync.asData?.value ?? const <OwnerPosition>[];
    final aging = agingAsync.asData?.value ?? const <ReceivableAgingItem>[];
    final expenses = expensesAsync.asData?.value ?? const <ExpenseRecord>[];

    final isLoading = walletsAsync.isLoading ||
        pnlAsync.isLoading ||
        ownersAsync.isLoading;

    return RefreshIndicator(
      onRefresh: () async => invalidateAllLedgerProviders(ref.invalidate),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _HeaderBar(
            onNewJob: () => showCreateJobDialog(context, ref),
            onNewExpense: () => showCreateExpenseDialog(
              context,
              ref,
              isManager: false,
            ),
            onTransfer: () => showWalletTransferDialog(
              context,
              ref,
              wallets: wallets,
            ),
            onSettlement: () => showRecordSettlementDialog(
              context,
              ref,
              owners: owners,
              wallets: wallets,
            ),
          ),
          if (isLoading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 16),
          const PendingSalaryOverviewBanner(),
          const SizedBox(height: 12),
          const TallyKhataOverviewWorksBanner(),
          const SizedBox(height: 16),
          _KpiStrip(pnl: pnl),
          const SizedBox(height: 20),
          _SectionTitle(
            title: 'COMPANY WALLETS (3D TAP TO FLIP)',
            actionLabel: 'Transfer Cash',
            onAction: () => showWalletTransferDialog(
              context,
              ref,
              wallets: wallets,
            ),
          ),
          const SizedBox(height: 10),
          if (walletsAsync.hasError)
            _EmptyBox('Failed to load wallets: ${walletsAsync.error}')
          else if (wallets.isEmpty && !walletsAsync.isLoading)
            const _EmptyBox('No active wallets found.')
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final w in wallets)
                  SizedBox(
                    width: 245,
                    child: Tactile3dCard(
                      backgroundColor: SksColors.inkNavy,
                      borderColor: SksColors.brass,
                      front: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w.name.toUpperCase(),
                            style: const TextStyle(
                              color: SksColors.brassDark,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            w.balance.format(),
                            style: const TextStyle(
                              color: Color(0xFFFFFFFF),
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tap to flip • ${w.walletType.replaceAll('_', ' ')}',
                            style: const TextStyle(
                              color: SksColors.textSecondaryDark,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      back: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w.name,
                            style: const TextStyle(
                              color: Color(0xFFFFFFFF),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Account: ${w.accountMasked ?? 'Internal'}',
                            style: const TextStyle(
                              color: SksColors.textSecondaryDark,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Negative allowed: ${w.allowNegative ? 'Yes' : 'No'}',
                            style: const TextStyle(
                              color: SksColors.textSecondaryDark,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 24),
          _SectionTitle(
            title: 'PARTNER EQUITY & INVESTMENT POSITIONS (TAP TO FLIP)',
            actionLabel: 'Settlement Matrix',
            onAction: () => onNavigate(5),
          ),
          const SizedBox(height: 10),
          if (ownersAsync.hasError)
            _EmptyBox('Failed to load owners: ${ownersAsync.error}')
          else if (owners.isEmpty && !ownersAsync.isLoading)
            const _EmptyBox(
              'No Owner profiles provisioned yet. Super Admin can add Owners in the Web Control Center.',
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final o in owners)
                  SizedBox(
                    width: 280,
                    child: _OwnerPosition3dCard(owner: o),
                  ),
              ],
            ),
          const SizedBox(height: 24),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCol = constraints.maxWidth >= 820;
              final agingCard = _ReceivableAgingCard(
                items: aging,
                onOpenJob: (jobId) => onNavigate(4, jobId: jobId),
              );
              final recentVouchersCard = _RecentVouchersCard(
                expenses: expenses.take(6).toList(),
                onOpenExpenses: () => onNavigate(5),
              );
              if (twoCol) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: agingCard),
                    const SizedBox(width: 16),
                    Expanded(child: recentVouchersCard),
                  ],
                );
              }
              return Column(
                children: [
                  agingCard,
                  const SizedBox(height: 16),
                  recentVouchersCard,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _HeaderBar extends StatelessWidget {
  const _HeaderBar({
    required this.onNewJob,
    required this.onNewExpense,
    required this.onTransfer,
    required this.onSettlement,
  });

  final VoidCallback onNewJob;
  final VoidCallback onNewExpense;
  final VoidCallback onTransfer;
  final VoidCallback onSettlement;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton.icon(
          onPressed: onNewJob,
          icon: const Icon(Icons.add_task_outlined, size: 16),
          label: const Text('New Work'),
        ),
        FilledButton.icon(
          onPressed: onNewExpense,
          style: FilledButton.styleFrom(backgroundColor: SksColors.brass),
          icon: const Icon(Icons.receipt_long_outlined, size: 16),
          label: const Text('Expense / Invest'),
        ),
        OutlinedButton.icon(
          onPressed: onTransfer,
          icon: const Icon(Icons.swap_horiz, size: 16),
          label: const Text('Transfer'),
        ),
        OutlinedButton.icon(
          onPressed: onSettlement,
          icon: const Icon(Icons.handshake_outlined, size: 16),
          label: const Text('Capital / Settle'),
        ),
      ],
    );
  }
}

class _KpiStrip extends StatelessWidget {
  const _KpiStrip({required this.pnl});
  final CompanyPnlSummary pnl;

  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        'NET COMPANY PROFIT',
        Money(pnl.netCompanyProfitPaisa),
        pnl.netCompanyProfitPaisa >= 0 ? SksColors.positive : SksColors.negative,
      ),
      (
        'COMPANY FREE CASH',
        Money(pnl.companyFreeCashPaisa),
        pnl.companyFreeCashPaisa >= 0 ? SksColors.inkNavy : SksColors.negative,
      ),
      (
        'TOTAL WALLET LIQUIDITY',
        Money(pnl.totalWalletCashPaisa),
        SksColors.inkNavy,
      ),
      (
        'UNPAID STAFF PAYABLES',
        Money(pnl.unpaidStaffPayablesPaisa),
        pnl.unpaidStaffPayablesPaisa > 0 ? SksColors.warning : SksColors.positive,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final colWidth = constraints.maxWidth >= 900
            ? (constraints.maxWidth - 36) / 4
            : constraints.maxWidth >= 540
                ? (constraints.maxWidth - 12) / 2
                : constraints.maxWidth;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final c in cards)
              SizedBox(
                width: colWidth,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.$1,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: SksColors.textMuted,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          c.$2.format(),
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: c.$3,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _OwnerPosition3dCard extends StatelessWidget {
  const _OwnerPosition3dCard({required this.owner});
  final OwnerPosition owner;

  @override
  Widget build(BuildContext context) {
    final qLabel = owner.partnerPositionQPaisa > 0
        ? 'Q + পাওনা'
        : owner.partnerPositionQPaisa < 0
            ? 'Q − দেনা'
            : 'Q Settled';
    final qColor = owner.partnerPositionQPaisa > 0
        ? SksColors.positive
        : owner.partnerPositionQPaisa < 0
            ? SksColors.negative
            : SksColors.textSecondary;

    return Tactile3dCard(
      borderColor: SksColors.border,
      front: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  owner.fullName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: SksColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                  border: Border.all(color: SksColors.border),
                ),
                child: Text(
                  '${owner.equityPercent.toStringAsFixed(1)}% Equity',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  qLabel,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: qColor, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                owner.q.format(showPlusSign: true),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: qColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Account B (Profit − Drawings)',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                owner.b.format(showPlusSign: true),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const Divider(height: 14),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'NET POSITION (Q + B)',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                owner.net.format(showPlusSign: true),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
      back: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${owner.fullName} (${owner.staffCode})',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 8),
          _BackMetric('Capital Deposited', Money(owner.capitalInvestedPaisa).format()),
          _BackMetric('Profit Credited', Money(owner.totalProfitCreditedPaisa).format()),
          _BackMetric('Total Drawings', Money(owner.totalDrawingsPaisa).format()),
          if (owner.lastDrawingPaisa != null)
            _BackMetric(
              'Last Drawing',
              '${Money(owner.lastDrawingPaisa!).format()} (${owner.lastDrawingDate ?? ''})',
            ),
        ],
      ),
    );
  }
}

class _BackMetric extends StatelessWidget {
  const _BackMetric(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: SksColors.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceivableAgingCard extends StatelessWidget {
  const _ReceivableAgingCard({
    required this.items,
    required this.onOpenJob,
  });

  final List<ReceivableAgingItem> items;
  final ValueChanged<String> onOpenJob;

  @override
  Widget build(BuildContext context) {
    final buckets = <String, int>{
      'not_due': 0,
      '0_7d': 0,
      '8_30d': 0,
      '30d_plus': 0,
    };
    for (final item in items) {
      buckets[item.agingBucket] = (buckets[item.agingBucket] ?? 0) + item.duePaisa;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'RECEIVABLE AGING SCHEDULE',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SksColors.textMuted),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _BucketChip('Not Due', buckets['not_due'] ?? 0, SksColors.textSecondary),
                _BucketChip('0–7 Days', buckets['0_7d'] ?? 0, SksColors.warning),
                _BucketChip('8–30 Days', buckets['8_30d'] ?? 0, SksColors.warning),
                _BucketChip('30+ Days', buckets['30d_plus'] ?? 0, SksColors.negative),
              ],
            ),
            const Divider(height: 20),
            if (items.isEmpty)
              const Text('All client receivables are settled.', style: TextStyle(fontSize: 12.5))
            else
              for (final item in items.take(5))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${item.jobCode} • ${item.title}'),
                  subtitle: Text('${item.displayLabel} • Due date ${item.referenceDate}'),
                  trailing: Text(
                    Money(item.duePaisa).format(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: SksColors.negative,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  onTap: () => onOpenJob(item.jobId),
                ),
          ],
        ),
      ),
    );
  }
}

class _BucketChip extends StatelessWidget {
  const _BucketChip(this.label, this.paisa, this.color);
  final String label;
  final int paisa;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: SksColors.surfaceAlt,
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: SksColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10.5, color: SksColors.textMuted)),
          Text(
            Money(paisa).format(),
            style: TextStyle(
              fontSize: 13,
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

class _RecentVouchersCard extends StatelessWidget {
  const _RecentVouchersCard({
    required this.expenses,
    required this.onOpenExpenses,
  });

  final List<ExpenseRecord> expenses;
  final VoidCallback onOpenExpenses;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'RECENT VOUCHERS & INVESTMENTS',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SksColors.textMuted),
                  ),
                ),
                TextButton(onPressed: onOpenExpenses, child: const Text('View All')),
              ],
            ),
            if (expenses.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No expense vouchers recorded yet.', style: TextStyle(fontSize: 12.5)),
              )
            else
              for (final e in expenses)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${e.voucherNo} • ${e.title}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            e.amount.format(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          StatusBadge(status: e.status),
                          const SizedBox(width: 6),
                          Flexible(
                            child: AttributionChip(
                              createdByName: e.createdByName,
                              createdByRole: e.createdByRole,
                              lastEditedByName: e.lastEditedByName,
                              lastEditedByRole: e.lastEditedByRole,
                              lastEditedAt: e.lastEditedAt,
                              version: e.version,
                              compact: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: SksColors.textMuted,
              letterSpacing: 0.6,
            ),
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    );
  }
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(message, style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}
