import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/workforce_models.dart';

class WorkforceRepository {
  WorkforceRepository(this._client);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  Future<List<StaffFinancialSummary>> fetchStaffFinancials() async {
    final rows = await _client
        .from('v_staff_financials')
        .select()
        .order('staff_code');
    return rows.map((r) => StaffFinancialSummary.fromJson(r)).toList();
  }

  Future<List<PayrollAccrualRecord>> fetchPayrollAccruals({
    String? personId,
  }) async {
    var q = _client.from('payroll_accruals').select();
    if (personId != null) {
      q = q.eq('person_id', personId);
    }
    final rows = await q
        .order('payroll_month', ascending: false)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => PayrollAccrualRecord.fromJson(r)).toList();
  }

  Future<List<AdvanceRecord>> fetchAdvances({String? personId}) async {
    var q = _client.from('advances').select();
    if (personId != null) {
      q = q.eq('person_id', personId);
    }
    final rows = await q
        .order('advance_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => AdvanceRecord.fromJson(r)).toList();
  }

  Future<List<PayoutRecord>> fetchPayouts({String? personId}) async {
    var q = _client.from('payouts').select();
    if (personId != null) {
      q = q.eq('person_id', personId);
    }
    final rows = await q
        .order('payout_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => PayoutRecord.fromJson(r)).toList();
  }

  Future<List<PartyEntryRecord>> fetchPartyEntries({
    String? personId,
    String? ledgerBook,
  }) async {
    var q = _client.from('party_entries').select();
    if (personId != null) {
      q = q.eq('person_id', personId);
    }
    if (ledgerBook != null) {
      q = q.eq('ledger_book', ledgerBook);
    }
    final rows = await q
        .order('entry_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(250);
    return rows.map((r) => PartyEntryRecord.fromJson(r)).toList();
  }

  Future<List<OwnerTransactionRecord>> fetchOwnerTransactions() async {
    final rows = await _client
        .from('owner_transactions')
        .select()
        .order('tx_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => OwnerTransactionRecord.fromJson(r)).toList();
  }

  Future<List<ApprovalItem>> fetchApprovals() async {
    final rows = await _client
        .from('approvals')
        .select()
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => ApprovalItem.fromJson(r)).toList();
  }

  Future<List<PeriodLockRecord>> fetchPeriodLocks() async {
    final rows = await _client
        .from('period_locks')
        .select()
        .order('period_month', ascending: false);
    return rows.map((r) => PeriodLockRecord.fromJson(r)).toList();
  }

  Future<List<AuditLogRecord>> fetchAuditLogs() async {
    final rows = await _client
        .from('audit_logs')
        .select()
        .order('created_at', ascending: false)
        .limit(150);
    return rows.map((r) => AuditLogRecord.fromJson(r)).toList();
  }

  Future<List<ApprovalThresholdRecord>> fetchApprovalThresholds() async {
    final rows = await _client
        .from('approval_thresholds')
        .select()
        .order('entity_type');
    return rows.map((r) => ApprovalThresholdRecord.fromJson(r)).toList();
  }

  Future<List<ManagerPermissionRecord>> fetchManagerPermissions() async {
    final rows = await _client
        .from('manager_permissions')
        .select()
        .order('updated_at', ascending: false);
    return rows.map((r) => ManagerPermissionRecord.fromJson(r)).toList();
  }

  Future<Map<String, dynamic>> runPayroll({
    required String personId,
    required DateTime payrollMonth,
    int? workedDays,
    int bonusPaisa = 0,
    int manualAdjustmentPaisa = 0,
    String? notes,
  }) async {
    final res = await _client.rpc(
      'run_payroll',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_person_id': personId,
        'p_payroll_month': _isoMonth(payrollMonth),
        'p_worked_days': workedDays,
        'p_bonus_paisa': bonusPaisa,
        'p_manual_adjustment_paisa': manualAdjustmentPaisa,
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> giveAdvance({
    required String personId,
    required String walletId,
    required DateTime advanceDate,
    required int amountPaisa,
    String? notes,
  }) async {
    final res = await _client.rpc(
      'give_advance',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_person_id': personId,
        'p_wallet_id': walletId,
        'p_advance_date': _isoDate(advanceDate),
        'p_amount_paisa': amountPaisa,
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> executePayout({
    required String personId,
    String? walletId,
    required DateTime payoutDate,
    required String payoutKind,
    required int grossSettledPaisa,
    int advanceRecoveredPaisa = 0,
    String channel = 'Cash',
    String? notes,
  }) async {
    final res = await _client.rpc(
      'execute_payout',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_person_id': personId,
        'p_wallet_id': walletId,
        'p_payout_date': _isoDate(payoutDate),
        'p_payout_kind': payoutKind,
        'p_gross_settled_paisa': grossSettledPaisa,
        'p_advance_recovered_paisa': advanceRecoveredPaisa,
        'p_channel': channel,
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> recordDrawing({
    required String ownerId,
    required String walletId,
    required DateTime txDate,
    required int amountPaisa,
    String? notes,
  }) async {
    final res = await _client.rpc(
      'record_drawing',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_owner_id': ownerId,
        'p_wallet_id': walletId,
        'p_tx_date': _isoDate(txDate),
        'p_amount_paisa': amountPaisa,
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> decideApproval({
    required String approvalId,
    required String decision,
    String? note,
  }) async {
    await _client.rpc(
      'decide_approval',
      params: {
        'p_approval_id': approvalId,
        'p_decision': decision,
        'p_note': note,
      },
    );
  }

  Future<void> lockPeriod({
    required DateTime periodMonth,
    required String reason,
  }) async {
    await _client.rpc(
      'lock_period',
      params: {
        'p_period_month': _isoMonth(periodMonth),
        'p_reason': reason,
      },
    );
  }

  Future<void> unlockPeriod({
    required DateTime periodMonth,
    required String reason,
  }) async {
    await _client.rpc(
      'unlock_period',
      params: {
        'p_period_month': _isoMonth(periodMonth),
        'p_reason': reason,
      },
    );
  }

  Future<void> setSalaryRate({
    required String profileId,
    required DateTime effectiveFrom,
    required int monthlyRatePaisa,
    String? reason,
  }) async {
    await _client.rpc(
      'set_salary_rate',
      params: {
        'p_profile_id': profileId,
        'p_effective_from': _isoDate(effectiveFrom),
        'p_monthly_rate_paisa': monthlyRatePaisa,
        'p_reason': reason,
      },
    );
  }

  Future<void> setApprovalThreshold({
    required String entityType,
    required int thresholdPaisa,
    String? reason,
  }) async {
    await _client.rpc(
      'set_approval_threshold',
      params: {
        'p_entity_type': entityType,
        'p_threshold_paisa': thresholdPaisa,
        'p_reason': reason,
      },
    );
  }

  Future<void> setManagerPermissions({
    required String profileId,
    required bool canCreateJobs,
    required bool canEditOwnJobs,
    required bool canCreateExpenses,
    required bool canEditOwnExpenses,
    required bool canIssuePayouts,
    required int maxPayoutPaisa,
    String? allowedWalletId,
  }) async {
    await _client.rpc(
      'set_manager_permissions',
      params: {
        'p_profile_id': profileId,
        'p_can_create_jobs': canCreateJobs,
        'p_can_edit_own_jobs': canEditOwnJobs,
        'p_can_create_expenses': canCreateExpenses,
        'p_can_edit_own_expenses': canEditOwnExpenses,
        'p_can_issue_payouts': canIssuePayouts,
        'p_max_payout_paisa': maxPayoutPaisa,
        'p_allowed_wallet_id': allowedWalletId,
      },
    );
  }

  /// Password-protected financial edit flow:
  /// 1) Verifies password + rate limit via `verify-edit-password` Edge Function.
  /// 2) Exchanges short-lived one-time `grant_token` via `apply_financial_edit`.
  Future<Map<String, dynamic>> verifyPasswordAndApplyEdit({
    required String password,
    required String targetTable,
    required String targetId,
    required Map<String, dynamic> payload,
    required String reason,
  }) async {
    final fnRes = await _client.functions.invoke(
      'verify-edit-password',
      body: {
        'password': password,
        'target_table': targetTable,
        'target_id': targetId,
        'payload': payload,
        'reason': reason,
      },
    );

    final fnData = fnRes.data;
    if (fnData is! Map) {
      throw Exception('Invalid response from verify-edit-password');
    }
    if (fnData['error'] != null) {
      throw Exception(fnData['error'].toString());
    }
    final grantToken = fnData['grant_token'] as String?;
    if (grantToken == null || grantToken.isEmpty) {
      throw Exception('Missing edit grant token');
    }

    final rpcRes = await _client.rpc(
      'apply_financial_edit',
      params: {
        'p_grant_token': grantToken,
        'p_target_table': targetTable,
        'p_target_id': targetId,
        'p_payload': payload,
        'p_reason': reason,
      },
    );
    return Map<String, dynamic>.from(rpcRes as Map);
  }

  Future<Map<String, dynamic>> syncMonthlyPendingPayroll({
    DateTime? month,
  }) async {
    final res = await _client.rpc(
      'sync_monthly_pending_payroll',
      params: {
        'p_month': month != null ? _isoMonth(month) : null,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<int> remindPendingSalaries() async {
    final res = await _client.rpc('remind_pending_salaries');
    return (res as num).toInt();
  }

  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _isoMonth(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-01';
}
