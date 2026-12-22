import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/auth/auth_models.dart';
import '../../../core/sync/sync_status.dart';
import '../../notifications/presentation/notification_providers.dart';
import '../../workforce/presentation/workforce_providers.dart';
import '../data/ledger_repository.dart';
import '../data/voucher_storage_service.dart';
import '../domain/ledger_models.dart';

final ledgerRepositoryProvider = Provider<LedgerRepository>(
  (ref) => LedgerRepository(ref.watch(supabaseClientProvider)),
);

final voucherStorageProvider = Provider<VoucherStorageService>(
  (ref) => VoucherStorageService(ref.watch(supabaseClientProvider)),
);

final walletsProvider = FutureProvider<List<WalletBalance>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchWallets();
});

final expenseSectorsProvider = FutureProvider<List<ExpenseSector>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchSectors();
});

final clientsProvider = FutureProvider<List<ClientSummary>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchClients();
});

final jobsProvider = FutureProvider<List<JobProfitSummary>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchJobs();
});

final receivableAgingProvider = FutureProvider<List<ReceivableAgingItem>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchReceivableAging();
});

final expensesProvider = FutureProvider<List<ExpenseRecord>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchExpenses();
});

final ownerPositionsProvider = FutureProvider<List<OwnerPosition>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchOwnerPositions();
});

final companyPnlProvider = FutureProvider<CompanyPnlSummary>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) {
    return CompanyPnlSummary.empty;
  }
  return ref.watch(ledgerRepositoryProvider).fetchCompanyPnl();
});

final directoryProfilesProvider =
    FutureProvider.family<List<UserProfile>, String?>((ref, role) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchDirectoryProfiles(role: role);
});

final walletEntriesProvider =
    FutureProvider.family<List<WalletEntryRecord>, String?>((ref, walletId) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchWalletEntries(walletId: walletId);
});

final jobBillsProvider =
    FutureProvider.family<List<JobBillRecord>, String>((ref, jobId) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(ledgerRepositoryProvider).fetchJobBills(jobId);
});

void invalidateAllLedgerProviders(void Function(ProviderOrFamily) invalidate) {
  invalidate(walletsProvider);
  invalidate(walletEntriesProvider);
  invalidate(expenseSectorsProvider);
  invalidate(clientsProvider);
  invalidate(jobsProvider);
  invalidate(receivableAgingProvider);
  invalidate(expensesProvider);
  invalidate(jobBillsProvider);
  invalidate(ownerPositionsProvider);
  invalidate(companyPnlProvider);
  invalidate(directoryProfilesProvider);
  invalidateAllWorkforceProviders(invalidate);
  invalidateAllNotificationProviders(invalidate);
}

/// Subscribes to Supabase Realtime Postgres changes across ledger tables and
/// automatically invalidates providers for millisecond cross-device sync.
final ledgerRealtimeSyncProvider = Provider.autoDispose<void>((ref) {
  final sessionKey = ref.watch(activeSessionKeyProvider);
  if (sessionKey == null) return;
  final client = ref.watch(supabaseClientProvider);
  final channel = client.channel('public:ledger_sync');
  Timer? debounce;

  Future.microtask(() {
    ref.read(fcmPushServiceProvider).initializeAndSync(
          onForegroundPush: () =>
              invalidateAllNotificationProviders(ref.invalidate),
        );
  });

  void onLedgerChange(PostgresChangePayload payload) {
    ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.syncing);
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 140), () {
      invalidateAllLedgerProviders(ref.invalidate);
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.liveSynced);
    });
  }

  const tables = [
    'jobs',
    'job_collections',
    'job_bills',
    'expenses',
    'wallet_entries',
    'profit_allocations',
    'owner_transactions',
    'equity_shares',
    'clients',
    'profiles',
    'payouts',
    'advances',
    'payroll_accruals',
    'salary_rates',
    'approvals',
    'period_locks',
    'approval_thresholds',
    'manager_permissions',
    'audit_logs',
    'notifications',
    'notification_deliveries',
  ];

  for (final table in tables) {
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: table,
      callback: onLedgerChange,
    );
  }

  channel.subscribe((status, [error]) {
    if (status == RealtimeSubscribeStatus.subscribed) {
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.liveSynced);
    } else if (status == RealtimeSubscribeStatus.channelError ||
        status == RealtimeSubscribeStatus.timedOut ||
        status == RealtimeSubscribeStatus.closed) {
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.offline);
    }
  });

  ref.onDispose(() {
    debounce?.cancel();
    client.removeChannel(channel);
  });
});
