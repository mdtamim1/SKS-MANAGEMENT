import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/sync/sync_status.dart';
import '../data/unified_repository.dart';
import '../domain/unified_models.dart';

final unifiedRepositoryProvider = Provider<UnifiedRepository>(
  (ref) => UnifiedRepository(ref.watch(supabaseClientProvider)),
);

final companyBoxProvider = FutureProvider<CompanyBoxDashboard>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) {
    return CompanyBoxDashboard.empty;
  }
  return ref.watch(unifiedRepositoryProvider).fetchDashboard();
});

final dailyCashflowProvider =
    FutureProvider<List<DailyCashflowPoint>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(unifiedRepositoryProvider).fetchDailyCashflow30d();
});

final yearlyCashflowProvider =
    FutureProvider<List<YearlyCashflowPoint>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(unifiedRepositoryProvider).fetchYearlyCashflow12m();
});

final ownerSummariesProvider =
    FutureProvider<List<OwnerLedgerSummary>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(unifiedRepositoryProvider).fetchOwners();
});

final ownerTxnsProvider =
    FutureProvider.family<List<OwnerTxn>, String>((ref, ownerId) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(unifiedRepositoryProvider).fetchOwnerTxns(ownerId);
});

final staffSummariesProvider =
    FutureProvider.family<List<StaffLedgerSummary>, String?>((ref, roleType) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref
      .watch(unifiedRepositoryProvider)
      .fetchStaffList(roleType: roleType);
});

final staffTxnsProvider =
    FutureProvider.family<List<StaffTxn>, String>((ref, personId) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(unifiedRepositoryProvider).fetchStaffTxns(personId);
});

final worksSummariesProvider =
    FutureProvider<List<WorkLedgerSummary>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(unifiedRepositoryProvider).fetchWorks();
});

final workTxnsProvider =
    FutureProvider.family<List<WorkTxn>, String>((ref, workId) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(unifiedRepositoryProvider).fetchWorkTxns(workId);
});

final billsExpensesProvider =
    FutureProvider<List<BillExpenseRecord>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(unifiedRepositoryProvider).fetchBillsExpenses();
});

class AuditMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void setMonth(DateTime m) {
    state = DateTime(m.year, m.month, 1);
  }

  void shiftMonths(int delta) {
    state = DateTime(state.year, state.month + delta, 1);
  }
}

final auditMonthProvider = NotifierProvider<AuditMonthNotifier, DateTime>(
  AuditMonthNotifier.new,
);

final monthlyAuditProvider = FutureProvider<MonthlyAuditReport>((ref) async {
  final month = ref.watch(auditMonthProvider);
  if (ref.watch(activeSessionKeyProvider) == null) {
    return MonthlyAuditReport(
      month: '${month.year}-${month.month.toString().padLeft(2, '0')}-01',
      monthLabel: '',
      periodStart: '',
      periodEnd: '',
      isMonthClosed: false,
      generatedAt: '',
      cashBox: const AuditCashBox(
        openingBalancePaisa: 0,
        cashInPaisa: 0,
        cashOutPaisa: 0,
        closingBalancePaisa: 0,
        workExpBoxPaisa: 0,
        staffPaidBoxPaisa: 0,
        billsPaidBoxPaisa: 0,
        ownerDrawBoxPaisa: 0,
      ),
      profitMerge: const AuditProfitMerge(
        worksContractPaisa: 0,
        worksCostPaisa: 0,
        worksCollectedPaisa: 0,
        worksProfitPaisa: 0,
        clientDuePaisa: 0,
        billsTotalPaisa: 0,
        expensesTotalPaisa: 0,
        unpaidBillsPaisa: 0,
        salariesAccruedPaisa: 0,
        salariesPaidPaisa: 0,
        pendingSalariesPaisa: 0,
        companyInvestTotalPaisa: 0,
        mergedNetProfitPaisa: 0,
      ),
      works: const [],
      workforce: const [],
      billsExpenses: const [],
      owners: const [],
    );
  }
  return ref.watch(unifiedRepositoryProvider).fetchMonthlyAudit(month);
});

void invalidateAllUnifiedProviders(void Function(ProviderOrFamily) invalidate) {
  invalidate(companyBoxProvider);
  invalidate(dailyCashflowProvider);
  invalidate(yearlyCashflowProvider);
  invalidate(ownerSummariesProvider);
  invalidate(ownerTxnsProvider);
  invalidate(staffSummariesProvider);
  invalidate(staffTxnsProvider);
  invalidate(worksSummariesProvider);
  invalidate(workTxnsProvider);
  invalidate(billsExpensesProvider);
  invalidate(monthlyAuditProvider);
}

final unifiedRealtimeCoordinatorProvider = Provider<void>((ref) {
  final sessionKey = ref.watch(activeSessionKeyProvider);
  if (sessionKey == null) return;

  final client = ref.watch(supabaseClientProvider);
  Timer? debounce;
  Timer? reconnectTimer;
  var disposed = false;
  var needsCatchup = false;

  void scheduleRefresh() {
    if (disposed) return;
    ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.syncing);
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 60), () {
      if (disposed) return;
      invalidateAllUnifiedProviders(ref.invalidate);
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.liveSynced);
    });
  }

  final channel = client.channel('unified_ledger:$sessionKey');
  const tables = [
    'ledger_owners',
    'ledger_owner_txns',
    'ledger_staff',
    'ledger_staff_txns',
    'ledger_works',
    'ledger_work_txns',
    'ledger_bills_expenses',
  ];

  for (final tbl in tables) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: tbl,
      callback: (_) => scheduleRefresh(),
    );
  }
  channel.subscribe((status, [err]) {
    if (disposed) return;
    if (status == RealtimeSubscribeStatus.subscribed) {
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.liveSynced);
      if (needsCatchup) {
        needsCatchup = false;
        invalidateAllUnifiedProviders(ref.invalidate);
      }
    } else if (status == RealtimeSubscribeStatus.channelError ||
        status == RealtimeSubscribeStatus.timedOut ||
        status == RealtimeSubscribeStatus.closed) {
      needsCatchup = true;
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.offline);
      reconnectTimer?.cancel();
      reconnectTimer = Timer(const Duration(seconds: 4), () {
        if (!disposed && ref.read(activeSessionKeyProvider) != null) {
          ref.invalidateSelf();
        }
      });
    }
  });

  ref.onDispose(() {
    disposed = true;
    debounce?.cancel();
    reconnectTimer?.cancel();
    client.removeChannel(channel);
  });
});
