import '../../../core/money/money.dart';

class WalletBalance {
  const WalletBalance({
    required this.walletId,
    required this.name,
    required this.walletType,
    required this.allowNegative,
    required this.isActive,
    required this.balancePaisa,
    this.custodianId,
    this.accountMasked,
  });

  final String walletId;
  final String name;
  final String walletType;
  final bool allowNegative;
  final bool isActive;
  final int balancePaisa;
  final String? custodianId;
  final String? accountMasked;

  Money get balance => Money(balancePaisa);

  factory WalletBalance.fromJson(Map<String, dynamic> json) {
    return WalletBalance(
      walletId: json['wallet_id'] as String,
      name: json['name'] as String,
      walletType: json['wallet_type'] as String,
      allowNegative: json['allow_negative'] as bool,
      isActive: json['is_active'] as bool,
      balancePaisa: (json['balance_paisa'] as num).toInt(),
      custodianId: json['custodian_id'] as String?,
      accountMasked: json['account_masked'] as String?,
    );
  }
}

class WalletEntryRecord {
  const WalletEntryRecord({
    required this.id,
    required this.walletId,
    required this.entryDate,
    required this.direction,
    required this.amountPaisa,
    required this.sourceType,
    required this.sourceId,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final String walletId;
  final String entryDate;
  final String direction;
  final int amountPaisa;
  final String sourceType;
  final String sourceId;
  final String description;
  final DateTime createdAt;

  Money get signedAmount => Money(direction == 'in' ? amountPaisa : -amountPaisa);

  factory WalletEntryRecord.fromJson(Map<String, dynamic> json) {
    return WalletEntryRecord(
      id: json['id'] as String,
      walletId: json['wallet_id'] as String,
      entryDate: json['entry_date'] as String,
      direction: json['direction'] as String,
      amountPaisa: (json['amount_paisa'] as num).toInt(),
      sourceType: json['source_type'] as String,
      sourceId: json['source_id'] as String,
      description: json['description'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class ExpenseSector {
  const ExpenseSector({
    required this.id,
    required this.nameEn,
    required this.nameBn,
    required this.isActive,
    required this.sortOrder,
  });

  final String id;
  final String nameEn;
  final String nameBn;
  final bool isActive;
  final int sortOrder;

  factory ExpenseSector.fromJson(Map<String, dynamic> json) {
    return ExpenseSector(
      id: json['id'] as String,
      nameEn: json['name_en'] as String,
      nameBn: json['name_bn'] as String,
      isActive: json['is_active'] as bool,
      sortOrder: (json['sort_order'] as num).toInt(),
    );
  }
}

class ClientSummary {
  const ClientSummary({
    required this.id,
    required this.name,
    this.phone,
    this.email,
    this.company,
  });

  final String id;
  final String name;
  final String? phone;
  final String? email;
  final String? company;

  factory ClientSummary.fromJson(Map<String, dynamic> json) {
    return ClientSummary(
      id: json['id'] as String,
      name: json['name'] as String,
      phone: json['phone'] as String?,
      email: json['email'] as String?,
      company: json['company'] as String?,
    );
  }
}

class JobProfitSummary {
  const JobProfitSummary({
    required this.jobId,
    required this.jobCode,
    required this.title,
    required this.workDate,
    required this.status,
    required this.isLocked,
    required this.agreedRevenuePaisa,
    required this.collectedPaisa,
    required this.writtenOffPaisa,
    required this.clientCreditPaisa,
    required this.duePaisa,
    required this.approvedExpensesPaisa,
    required this.approvedJobBillsPaisa,
    required this.totalCostEPaisa,
    required this.netProfitPPaisa,
    required this.alreadyAllocatedPaisa,
    required this.allocatableNowPaisa,
    required this.overAllocated,
    required this.createdByName,
    required this.createdByRole,
    required this.lastEditedByName,
    required this.lastEditedByRole,
    required this.lastEditedAt,
    required this.version,
    this.clientId,
    this.dueDate,
  });

  final String jobId;
  final String jobCode;
  final String title;
  final String? clientId;
  final String workDate;
  final String? dueDate;
  final String status;
  final bool isLocked;
  final int agreedRevenuePaisa;
  final int collectedPaisa;
  final int writtenOffPaisa;
  final int clientCreditPaisa;
  final int duePaisa;
  final int approvedExpensesPaisa;
  final int approvedJobBillsPaisa;
  final int totalCostEPaisa;
  final int netProfitPPaisa;
  final int alreadyAllocatedPaisa;
  final int allocatableNowPaisa;
  final bool overAllocated;
  final String createdByName;
  final String createdByRole;
  final String lastEditedByName;
  final String lastEditedByRole;
  final DateTime lastEditedAt;
  final int version;

  Money get revenue => Money(agreedRevenuePaisa);
  Money get collected => Money(collectedPaisa);
  Money get due => Money(duePaisa);
  Money get totalCost => Money(totalCostEPaisa);
  Money get netProfit => Money(netProfitPPaisa);
  Money get allocatableNow => Money(allocatableNowPaisa);

  factory JobProfitSummary.fromJson(Map<String, dynamic> json) {
    return JobProfitSummary(
      jobId: json['job_id'] as String,
      jobCode: json['job_code'] as String,
      title: json['title'] as String,
      clientId: json['client_id'] as String?,
      workDate: json['work_date'] as String,
      dueDate: json['due_date'] as String?,
      status: json['status'] as String,
      isLocked: json['is_locked'] as bool,
      agreedRevenuePaisa: (json['agreed_revenue_paisa'] as num).toInt(),
      collectedPaisa: (json['collected_paisa'] as num).toInt(),
      writtenOffPaisa: (json['written_off_paisa'] as num).toInt(),
      clientCreditPaisa: (json['client_credit_paisa'] as num).toInt(),
      duePaisa: (json['due_paisa'] as num).toInt(),
      approvedExpensesPaisa: (json['approved_expenses_paisa'] as num).toInt(),
      approvedJobBillsPaisa: (json['approved_job_bills_paisa'] as num).toInt(),
      totalCostEPaisa: (json['total_cost_e_paisa'] as num).toInt(),
      netProfitPPaisa: (json['net_profit_p_paisa'] as num).toInt(),
      alreadyAllocatedPaisa: (json['already_allocated_paisa'] as num).toInt(),
      allocatableNowPaisa: (json['allocatable_now_paisa'] as num).toInt(),
      overAllocated: json['over_allocated'] as bool,
      createdByName: json['created_by_name'] as String,
      createdByRole: json['created_by_role'] as String,
      lastEditedByName: json['last_edited_by_name'] as String,
      lastEditedByRole: json['last_edited_by_role'] as String,
      lastEditedAt: DateTime.parse(json['last_edited_at'] as String),
      version: (json['version'] as num).toInt(),
    );
  }
}

class ReceivableAgingItem {
  const ReceivableAgingItem({
    required this.jobId,
    required this.jobCode,
    required this.title,
    required this.referenceDate,
    required this.duePaisa,
    required this.daysPastDue,
    required this.agingBucket,
  });

  final String jobId;
  final String jobCode;
  final String title;
  final String referenceDate;
  final int duePaisa;
  final int daysPastDue;
  final String agingBucket;

  String get displayLabel => switch (agingBucket) {
    'not_due' => 'Not due',
    '0_7d' => '0-7d',
    '8_30d' => '8-30d',
    '30d_plus' => '30d+',
    _ => agingBucket,
  };

  factory ReceivableAgingItem.fromJson(Map<String, dynamic> json) {
    return ReceivableAgingItem(
      jobId: json['job_id'] as String,
      jobCode: json['job_code'] as String,
      title: json['title'] as String,
      referenceDate: json['reference_date'] as String,
      duePaisa: (json['due_paisa'] as num).toInt(),
      daysPastDue: (json['days_past_due'] as num).toInt(),
      agingBucket: json['aging_bucket'] as String,
    );
  }
}

class ExpenseRecord {
  const ExpenseRecord({
    required this.id,
    required this.voucherNo,
    required this.title,
    required this.sectorId,
    required this.expenseDate,
    required this.treatment,
    required this.amountPaisa,
    required this.status,
    required this.isLocked,
    required this.createdByName,
    required this.createdByRole,
    required this.lastEditedByName,
    required this.lastEditedByRole,
    required this.lastEditedAt,
    required this.version,
    this.jobId,
    this.vendorName,
    this.voucherPhotoPath,
    this.notes,
  });

  final String id;
  final String voucherNo;
  final String title;
  final String? jobId;
  final String sectorId;
  final String? vendorName;
  final String expenseDate;
  final String treatment;
  final int amountPaisa;
  final String? voucherPhotoPath;
  final String? notes;
  final String status;
  final bool isLocked;
  final String createdByName;
  final String createdByRole;
  final String lastEditedByName;
  final String lastEditedByRole;
  final DateTime lastEditedAt;
  final int version;

  Money get amount => Money(amountPaisa);

  factory ExpenseRecord.fromJson(Map<String, dynamic> json) {
    return ExpenseRecord(
      id: json['id'] as String,
      voucherNo: json['voucher_no'] as String,
      title: json['title'] as String,
      jobId: json['job_id'] as String?,
      sectorId: json['sector_id'] as String,
      vendorName: json['vendor_name'] as String?,
      expenseDate: json['expense_date'] as String,
      treatment: json['treatment'] as String,
      amountPaisa: (json['amount_paisa'] as num).toInt(),
      voucherPhotoPath: json['voucher_photo_path'] as String?,
      notes: json['notes'] as String?,
      status: json['status'] as String,
      isLocked: json['is_locked'] as bool,
      createdByName: json['created_by_name'] as String,
      createdByRole: json['created_by_role'] as String,
      lastEditedByName: json['last_edited_by_name'] as String,
      lastEditedByRole: json['last_edited_by_role'] as String,
      lastEditedAt: DateTime.parse(json['last_edited_at'] as String),
      version: (json['version'] as num).toInt(),
    );
  }
}

class JobBillRecord {
  const JobBillRecord({
    required this.id,
    required this.jobId,
    required this.personId,
    required this.description,
    required this.amountPaisa,
    required this.billDate,
    required this.status,
    required this.createdByName,
    required this.createdByRole,
    required this.lastEditedByName,
    required this.lastEditedByRole,
    required this.lastEditedAt,
    required this.version,
    this.notes,
  });

  final String id;
  final String jobId;
  final String personId;
  final String description;
  final int amountPaisa;
  final String billDate;
  final String status;
  final String? notes;
  final String createdByName;
  final String createdByRole;
  final String lastEditedByName;
  final String lastEditedByRole;
  final DateTime lastEditedAt;
  final int version;

  factory JobBillRecord.fromJson(Map<String, dynamic> json) {
    return JobBillRecord(
      id: json['id'] as String,
      jobId: json['job_id'] as String,
      personId: json['person_id'] as String,
      description: json['description'] as String,
      amountPaisa: (json['amount_paisa'] as num).toInt(),
      billDate: json['bill_date'] as String,
      status: json['status'] as String,
      notes: json['notes'] as String?,
      createdByName: json['created_by_name'] as String,
      createdByRole: json['created_by_role'] as String,
      lastEditedByName: json['last_edited_by_name'] as String,
      lastEditedByRole: json['last_edited_by_role'] as String,
      lastEditedAt: DateTime.parse(json['last_edited_at'] as String),
      version: (json['version'] as num).toInt(),
    );
  }
}

class OwnerPosition {
  const OwnerPosition({
    required this.ownerId,
    required this.staffCode,
    required this.fullName,
    required this.status,
    required this.currentBasisPoints,
    required this.partnerPositionQPaisa,
    required this.companyAccountBPaisa,
    required this.netBalancePaisa,
    required this.capitalInvestedPaisa,
    required this.totalProfitCreditedPaisa,
    required this.totalDrawingsPaisa,
    this.lastDrawingPaisa,
    this.lastDrawingDate,
  });

  final String ownerId;
  final String staffCode;
  final String fullName;
  final String status;
  final int currentBasisPoints;
  final int partnerPositionQPaisa;
  final int companyAccountBPaisa;
  final int netBalancePaisa;
  final int capitalInvestedPaisa;
  final int totalProfitCreditedPaisa;
  final int totalDrawingsPaisa;
  final int? lastDrawingPaisa;
  final String? lastDrawingDate;

  Money get q => Money(partnerPositionQPaisa);
  Money get b => Money(companyAccountBPaisa);
  Money get net => Money(netBalancePaisa);
  double get equityPercent => currentBasisPoints / 100.0;

  factory OwnerPosition.fromJson(Map<String, dynamic> json) {
    return OwnerPosition(
      ownerId: json['owner_id'] as String,
      staffCode: json['staff_code'] as String,
      fullName: json['full_name'] as String,
      status: json['status'] as String,
      currentBasisPoints: (json['current_basis_points'] as num).toInt(),
      partnerPositionQPaisa: (json['partner_position_q_paisa'] as num).toInt(),
      companyAccountBPaisa: (json['company_account_b_paisa'] as num).toInt(),
      netBalancePaisa: (json['net_balance_paisa'] as num).toInt(),
      capitalInvestedPaisa: (json['capital_invested_paisa'] as num).toInt(),
      totalProfitCreditedPaisa:
          (json['total_profit_credited_paisa'] as num).toInt(),
      totalDrawingsPaisa: (json['total_drawings_paisa'] as num).toInt(),
      lastDrawingPaisa: (json['last_drawing_paisa'] as num?)?.toInt(),
      lastDrawingDate: json['last_drawing_date'] as String?,
    );
  }
}

class CompanyPnlSummary {
  const CompanyPnlSummary({
    required this.totalJobProfitPaisa,
    required this.nonJobOperatingExpensesPaisa,
    required this.nonJobPayrollPaisa,
    required this.netCompanyProfitPaisa,
    required this.totalWalletCashPaisa,
    required this.unpaidStaffPayablesPaisa,
    required this.undrawnOwnerObligationsPaisa,
    required this.companyFreeCashPaisa,
  });

  final int totalJobProfitPaisa;
  final int nonJobOperatingExpensesPaisa;
  final int nonJobPayrollPaisa;
  final int netCompanyProfitPaisa;
  final int totalWalletCashPaisa;
  final int unpaidStaffPayablesPaisa;
  final int undrawnOwnerObligationsPaisa;
  final int companyFreeCashPaisa;

  static const CompanyPnlSummary empty = CompanyPnlSummary(
    totalJobProfitPaisa: 0,
    nonJobOperatingExpensesPaisa: 0,
    nonJobPayrollPaisa: 0,
    netCompanyProfitPaisa: 0,
    totalWalletCashPaisa: 0,
    unpaidStaffPayablesPaisa: 0,
    undrawnOwnerObligationsPaisa: 0,
    companyFreeCashPaisa: 0,
  );

  factory CompanyPnlSummary.fromJson(Map<String, dynamic> json) {
    return CompanyPnlSummary(
      totalJobProfitPaisa: (json['total_job_profit_paisa'] as num).toInt(),
      nonJobOperatingExpensesPaisa:
          (json['non_job_operating_expenses_paisa'] as num).toInt(),
      nonJobPayrollPaisa: (json['non_job_payroll_paisa'] as num).toInt(),
      netCompanyProfitPaisa: (json['net_company_profit_paisa'] as num).toInt(),
      totalWalletCashPaisa: (json['total_wallet_cash_paisa'] as num).toInt(),
      unpaidStaffPayablesPaisa:
          (json['unpaid_staff_payables_paisa'] as num).toInt(),
      undrawnOwnerObligationsPaisa:
          (json['undrawn_owner_obligations_paisa'] as num).toInt(),
      companyFreeCashPaisa: (json['company_free_cash_paisa'] as num).toInt(),
    );
  }
}

class ExpenseFunderInput {
  const ExpenseFunderInput.wallet({
    required this.walletId,
    required this.amountPaisa,
  })  : funderType = 'wallet',
        ownerId = null;

  const ExpenseFunderInput.ownerOutOfPocket({
    required this.ownerId,
    required this.amountPaisa,
  })  : funderType = 'owner_out_of_pocket',
        walletId = null;

  final String funderType;
  final String? walletId;
  final String? ownerId;
  final int amountPaisa;

  Map<String, dynamic> toJson() => {
    'funder_type': funderType,
    if (walletId != null) 'wallet_id': walletId,
    if (ownerId != null) 'owner_id': ownerId,
    'amount_paisa': amountPaisa,
  };
}

class SuggestedPartnerTransfer {
  const SuggestedPartnerTransfer({
    required this.fromOwnerId,
    required this.fromOwnerName,
    required this.toOwnerId,
    required this.toOwnerName,
    required this.amountPaisa,
  });

  final String fromOwnerId;
  final String fromOwnerName;
  final String toOwnerId;
  final String toOwnerName;
  final int amountPaisa;
}

/// Computes the fewest partner-to-partner transfers needed to bring all Q_i to zero.
List<SuggestedPartnerTransfer> suggestMinimumSettlements(
  List<OwnerPosition> positions,
) {
  final creditors = <({String id, String name, int rem})>[];
  final debtors = <({String id, String name, int owed})>[];

  for (final p in positions) {
    if (p.partnerPositionQPaisa > 0) {
      creditors.add((id: p.ownerId, name: p.fullName, rem: p.partnerPositionQPaisa));
    } else if (p.partnerPositionQPaisa < 0) {
      debtors.add((id: p.ownerId, name: p.fullName, owed: -p.partnerPositionQPaisa));
    }
  }

  creditors.sort((a, b) => b.rem.compareTo(a.rem));
  debtors.sort((a, b) => b.owed.compareTo(a.owed));

  final transfers = <SuggestedPartnerTransfer>[];
  var ci = 0;
  var di = 0;
  while (ci < creditors.length && di < debtors.length) {
    final c = creditors[ci];
    final d = debtors[di];
    final amt = c.rem < d.owed ? c.rem : d.owed;
    if (amt > 0) {
      transfers.add(
        SuggestedPartnerTransfer(
          fromOwnerId: d.id,
          fromOwnerName: d.name,
          toOwnerId: c.id,
          toOwnerName: c.name,
          amountPaisa: amt,
        ),
      );
    }
    final newCred = c.rem - amt;
    final newDebt = d.owed - amt;
    if (newCred == 0) {
      ci++;
    } else {
      creditors[ci] = (id: c.id, name: c.name, rem: newCred);
    }
    if (newDebt == 0) {
      di++;
    } else {
      debtors[di] = (id: d.id, name: d.name, owed: newDebt);
    }
  }
  return transfers;
}
