import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/auth/auth_models.dart';
import '../domain/ledger_models.dart';

class LedgerRepository {
  LedgerRepository(this._client);

  final SupabaseClient _client;
  static const _uuid = Uuid();

  Future<List<WalletBalance>> fetchWallets() async {
    final rows = await _client
        .from('v_wallet_balances')
        .select()
        .order('name');
    return rows.map((r) => WalletBalance.fromJson(r)).toList();
  }

  Future<List<WalletEntryRecord>> fetchWalletEntries({String? walletId}) async {
    var query = _client.from('wallet_entries').select();
    if (walletId != null) {
      query = query.eq('wallet_id', walletId);
    }
    final rows = await query
        .order('entry_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map((r) => WalletEntryRecord.fromJson(r)).toList();
  }

  Future<List<ExpenseSector>> fetchSectors() async {
    final rows = await _client
        .from('expense_sectors')
        .select()
        .eq('is_active', true)
        .order('sort_order');
    return rows.map((r) => ExpenseSector.fromJson(r)).toList();
  }

  Future<List<ClientSummary>> fetchClients() async {
    final rows = await _client
        .from('clients')
        .select('id, name, phone, email, company')
        .eq('is_active', true)
        .order('name');
    return rows.map((r) => ClientSummary.fromJson(r)).toList();
  }

  Future<List<UserProfile>> fetchDirectoryProfiles({String? role}) async {
    var query = _client.from('profiles').select();
    if (role != null) {
      query = query.eq('role', role);
    }
    final rows = await query.order('full_name');
    return rows.map((r) => UserProfile.fromJson(r)).toList();
  }

  Future<List<JobProfitSummary>> fetchJobs() async {
    final rows = await _client
        .from('v_job_profit')
        .select()
        .order('work_date', ascending: false);
    return rows.map((r) => JobProfitSummary.fromJson(r)).toList();
  }

  Future<List<ReceivableAgingItem>> fetchReceivableAging() async {
    final rows = await _client
        .from('v_receivable_aging')
        .select()
        .order('days_past_due', ascending: false);
    return rows.map((r) => ReceivableAgingItem.fromJson(r)).toList();
  }

  Future<List<ExpenseRecord>> fetchExpenses({String? jobId}) async {
    var query = _client.from('expenses').select();
    if (jobId != null) {
      query = query.eq('job_id', jobId);
    }
    final rows = await query
        .order('expense_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => ExpenseRecord.fromJson(r)).toList();
  }

  Future<List<JobBillRecord>> fetchJobBills(String jobId) async {
    final rows = await _client
        .from('job_bills')
        .select()
        .eq('job_id', jobId)
        .order('bill_date', ascending: false);
    return rows.map((r) => JobBillRecord.fromJson(r)).toList();
  }

  Future<List<OwnerPosition>> fetchOwnerPositions() async {
    final rows = await _client
        .from('v_owner_position')
        .select()
        .order('staff_code');
    return rows.map((r) => OwnerPosition.fromJson(r)).toList();
  }

  Future<CompanyPnlSummary> fetchCompanyPnl() async {
    final rows = await _client.from('v_company_pnl').select().limit(1);
    if (rows.isEmpty) return CompanyPnlSummary.empty;
    return CompanyPnlSummary.fromJson(rows.first);
  }

  Future<ClientSummary> saveClient({
    required String name,
    String? phone,
    String? email,
    String? company,
    String? address,
    String? notes,
  }) async {
    final res = await _client.rpc(
      'save_client',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_name': name,
        'p_phone': phone,
        'p_email': email,
        'p_company': company,
        'p_address': address,
        'p_notes': notes,
      },
    );
    return ClientSummary.fromJson(Map<String, dynamic>.from(res as Map));
  }

  Future<Map<String, dynamic>> saveJob({
    required String title,
    String? clientId,
    required DateTime workDate,
    DateTime? dueDate,
    required String workMethod,
    required int agreedRevenuePaisa,
    String? notes,
  }) async {
    final res = await _client.rpc(
      'save_job',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_title': title,
        'p_client_id': clientId,
        'p_work_date': _isoDate(workDate),
        'p_due_date': dueDate != null ? _isoDate(dueDate) : null,
        'p_work_method': workMethod,
        'p_agreed_revenue_paisa': agreedRevenuePaisa,
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> recordCollection({
    required String jobId,
    required String walletId,
    required int amountPaisa,
    required DateTime collectionDate,
    String? referenceNo,
    String? notes,
  }) async {
    await _client.rpc(
      'record_collection',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_job_id': jobId,
        'p_wallet_id': walletId,
        'p_amount_paisa': amountPaisa,
        'p_collection_date': _isoDate(collectionDate),
        'p_reference_no': referenceNo,
        'p_notes': notes,
      },
    );
  }

  Future<void> addJobBill({
    required String jobId,
    required String personId,
    required String description,
    required int amountPaisa,
    required DateTime billDate,
    String? notes,
  }) async {
    await _client.rpc(
      'add_job_bill',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_job_id': jobId,
        'p_person_id': personId,
        'p_description': description,
        'p_amount_paisa': amountPaisa,
        'p_bill_date': _isoDate(billDate),
        'p_notes': notes,
      },
    );
  }

  Future<Map<String, dynamic>> saveExpense({
    required String title,
    String? jobId,
    required String sectorId,
    String? vendorName,
    required DateTime expenseDate,
    required String treatment,
    required int amountPaisa,
    required List<ExpenseFunderInput> funders,
    String? voucherPhotoPath,
    String? notes,
  }) async {
    final res = await _client.rpc(
      'save_expense',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_title': title,
        'p_job_id': jobId,
        'p_sector_id': sectorId,
        'p_vendor_name': vendorName,
        'p_expense_date': _isoDate(expenseDate),
        'p_treatment': treatment,
        'p_amount_paisa': amountPaisa,
        'p_funders': funders.map((f) => f.toJson()).toList(),
        'p_voucher_photo_path': voucherPhotoPath,
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> allocateProfit({
    required String jobId,
    required DateTime allocationDate,
    required String targetType,
    required int amountPaisa,
    String? notes,
  }) async {
    await _client.rpc(
      'allocate_profit',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_job_id': jobId,
        'p_allocation_date': _isoDate(allocationDate),
        'p_target_type': targetType,
        'p_amount_paisa': amountPaisa,
        'p_notes': notes,
      },
    );
  }

  Future<void> recordSettlement({
    required String txType,
    required String ownerId,
    String? counterpartyOwnerId,
    String? walletId,
    required DateTime txDate,
    required int amountPaisa,
    String? notes,
  }) async {
    await _client.rpc(
      'record_settlement',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_tx_type': txType,
        'p_owner_id': ownerId,
        'p_counterparty_owner_id': counterpartyOwnerId,
        'p_wallet_id': walletId,
        'p_tx_date': _isoDate(txDate),
        'p_amount_paisa': amountPaisa,
        'p_notes': notes,
      },
    );
  }

  Future<void> transferWallet({
    required String fromWalletId,
    required String toWalletId,
    required DateTime transferDate,
    required int amountPaisa,
    String? notes,
  }) async {
    await _client.rpc(
      'transfer_wallet',
      params: {
        'p_idempotency_key': _uuid.v4(),
        'p_from_wallet_id': fromWalletId,
        'p_to_wallet_id': toWalletId,
        'p_transfer_date': _isoDate(transferDate),
        'p_amount_paisa': amountPaisa,
        'p_notes': notes,
      },
    );
  }

  Future<void> saveEquityShareSet({
    required DateTime effectiveFrom,
    required List<({String ownerId, int basisPoints, int sortOrder})> shares,
    String? notes,
  }) async {
    await _client.rpc(
      'save_equity_share_set',
      params: {
        'p_effective_from': _isoDate(effectiveFrom),
        'p_shares': shares
            .map(
              (s) => {
                'owner_id': s.ownerId,
                'basis_points': s.basisPoints,
                'sort_order': s.sortOrder,
              },
            )
            .toList(),
        'p_notes': notes,
      },
    );
  }

  String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
