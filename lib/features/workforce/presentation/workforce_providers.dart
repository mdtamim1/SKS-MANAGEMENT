import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/auth/auth_controller.dart';
import '../data/workforce_repository.dart';
import '../domain/workforce_models.dart';

final workforceRepositoryProvider = Provider<WorkforceRepository>(
  (ref) => WorkforceRepository(ref.watch(supabaseClientProvider)),
);

final staffFinancialsProvider =
    FutureProvider<List<StaffFinancialSummary>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchStaffFinancials();
});

final payrollAccrualsProvider =
    FutureProvider.family<List<PayrollAccrualRecord>, String?>((
  ref,
  personId,
) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref
      .watch(workforceRepositoryProvider)
      .fetchPayrollAccruals(personId: personId);
});

final advancesProvider =
    FutureProvider.family<List<AdvanceRecord>, String?>((ref, personId) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchAdvances(personId: personId);
});

final payoutsProvider =
    FutureProvider.family<List<PayoutRecord>, String?>((ref, personId) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchPayouts(personId: personId);
});

final partyEntriesProvider = FutureProvider.family<List<PartyEntryRecord>,
    ({String? personId, String? ledgerBook})>((ref, filter) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchPartyEntries(
        personId: filter.personId,
        ledgerBook: filter.ledgerBook,
      );
});

final ownerTransactionsProvider =
    FutureProvider<List<OwnerTransactionRecord>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchOwnerTransactions();
});

final approvalsProvider = FutureProvider<List<ApprovalItem>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchApprovals();
});

final pendingApprovalCountProvider = Provider<int>((ref) {
  final list = ref.watch(approvalsProvider).asData?.value;
  if (list == null) return 0;
  return list.where((a) => a.status == 'pending').length;
});

final periodLocksProvider =
    FutureProvider<List<PeriodLockRecord>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchPeriodLocks();
});

final auditLogsProvider = FutureProvider<List<AuditLogRecord>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchAuditLogs();
});

final approvalThresholdsProvider =
    FutureProvider<List<ApprovalThresholdRecord>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchApprovalThresholds();
});

final managerPermissionsProvider =
    FutureProvider<List<ManagerPermissionRecord>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(workforceRepositoryProvider).fetchManagerPermissions();
});

void invalidateAllWorkforceProviders(void Function(ProviderOrFamily) invalidate) {
  invalidate(staffFinancialsProvider);
  invalidate(payrollAccrualsProvider);
  invalidate(advancesProvider);
  invalidate(payoutsProvider);
  invalidate(partyEntriesProvider);
  invalidate(ownerTransactionsProvider);
  invalidate(approvalsProvider);
  invalidate(periodLocksProvider);
  invalidate(auditLogsProvider);
  invalidate(approvalThresholdsProvider);
  invalidate(managerPermissionsProvider);
}
