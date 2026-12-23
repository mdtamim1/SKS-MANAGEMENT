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
        .order('day_date');
    return rows.map((r) => DailyCashflowPoint.fromJson(r)).toList();
  }

  Future<List<OwnerLedgerSummary>> fetchOwners() async {
    final rows = await _client
        .from('v_owner_ledger_summary')
        .select()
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
    int openingBalancePaisa = 0,
    String? notes,
  }) async {
    await _client.rpc(
      'ul_create_owner',
      params: {
        'p_name': name,
        'p_phone': phone,
        'p_opening_balance_paisa': openingBalancePaisa,
        'p_notes': notes,
      },
    );
  }

  Future<void> addOwnerTxn({
    required String ownerId,
    required String txType,
    required int amountPaisa,
    required DateTime txDate,
    String? title,
    String? notes,
  }) async {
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
      },
    );
  }

  Future<void> deleteOwnerTxn(String id) async {
    await _client.from('ledger_owner_txns').delete().eq('id', id);
  }

  Future<void> deleteOwner(String id) async {
    await _client.from('ledger_owners').delete().eq('id', id);
  }

  Future<List<StaffLedgerSummary>> fetchStaffList({String? roleType}) async {
    var q = _client.from('v_staff_ledger_summary').select();
    if (roleType != null) {
      q = q.eq('role_type', roleType);
    }
    final rows = await q.order('created_at');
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
    required int monthlySalaryPaisa,
    required DateTime joinDate,
    int openingDuePaisa = 0,
    String? notes,
  }) async {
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
      },
    );
  }

  Future<void> updateStaffRate({
    required String personId,
    required int monthlySalaryPaisa,
  }) async {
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
    String? title,
    String? notes,
  }) async {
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
      },
    );
  }

  Future<int> syncMonthlyPayroll() async {
    final res = await _client.rpc('sync_unified_monthly_payroll');
    final map = Map<String, dynamic>.from(res as Map);
    return (map['accrued_count'] as num).toInt();
  }

  Future<void> deleteStaffTxn(String id) async {
    await _client.from('ledger_owner_txns').delete().eq('ref_entity_id', id);
    await _client.from('ledger_staff_txns').delete().eq('id', id);
  }

  Future<void> deleteStaff(String id) async {
    await _client.from('ledger_staff').delete().eq('id', id);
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
  }) async {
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
  }) async {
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

  Future<void> setWorkStatus(String workId, String status) async {
    await _client.rpc(
      'ul_set_work_status',
      params: {'p_work_id': workId, 'p_status': status},
    );
  }

  Future<void> deleteWorkTxn(String id) async {
    await _client.from('ledger_owner_txns').delete().eq('ref_entity_id', id);
    await _client.from('ledger_work_txns').delete().eq('id', id);
  }

  Future<void> deleteWork(String id) async {
    await _client.from('ledger_works').delete().eq('id', id);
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
  }) async {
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
  }) async {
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

  Future<void> deleteBillExpense(String id) async {
    await _client.from('ledger_owner_txns').delete().eq('ref_entity_id', id);
    await _client.from('ledger_bills_expenses').delete().eq('id', id);
  }
}
