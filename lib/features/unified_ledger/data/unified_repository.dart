import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/unified_models.dart';

class UnifiedRepository {
  UnifiedRepository(this._client);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  String _isoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<CompanyBoxDashboard> fetchDashboard() async {
    final rows = await _client.from('v_company_box_dashboard').select().limit(1);
    if (rows.isEmpty) return CompanyBoxDashboard.empty;
    return CompanyBoxDashboard.fromJson(rows.first);
  }

  Future<List<DailyCashflowPoint>> fetchDailyCashflow30d() async {
    final rows = await _client
        .from('v_daily_cashflow_30d')
        .select()
        .order('day_date', ascending: true);
    return rows.map((r) => DailyCashflowPoint.fromJson(r)).toList();
  }

  Future<List<YearlyCashflowPoint>> fetchYearlyCashflow12m() async {
    final rows = await _client
        .from('v_yearly_cashflow_12m')
        .select()
        .order('month_date', ascending: true);
    return rows.map((r) => YearlyCashflowPoint.fromJson(r)).toList();
  }

  Future<List<OwnerLedgerSummary>> fetchOwners() async {
    final rows = await _client
        .from('v_owner_ledger_summary')
        .select()
        .isFilter('deleted_at', null)
        .order('is_active', ascending: false)
        .order('created_at');
    return rows.map((r) => OwnerLedgerSummary.fromJson(r)).toList();
  }

  Future<List<OwnerTxn>> fetchOwnerTxns(String ownerId) async {
    final rows = await _client
        .from('ledger_owner_txns')
        .select()
        .eq('owner_id', ownerId)
        .order('tx_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => OwnerTxn.fromJson(r)).toList();
  }

  Future<void> createOwner({
    required String name,
    String? phone,
    String? address,
    int openingBalancePaisa = 0,
    String? notes,
    String? totpCode,
  }) async {
    if (openingBalancePaisa != 0) {
      await verifyFreshTotp(totpCode ?? '');
    }
    await _client.rpc(
      'ul_create_owner',
      params: {
        'p_name': name,
        'p_phone': phone,
        'p_opening_balance_paisa': openingBalancePaisa,
        'p_notes': notes,
        'p_address': address,
      },
    );
  }

  Future<void> updateOwnerProfile({
    required String ownerId,
    required String name,
    String? phone,
    String? address,
    String? notes,
  }) async {
    await _client.rpc(
      'ul_update_owner_profile',
      params: {
        'p_owner_id': ownerId,
        'p_name': name,
        'p_phone': phone,
        'p_address': address,
        'p_notes': notes,
      },
    );
  }

  Future<void> setOwnerActive({
    required String ownerId,
    required bool isActive,
  }) async {
    await _client.rpc(
      'ul_set_owner_active',
      params: {
        'p_owner_id': ownerId,
        'p_is_active': isActive,
      },
    );
  }

  Future<void> addOwnerTxn({
    required String ownerId,
    required String txType,
    required int amountPaisa,
    required DateTime txDate,
    String paymentSource = 'owner_balance',
    String? title,
    String? notes,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_add_owner_txn',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_owner_id': ownerId,
        'p_tx_type': txType,
        'p_amount_paisa': amountPaisa,
        'p_tx_date': _isoDate(txDate),
        'p_title': title,
        'p_notes': notes,
        'p_payment_source': paymentSource,
      },
    );
  }

  Future<void> transferBetweenOwners({
    required String fromOwnerId,
    required String toOwnerId,
    required int amountPaisa,
    required DateTime txDate,
    String? notes,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_transfer_between_owners',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_from_owner_id': fromOwnerId,
        'p_to_owner_id': toOwnerId,
        'p_amount_paisa': amountPaisa,
        'p_tx_date': _isoDate(txDate),
        'p_notes': notes,
      },
    );
  }

  Future<List<StaffLedgerSummary>> fetchStaffList({String? roleType}) async {
    var q = _client
        .from('v_staff_ledger_summary')
        .select()
        .isFilter('deleted_at', null);
    if (roleType != null) {
      q = q.eq('role_type', roleType);
    }
    final rows = await q.order('is_active', ascending: false).order('created_at');
    return rows.map((r) => StaffLedgerSummary.fromJson(r)).toList();
  }

  Future<List<StaffTxn>> fetchStaffTxns(String personId) async {
    final rows = await _client
        .from('ledger_staff_txns')
        .select()
        .eq('person_id', personId)
        .order('tx_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => StaffTxn.fromJson(r)).toList();
  }

  Future<void> createStaff({
    required String roleType,
    required String fullName,
    String? phone,
    String? designation,
    String? address,
    required int monthlySalaryPaisa,
    required DateTime joinDate,
    int openingDuePaisa = 0,
    String? notes,
    String? totpCode,
  }) async {
    if (monthlySalaryPaisa > 0 || openingDuePaisa != 0) {
      await verifyFreshTotp(totpCode ?? '');
    }
    await _client.rpc(
      'ul_create_staff',
      params: {
        'p_role_type': roleType,
        'p_full_name': fullName,
        'p_phone': phone,
        'p_designation': designation,
        'p_monthly_salary_paisa': monthlySalaryPaisa,
        'p_join_date': _isoDate(joinDate),
        'p_opening_due_paisa': openingDuePaisa,
        'p_notes': notes,
        'p_address': address,
      },
    );
  }

  Future<void> updateStaffProfile({
    required String personId,
    required String fullName,
    String? phone,
    String? designation,
    String? address,
    required int monthlySalaryPaisa,
    String? notes,
    bool requireTotp = false,
    String? totpCode,
  }) async {
    if (requireTotp) {
      await verifyFreshTotp(totpCode ?? '');
    }
    await _client.rpc(
      'ul_update_staff_profile',
      params: {
        'p_person_id': personId,
        'p_full_name': fullName,
        'p_phone': phone,
        'p_designation': designation,
        'p_address': address,
        'p_monthly_salary_paisa': monthlySalaryPaisa,
        'p_notes': notes,
      },
    );
  }

  Future<void> setStaffActive({
    required String personId,
    required bool isActive,
  }) async {
    await _client.rpc(
      'ul_set_staff_active',
      params: {
        'p_person_id': personId,
        'p_is_active': isActive,
      },
    );
  }

  Future<void> updateStaffRate({
    required String personId,
    required int monthlySalaryPaisa,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_update_staff_rate',
      params: {
        'p_person_id': personId,
        'p_monthly_salary_paisa': monthlySalaryPaisa,
      },
    );
  }

  Future<void> addStaffTxn({
    required String personId,
    required String txType,
    required int amountPaisa,
    required DateTime txDate,
    String paymentSource = 'company_box',
    String? ownerId,
    List<OwnerSplitAllocation>? ownerSplits,
    String? title,
    String? notes,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_add_staff_txn',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_person_id': personId,
        'p_tx_type': txType,
        'p_amount_paisa': amountPaisa,
        'p_tx_date': _isoDate(txDate),
        'p_payment_source': paymentSource,
        'p_owner_id': ownerId,
        'p_title': title,
        'p_notes': notes,
        'p_owner_splits': ownerSplits?.map((s) => s.toJson()).toList(),
      },
    );
  }

  Future<int> ensureCurrentMonthPayroll() async {
    final res = await _client.rpc('ul_ensure_current_month_payroll');
    final map = Map<String, dynamic>.from(res as Map);
    return (map['accrued_count'] as num).toInt();
  }

  Future<int> syncMonthlyPayroll() async {
    final res = await _client.rpc('sync_unified_monthly_payroll');
    final map = Map<String, dynamic>.from(res as Map);
    return (map['accrued_count'] as num).toInt();
  }

  Future<List<WorkLedgerSummary>> fetchWorks() async {
    final rows = await _client
        .from('v_works_ledger_summary')
        .select()
        .order('work_date', ascending: false)
        .order('created_at', ascending: false);
    return rows.map((r) => WorkLedgerSummary.fromJson(r)).toList();
  }

  Future<List<WorkTxn>> fetchWorkTxns(String workId) async {
    final rows = await _client
        .from('ledger_work_txns')
        .select()
        .eq('work_id', workId)
        .order('tx_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => WorkTxn.fromJson(r)).toList();
  }

  Future<void> createWork({
    required String title,
    String? clientName,
    String? clientPhone,
    String? clientAddress,
    required int contractAmountPaisa,
    int openingDuePaisa = 0,
    required DateTime workDate,
    DateTime? dueDate,
    String? notes,
    int initialExpensePaisa = 0,
    String? initialExpenseTitle,
    String initialExpenseSource = 'company_box',
    String? initialOwnerId,
    int clientAdvancePaisa = 0,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_create_work',
      params: {
        'p_title': title,
        'p_client_name': clientName,
        'p_client_phone': clientPhone,
        'p_contract_amount_paisa': contractAmountPaisa,
        'p_opening_due_paisa': openingDuePaisa,
        'p_work_date': _isoDate(workDate),
        'p_due_date': dueDate != null ? _isoDate(dueDate) : null,
        'p_notes': notes,
        'p_initial_expense_paisa': initialExpensePaisa,
        'p_initial_expense_title': initialExpenseTitle,
        'p_initial_expense_source': initialExpenseSource,
        'p_initial_owner_id': initialOwnerId,
        'p_client_advance_paisa': clientAdvancePaisa,
        'p_client_address': clientAddress,
      },
    );
  }

  Future<void> updateWork({
    required String workId,
    required String title,
    String? clientName,
    String? clientPhone,
    String? clientAddress,
    required int contractAmountPaisa,
    required DateTime workDate,
    DateTime? dueDate,
    String? notes,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_update_work',
      params: {
        'p_work_id': workId,
        'p_title': title,
        'p_client_name': clientName,
        'p_client_phone': clientPhone,
        'p_contract_amount_paisa': contractAmountPaisa,
        'p_work_date': _isoDate(workDate),
        'p_due_date': dueDate != null ? _isoDate(dueDate) : null,
        'p_notes': notes,
        'p_client_address': clientAddress,
      },
    );
  }

  Future<void> addWorkTxn({
    required String workId,
    required String txType,
    required int amountPaisa,
    required DateTime txDate,
    String? category,
    String? title,
    String paymentSource = 'company_box',
    String? ownerId,
    String? notes,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_add_work_txn',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_work_id': workId,
        'p_tx_type': txType,
        'p_amount_paisa': amountPaisa,
        'p_tx_date': _isoDate(txDate),
        'p_category': category,
        'p_title': title,
        'p_payment_source': paymentSource,
        'p_owner_id': ownerId,
        'p_notes': notes,
      },
    );
  }

  Future<void> setWorkStatus(
    String workId,
    String status, {
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_set_work_status',
      params: {'p_work_id': workId, 'p_status': status},
    );
  }

  Future<List<BillExpenseRecord>> fetchBillsExpenses() async {
    final rows = await _client
        .from('ledger_bills_expenses')
        .select()
        .order('tx_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(300);
    return rows.map((r) => BillExpenseRecord.fromJson(r)).toList();
  }

  Future<void> addBillExpense({
    required String sector,
    required String category,
    required String title,
    required int amountPaisa,
    required DateTime txDate,
    bool isPaid = true,
    String paymentSource = 'company_box',
    String? ownerId,
    String? notes,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_add_bill_expense',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_sector': sector,
        'p_category': category,
        'p_title': title,
        'p_amount_paisa': amountPaisa,
        'p_tx_date': _isoDate(txDate),
        'p_is_paid': isPaid,
        'p_payment_source': paymentSource,
        'p_owner_id': ownerId,
        'p_notes': notes,
      },
    );
  }

  Future<void> markBillPaid({
    required String billId,
    required DateTime paidDate,
    String paymentSource = 'company_box',
    String? ownerId,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_mark_bill_paid',
      params: {
        'p_bill_id': billId,
        'p_paid_date': _isoDate(paidDate),
        'p_payment_source': paymentSource,
        'p_owner_id': ownerId,
      },
    );
  }

  /// Verifies fresh Google Authenticator TOTP challenge with Supabase MFA.
  Future<void> verifyFreshTotp(String totpCode) async {
    final trimmed = totpCode.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      throw const AuthException(
        'Enter a valid 6-digit Google Authenticator code.',
      );
    }
    final factors = await _client.auth.mfa.listFactors();
    final verified = factors.totp
        .where((f) => f.status == FactorStatus.verified)
        .toList();
    if (verified.isEmpty) {
      throw const AuthException(
        'No verified Google Authenticator factor configured.',
      );
    }
    await _client.auth.mfa.challengeAndVerify(
      factorId: verified.first.id,
      code: trimmed,
    );
  }

  /// Verifies fresh Google Authenticator TOTP challenge (#8) and invokes secure delete RPC.
  Future<void> deleteWithTotp({
    required String entityType,
    required String entryId,
    required String totpCode,
  }) async {
    await verifyFreshTotp(totpCode);
    await _client.rpc(
      'ul_delete_ledger_entry',
      params: {
        'p_entity_type': entityType,
        'p_entry_id': entryId,
      },
    );
  }

  Future<MonthlyAuditReport> fetchMonthlyAudit(DateTime monthStart) async {
    final normalized = DateTime(monthStart.year, monthStart.month, 1);
    final res = await _client.rpc(
      'ul_get_monthly_audit',
      params: {'p_month': _isoDate(normalized)},
    );
    return MonthlyAuditReport.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<Map<String, dynamic>> exportFullBackup() async {
    final res = await _client.rpc('ul_export_full_backup');
    return Map<String, dynamic>.from(res as Map);
  }
}
