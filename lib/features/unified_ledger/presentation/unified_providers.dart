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

void invalidateAllUnifiedProviders(void Function(ProviderOrFamily) invalidate) {
  invalidate(companyBoxProvider);
  invalidate(dailyCashflowProvider);
  invalidate(ownerSummariesProvider);
  invalidate(ownerTxnsProvider);
  invalidate(staffSummariesProvider);
  invalidate(staffTxnsProvider);
  invalidate(worksSummariesProvider);
  invalidate(workTxnsProvider);
  invalidate(billsExpensesProvider);
}

final unifiedRealtimeCoordinatorProvider = Provider<void>((ref) {
  final sessionKey = ref.watch(activeSessionKeyProvider);
  if (sessionKey == null) return;

  final client = ref.watch(supabaseClientProvider);
  Timer? debounce;

  void scheduleRefresh() {
    ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.syncing);
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 120), () {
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
    if (status == RealtimeSubscribeStatus.subscribed) {
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.liveSynced);
    }
  });

  ref.onDispose(() {
    debounce?.cancel();
    client.removeChannel(channel);
  });
});
