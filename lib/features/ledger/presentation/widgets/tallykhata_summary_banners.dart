import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/auth_controller.dart';
import '../../../../core/auth/auth_models.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/sks_tokens.dart';
import '../../../workforce/domain/workforce_models.dart';
import '../../../workforce/presentation/widgets/payroll_dialogs.dart';
import '../../../workforce/presentation/workforce_providers.dart';
import '../../domain/ledger_models.dart';
import '../ledger_providers.dart';

/// Live TallyKhata business connection banner tying Our Works (E/R/C/P)
/// directly to Company Cash and Staff & Manager Pending Salaries.
class TallyKhataOverviewWorksBanner extends ConsumerWidget {
  const TallyKhataOverviewWorksBanner({
    super.key,
    this.onOpenWorks,
    this.onNewWork,
  });

  final VoidCallback? onOpenWorks;
  final VoidCallback? onNewWork;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jobs = ref.watch(jobsProvider).asData?.value ?? const <JobProfitSummary>[];
    final pnl = ref.watch(companyPnlProvider).asData?.value ?? CompanyPnlSummary.empty;
    final staff =
        ref.watch(staffFinancialsProvider).asData?.value ?? const <StaffFinancialSummary>[];

    final totalRevenuePaisa = jobs.fold<int>(0, (s, j) => s + j.agreedRevenuePaisa);
    final totalInvestPaisa = jobs.fold<int>(0, (s, j) => s + j.totalCostEPaisa);
    final totalCollectedPaisa = jobs.fold<int>(0, (s, j) => s + j.collectedPaisa);
    final totalDuePaisa = jobs.fold<int>(0, (s, j) => s + j.duePaisa);
    final totalWorkProfitPaisa = jobs.fold<int>(0, (s, j) => s + j.netProfitPPaisa);
    final totalPendingSalariesPaisa =
        staff.fold<int>(0, (s, e) => s + (e.payablePaisa > 0 ? e.payablePaisa : 0));

    return Card(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
          gradient: LinearGradient(
            colors: [
              SksColors.inkNavy,
              SksColors.managerSlate.withValues(alpha: 0.96),
            ],
          ),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: SksColors.brass.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: SksColors.brassDark.withValues(alpha: 0.45),
                        ),
                      ),
                      child: const Icon(
                        Icons.auto_stories_outlined,
                        color: SksColors.brassDark,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TALLYKHATA OUR WORKS (${jobs.length})',
                          style: const TextStyle(
                            color: SksColors.brassDark,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                        const Text(
                          'আমাদের কাজ, খরচ, প্রফিট ও কোম্পানির ব্যালেন্স সংযোগ',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (onOpenWorks != null)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: SksColors.managerSlate,
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.white24),
                        ),
                        onPressed: onOpenWorks,
                        icon: const Icon(Icons.work_outline, size: 15),
                        label: const Text('Our Works'),
                      ),
                    if (onNewWork != null)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: SksColors.brass,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: onNewWork,
                        icon: const Icon(Icons.add, size: 15),
                        label: const Text('New Work Bite'),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _WorksMetricPill(
                  label: 'AGREED BUDGET (R)',
                  value: Money(totalRevenuePaisa),
                  valueColor: Colors.white,
                ),
                _WorksMetricPill(
                  label: 'WORK INVEST / COST (E)',
                  value: Money(totalInvestPaisa),
                  valueColor: const Color(0xFFF6C270),
                ),
                _WorksMetricPill(
                  label: 'COLLECTED (C)',
                  value: Money(totalCollectedPaisa),
                  valueColor: SksColors.positiveDark,
                ),
                _WorksMetricPill(
                  label: 'CLIENT DUE (বাকি)',
                  value: Money(totalDuePaisa),
                  valueColor: totalDuePaisa > 0
                      ? const Color(0xFFF6C270)
                      : SksColors.positiveDark,
                ),
                _WorksMetricPill(
                  label: 'AUTO PROFIT (P = R − E)',
                  value: Money(totalWorkProfitPaisa),
                  valueColor: totalWorkProfitPaisa >= 0
                      ? SksColors.positiveDark
                      : SksColors.negativeDark,
                ),
                _WorksMetricPill(
                  label: 'PENDING SALARIES',
                  value: Money(totalPendingSalariesPaisa),
                  valueColor: totalPendingSalariesPaisa > 0
                      ? const Color(0xFFF6C270)
                      : SksColors.positiveDark,
                ),
                _WorksMetricPill(
                  label: 'COMPANY FREE CASH',
                  value: Money(pnl.companyFreeCashPaisa),
                  valueColor: pnl.companyFreeCashPaisa >= 0
                      ? SksColors.positiveDark
                      : SksColors.negativeDark,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WorksMetricPill extends StatelessWidget {
  const _WorksMetricPill({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final Money value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 152),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value.format(),
            style: TextStyle(
              color: valueColor,
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Live Pending Monthly Salaries card shown on Owner & Manager dashboards
/// for 1st-of-month auto accruals and 1-tap joint salary payout.
class PendingSalaryOverviewBanner extends ConsumerStatefulWidget {
  const PendingSalaryOverviewBanner({
    super.key,
    this.onOpenPayroll,
  });

  final VoidCallback? onOpenPayroll;

  @override
  ConsumerState<PendingSalaryOverviewBanner> createState() =>
      _PendingSalaryOverviewBannerState();
}

class _PendingSalaryOverviewBannerState
    extends ConsumerState<PendingSalaryOverviewBanner> {
  bool _busy = false;

  Future<void> _syncMonth() async {
    setState(() => _busy = true);
    try {
      final res =
          await ref.read(workforceRepositoryProvider).syncMonthlyPendingPayroll();
      invalidateAllLedgerProviders(ref.invalidate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Monthly pending salaries synced (${res['accrued_count'] ?? 0} updated).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _notifyManagers() async {
    setState(() => _busy = true);
    try {
      final count =
          await ref.read(workforceRepositoryProvider).remindPendingSalaries();
      invalidateAllLedgerProviders(ref.invalidate);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Pending salary alert sent to $count manager/owner(s).',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Alert failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final staff =
        ref.watch(staffFinancialsProvider).asData?.value ?? const <StaffFinancialSummary>[];
    final wallets = ref.watch(walletsProvider).asData?.value ?? const <WalletBalance>[];
    final auth = ref.watch(authControllerProvider);
    final currentUserId = auth is AuthAuthenticated ? auth.profile.id : null;

    final pendingList = staff.where((s) => s.payablePaisa > 0).toList();
    final totalPendingPaisa =
        pendingList.fold<int>(0, (sum, s) => sum + s.payablePaisa);
    final hasPending = pendingList.isNotEmpty;

    return Card(
      color: hasPending ? SksColors.warningBg : SksColors.positiveBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SksSpacing.radiusMd),
        side: BorderSide(
          color: hasPending
              ? SksColors.warning.withValues(alpha: 0.45)
              : SksColors.positive.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasPending
                          ? Icons.pending_actions_outlined
                          : Icons.verified_outlined,
                      color: hasPending ? SksColors.warning : SksColors.positive,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasPending
                              ? 'Pending Monthly Salaries (${pendingList.length} • Total ${Money(totalPendingPaisa).format()})'
                              : 'All Monthly Salaries Cleared',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: hasPending
                                ? SksColors.warning
                                : SksColors.positive,
                          ),
                        ),
                        Text(
                          hasPending
                              ? 'প্রত্যেক মাসের ১ তারিখে নির্ধারিত বেতন পেন্ডিং হয় • Owner বা Manager যৌথভাবে পে করতে পারবেন'
                              : 'মাসিক নির্ধারিত বেতন সব পরিশোধ রয়েছে (১ তারিখে স্বয়ংক্রিয়ভাবে পেন্ডিং হবে)',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: SksColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _syncMonth,
                      icon: const Icon(Icons.sync, size: 15),
                      label: const Text('Sync 1st-of-Month'),
                    ),
                    if (hasPending)
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _notifyManagers,
                        icon: const Icon(Icons.notifications_active_outlined, size: 15),
                        label: const Text('Notify Managers'),
                      ),
                    if (widget.onOpenPayroll != null)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              hasPending ? SksColors.warning : SksColors.positive,
                        ),
                        onPressed: widget.onOpenPayroll,
                        icon: const Icon(Icons.payments_outlined, size: 15),
                        label: const Text('Open Payroll'),
                      ),
                  ],
                ),
              ],
            ),
            if (hasPending) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in pendingList.take(6))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: SksColors.surface,
                        borderRadius: BorderRadius.circular(SksSpacing.radiusSm),
                        border: Border.all(color: SksColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              '${s.fullName}: Pending ${s.payable.format()} • Paid ${s.totalPaid.format()}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          if (currentUserId != null && s.profileId != currentUserId) ...[
                            const SizedBox(width: 8),
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => showExecutePayoutDialog(
                                context,
                                ref,
                                staffList: staff,
                                wallets: wallets,
                                currentUserId: currentUserId,
                                initialPerson: s,
                              ),
                              child: const Text('Pay Now'),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
