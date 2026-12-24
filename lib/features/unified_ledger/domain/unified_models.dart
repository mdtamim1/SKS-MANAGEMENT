import '../../../core/money/money.dart';

class CompanyBoxDashboard {
  const CompanyBoxDashboard({
    required this.totalCashInPaisa,
    required this.totalCashOutPaisa,
    required this.companyCashBalancePaisa,
    required this.worksCount,
    required this.totalWorksContractPaisa,
    required this.totalWorkExpensePaisa,
    required this.totalWorkCollectedPaisa,
    required this.clientDueTotalPaisa,
    required this.totalWorkProfitPaisa,
    required this.staffPendingTotalPaisa,
    required this.staffAdvanceOwedPaisa,
    required this.totalBillsPaisa,
    required this.totalCompanyExpensesPaisa,
    required this.unpaidBillsTotalPaisa,
    required this.totalPayableDuePaisa,
    required this.totalStaffPaidPaisa,
    required this.totalCompanyInvestPaisa,
    required this.totalAllInvestPaisa,
    required this.mergedNetProfitPaisa,
    required this.income7dPaisa,
    required this.expense7dPaisa,
    required this.deposit7dPaisa,
    required this.income30dPaisa,
    required this.expense30dPaisa,
    required this.deposit30dPaisa,
    this.income1yPaisa = 0,
    this.expense1yPaisa = 0,
  });

  final int totalCashInPaisa;
  final int totalCashOutPaisa;
  final int companyCashBalancePaisa;
  final int worksCount;
  final int totalWorksContractPaisa;
  final int totalWorkExpensePaisa;
  final int totalWorkCollectedPaisa;
  final int clientDueTotalPaisa;
  final int totalWorkProfitPaisa;
  final int staffPendingTotalPaisa;
  final int staffAdvanceOwedPaisa;
  final int totalBillsPaisa;
  final int totalCompanyExpensesPaisa;
  final int unpaidBillsTotalPaisa;
  final int totalPayableDuePaisa;
  final int totalStaffPaidPaisa;
  final int totalCompanyInvestPaisa;
  final int totalAllInvestPaisa;
  final int mergedNetProfitPaisa;
  final int income7dPaisa;
  final int expense7dPaisa;
  final int deposit7dPaisa;
  final int income30dPaisa;
  final int expense30dPaisa;
  final int deposit30dPaisa;
  final int income1yPaisa;
  final int expense1yPaisa;

  static const empty = CompanyBoxDashboard(
    totalCashInPaisa: 0,
    totalCashOutPaisa: 0,
    companyCashBalancePaisa: 0,
    worksCount: 0,
    totalWorksContractPaisa: 0,
    totalWorkExpensePaisa: 0,
    totalWorkCollectedPaisa: 0,
    clientDueTotalPaisa: 0,
    totalWorkProfitPaisa: 0,
    staffPendingTotalPaisa: 0,
    staffAdvanceOwedPaisa: 0,
    totalBillsPaisa: 0,
    totalCompanyExpensesPaisa: 0,
    unpaidBillsTotalPaisa: 0,
    totalPayableDuePaisa: 0,
    totalStaffPaidPaisa: 0,
    totalCompanyInvestPaisa: 0,
    totalAllInvestPaisa: 0,
    mergedNetProfitPaisa: 0,
    income7dPaisa: 0,
    expense7dPaisa: 0,
    deposit7dPaisa: 0,
    income30dPaisa: 0,
    expense30dPaisa: 0,
    deposit30dPaisa: 0,
    income1yPaisa: 0,
    expense1yPaisa: 0,
  );

  Money get companyCash => Money(companyCashBalancePaisa);
  Money get totalCashIn => Money(totalCashInPaisa);
  Money get totalCashOut => Money(totalCashOutPaisa);
  Money get clientDueTotal => Money(clientDueTotalPaisa);
  Money get payableDueTotal => Money(totalPayableDuePaisa);
  Money get totalWorkProfit => Money(totalWorkProfitPaisa);
  Money get totalCompanyInvest => Money(totalCompanyInvestPaisa);
  Money get mergedNetProfit => Money(mergedNetProfitPaisa);

  factory CompanyBoxDashboard.fromJson(Map<String, dynamic> j) =>
      CompanyBoxDashboard(
        totalCashInPaisa: (j['total_cash_in_paisa'] as num).toInt(),
        totalCashOutPaisa: (j['total_cash_out_paisa'] as num).toInt(),
        companyCashBalancePaisa:
            (j['company_cash_balance_paisa'] as num).toInt(),
        worksCount: (j['works_count'] as num).toInt(),
        totalWorksContractPaisa:
            (j['total_works_contract_paisa'] as num).toInt(),
        totalWorkExpensePaisa: (j['total_work_expense_paisa'] as num).toInt(),
        totalWorkCollectedPaisa:
            (j['total_work_collected_paisa'] as num).toInt(),
        clientDueTotalPaisa: (j['client_due_total_paisa'] as num).toInt(),
        totalWorkProfitPaisa: (j['total_work_profit_paisa'] as num).toInt(),
        staffPendingTotalPaisa: (j['staff_pending_total_paisa'] as num).toInt(),
        staffAdvanceOwedPaisa: (j['staff_advance_owed_paisa'] as num).toInt(),
        totalBillsPaisa: (j['total_bills_paisa'] as num).toInt(),
        totalCompanyExpensesPaisa:
            (j['total_company_expenses_paisa'] as num).toInt(),
        unpaidBillsTotalPaisa: (j['unpaid_bills_total_paisa'] as num).toInt(),
        totalPayableDuePaisa: (j['total_payable_due_paisa'] as num).toInt(),
        totalStaffPaidPaisa: (j['total_staff_paid_paisa'] as num).toInt(),
        totalCompanyInvestPaisa:
            (j['total_company_invest_paisa'] as num).toInt(),
        totalAllInvestPaisa: (j['total_all_invest_paisa'] as num).toInt(),
        mergedNetProfitPaisa: (j['merged_net_profit_paisa'] as num).toInt(),
        income7dPaisa: (j['income_7d_paisa'] as num).toInt(),
        expense7dPaisa: (j['expense_7d_paisa'] as num).toInt(),
        deposit7dPaisa: (j['deposit_7d_paisa'] as num).toInt(),
        income30dPaisa: (j['income_30d_paisa'] as num).toInt(),
        expense30dPaisa: (j['expense_30d_paisa'] as num).toInt(),
        deposit30dPaisa: (j['deposit_30d_paisa'] as num).toInt(),
        income1yPaisa: (j['income_1y_paisa'] as num?)?.toInt() ?? 0,
        expense1yPaisa: (j['expense_1y_paisa'] as num?)?.toInt() ?? 0,
      );
}

class DailyCashflowPoint {
  const DailyCashflowPoint({
    required this.dayDate,
    required this.incomePaisa,
    required this.expensePaisa,
    required this.depositPaisa,
  });

  final String dayDate;
  final int incomePaisa;
  final int expensePaisa;
  final int depositPaisa;

  factory DailyCashflowPoint.fromJson(Map<String, dynamic> j) =>
      DailyCashflowPoint(
        dayDate: j['day_date'] as String,
        incomePaisa: (j['income_paisa'] as num).toInt(),
        expensePaisa: (j['expense_paisa'] as num).toInt(),
        depositPaisa: (j['deposit_paisa'] as num).toInt(),
      );
}

class YearlyCashflowPoint {
  const YearlyCashflowPoint({
    required this.monthDate,
    required this.monthLabel,
    required this.incomePaisa,
    required this.expensePaisa,
  });

  final String monthDate;
  final String monthLabel;
  final int incomePaisa;
  final int expensePaisa;

  factory YearlyCashflowPoint.fromJson(Map<String, dynamic> j) =>
      YearlyCashflowPoint(
        monthDate: j['month_date'] as String,
        monthLabel: j['month_label'] as String,
        incomePaisa: (j['income_paisa'] as num).toInt(),
        expensePaisa: (j['expense_paisa'] as num).toInt(),
      );
}

class OwnerLedgerSummary {
  const OwnerLedgerSummary({
    required this.id,
    required this.name,
    required this.openingBalancePaisa,
    required this.isActive,
    required this.totalDepositedPaisa,
    required this.totalWithdrawnPaisa,
    required this.previousNetPaisa,
    required this.currentBalancePaisa,
    this.totalCompanyWithdrawnPaisa = 0,
    this.totalTransferInPaisa = 0,
    this.totalTransferOutPaisa = 0,
    this.totalOwnerBalWithdrawnPaisa = 0,
    this.totalLifetimeWithdrawnPaisa = 0,
    this.totalDirectSpendPaisa = 0,
    this.phone,
    this.address,
    this.notes,
    this.deletedAt,
  });

  final String id;
  final String name;
  final String? phone;
  final String? address;
  final String? notes;
  final int openingBalancePaisa;
  final bool isActive;
  final String? deletedAt;
  final int totalDepositedPaisa;
  final int totalWithdrawnPaisa;
  final int previousNetPaisa;
  final int currentBalancePaisa;
  final int totalCompanyWithdrawnPaisa;
  final int totalTransferInPaisa;
  final int totalTransferOutPaisa;
  final int totalOwnerBalWithdrawnPaisa;
  final int totalLifetimeWithdrawnPaisa;
  final int totalDirectSpendPaisa;

  bool get isDeleted => deletedAt != null;
  Money get currentBalance => Money(currentBalancePaisa);
  Money get deposited => Money(totalDepositedPaisa);
  Money get withdrawn => Money(totalWithdrawnPaisa);
  Money get companyWithdrawn => Money(totalCompanyWithdrawnPaisa);
  Money get ownerBalanceWithdrawn => Money(totalOwnerBalWithdrawnPaisa);
  Money get lifetimeWithdrawn => Money(totalLifetimeWithdrawnPaisa);
  Money get directSpend => Money(totalDirectSpendPaisa);
  Money get previousNet => Money(previousNetPaisa);

  factory OwnerLedgerSummary.fromJson(Map<String, dynamic> j) =>
      OwnerLedgerSummary(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String?,
        address: j['address'] as String?,
        notes: j['notes'] as String?,
        openingBalancePaisa: (j['opening_balance_paisa'] as num).toInt(),
        isActive: j['is_active'] as bool,
        deletedAt: j['deleted_at'] as String?,
        totalDepositedPaisa: (j['total_deposited_paisa'] as num).toInt(),
        totalWithdrawnPaisa: (j['total_withdrawn_paisa'] as num).toInt(),
        previousNetPaisa: (j['previous_net_paisa'] as num).toInt(),
        currentBalancePaisa: (j['current_balance_paisa'] as num).toInt(),
        totalCompanyWithdrawnPaisa:
            (j['total_company_withdrawn_paisa'] as num?)?.toInt() ?? 0,
        totalTransferInPaisa:
            (j['total_transfer_in_paisa'] as num?)?.toInt() ?? 0,
        totalTransferOutPaisa:
            (j['total_transfer_out_paisa'] as num?)?.toInt() ?? 0,
        totalOwnerBalWithdrawnPaisa:
            (j['total_owner_bal_withdrawn_paisa'] as num?)?.toInt() ?? 0,
        totalLifetimeWithdrawnPaisa:
            (j['total_lifetime_withdrawn_paisa'] as num?)?.toInt() ??
                ((j['total_company_withdrawn_paisa'] as num?)?.toInt() ?? 0),
        totalDirectSpendPaisa:
            (j['total_direct_spend_paisa'] as num?)?.toInt() ?? 0,
      );
}

class OwnerTxn {
  const OwnerTxn({
    required this.id,
    required this.ownerId,
    required this.txType,
    required this.amountPaisa,
    required this.txDate,
    required this.title,
    this.paymentSource = 'owner_balance',
    this.notes,
  });

  final String id;
  final String ownerId;
  final String txType;
  final int amountPaisa;
  final String txDate;
  final String title;
  final String paymentSource;
  final String? notes;

  Money get amount => Money(amountPaisa);

  bool get isCredit =>
      txType == 'deposit' ||
      txType == 'previous_receivable' ||
      txType == 'transfer_in';

  factory OwnerTxn.fromJson(Map<String, dynamic> j) => OwnerTxn(
        id: j['id'] as String,
        ownerId: j['owner_id'] as String,
        txType: j['tx_type'] as String,
        amountPaisa: (j['amount_paisa'] as num).toInt(),
        txDate: j['tx_date'] as String,
        title: j['title'] as String,
        paymentSource: (j['payment_source'] as String?) ?? 'owner_balance',
        notes: j['notes'] as String?,
      );
}

class OwnerSplitAllocation {
  const OwnerSplitAllocation({
    required this.ownerId,
    required this.ownerName,
    required this.amountPaisa,
  });

  final String ownerId;
  final String ownerName;
  final int amountPaisa;

  Map<String, dynamic> toJson() => {
        'owner_id': ownerId,
        'amount_paisa': amountPaisa,
      };

  factory OwnerSplitAllocation.fromJson(Map<String, dynamic> j) =>
      OwnerSplitAllocation(
        ownerId: j['owner_id'] as String,
        ownerName: (j['owner_name'] as String?) ?? '',
        amountPaisa: (j['amount_paisa'] as num).toInt(),
      );
}

class StaffLedgerSummary {
  const StaffLedgerSummary({
    required this.id,
    required this.roleType,
    required this.fullName,
    required this.monthlySalaryPaisa,
    required this.joinDate,
    required this.isActive,
    required this.totalAccruedPaisa,
    required this.totalPreviousDuePaisa,
    required this.totalAdvanceTakenPaisa,
    required this.totalPaidPaisa,
    required this.pendingBalancePaisa,
    this.phone,
    this.designation,
    this.address,
    this.notes,
    this.deletedAt,
    this.latestSalaryMonth,
    this.lastPaidDate,
  });

  final String id;
  final String roleType; // 'manager' | 'staff'
  final String fullName;
  final String? phone;
  final String? designation;
  final String? address;
  final int monthlySalaryPaisa;
  final String joinDate;
  final String? notes;
  final bool isActive;
  final String? deletedAt;
  final int totalAccruedPaisa;
  final int totalPreviousDuePaisa;
  final int totalAdvanceTakenPaisa;
  final int totalPaidPaisa;
  final int pendingBalancePaisa;
  final String? latestSalaryMonth;
  final String? lastPaidDate;

  bool get isDeleted => deletedAt != null;
  Money get monthlyRate => Money(monthlySalaryPaisa);
  Money get totalPaid => Money(totalPaidPaisa);
  Money get pendingBalance => Money(pendingBalancePaisa);

  factory StaffLedgerSummary.fromJson(Map<String, dynamic> j) =>
      StaffLedgerSummary(
        id: j['id'] as String,
        roleType: j['role_type'] as String,
        fullName: j['full_name'] as String,
        phone: j['phone'] as String?,
        designation: j['designation'] as String?,
        address: j['address'] as String?,
        monthlySalaryPaisa: (j['monthly_salary_paisa'] as num).toInt(),
        joinDate: j['join_date'] as String,
        notes: j['notes'] as String?,
        isActive: j['is_active'] as bool,
        deletedAt: j['deleted_at'] as String?,
        totalAccruedPaisa: (j['total_accrued_paisa'] as num).toInt(),
        totalPreviousDuePaisa: (j['total_previous_due_paisa'] as num).toInt(),
        totalAdvanceTakenPaisa: (j['total_advance_taken_paisa'] as num).toInt(),
        totalPaidPaisa: (j['total_paid_paisa'] as num).toInt(),
        pendingBalancePaisa: (j['pending_balance_paisa'] as num).toInt(),
        latestSalaryMonth: j['latest_salary_month'] as String?,
        lastPaidDate: j['last_paid_date'] as String?,
      );
}

class StaffTxn {
  const StaffTxn({
    required this.id,
    required this.personId,
    required this.txType,
    required this.amountPaisa,
    required this.txDate,
    required this.paymentSource,
    required this.title,
    this.ownerSplits = const [],
    this.salaryMonth,
    this.ownerId,
    this.notes,
  });

  final String id;
  final String personId;
  final String txType;
  final int amountPaisa;
  final String txDate;
  final String? salaryMonth;
  final String paymentSource;
  final String? ownerId;
  final List<OwnerSplitAllocation> ownerSplits;
  final String title;
  final String? notes;

  Money get amount => Money(amountPaisa);

  bool get increasesPending =>
      txType == 'monthly_salary' || txType == 'previous_due';

  factory StaffTxn.fromJson(Map<String, dynamic> j) {
    final rawSplits = j['owner_splits'];
    final splits = rawSplits is List
        ? rawSplits
            .map((e) =>
                OwnerSplitAllocation.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList()
        : const <OwnerSplitAllocation>[];
    return StaffTxn(
      id: j['id'] as String,
      personId: j['person_id'] as String,
      txType: j['tx_type'] as String,
      amountPaisa: (j['amount_paisa'] as num).toInt(),
      txDate: j['tx_date'] as String,
      salaryMonth: j['salary_month'] as String?,
      paymentSource: j['payment_source'] as String,
      ownerId: j['owner_id'] as String?,
      ownerSplits: splits,
      title: j['title'] as String,
      notes: j['notes'] as String?,
    );
  }
}

class WorkLedgerSummary {
  const WorkLedgerSummary({
    required this.id,
    required this.workCode,
    required this.title,
    required this.contractAmountPaisa,
    required this.openingDuePaisa,
    required this.workDate,
    required this.status,
    required this.totalExpensePaisa,
    required this.collectedPaisa,
    required this.previousDuePaisa,
    required this.clientDuePaisa,
    required this.netProfitPaisa,
    this.clientName,
    this.clientPhone,
    this.clientAddress,
    this.dueDate,
    this.notes,
  });

  final String id;
  final String workCode;
  final String title;
  final String? clientName;
  final String? clientPhone;
  final String? clientAddress;
  final int contractAmountPaisa;
  final int openingDuePaisa;
  final String workDate;
  final String? dueDate;
  final String status;
  final String? notes;
  final int totalExpensePaisa;
  final int collectedPaisa;
  final int previousDuePaisa;
  final int clientDuePaisa;
  final int netProfitPaisa;

  bool get isCompleted => status == 'completed';

  Money get contractAmount => Money(contractAmountPaisa);
  Money get totalExpense => Money(totalExpensePaisa);
  Money get collected => Money(collectedPaisa);
  Money get clientDue => Money(clientDuePaisa);
  Money get netProfit => Money(netProfitPaisa);

  factory WorkLedgerSummary.fromJson(Map<String, dynamic> j) =>
      WorkLedgerSummary(
        id: j['id'] as String,
        workCode: j['work_code'] as String,
        title: j['title'] as String,
        clientName: j['client_name'] as String?,
        clientPhone: j['client_phone'] as String?,
        clientAddress: j['client_address'] as String?,
        contractAmountPaisa: (j['contract_amount_paisa'] as num).toInt(),
        openingDuePaisa: (j['opening_due_paisa'] as num).toInt(),
        workDate: j['work_date'] as String,
        dueDate: j['due_date'] as String?,
        status: j['status'] as String,
        notes: j['notes'] as String?,
        totalExpensePaisa: (j['total_expense_paisa'] as num).toInt(),
        collectedPaisa: (j['collected_paisa'] as num).toInt(),
        previousDuePaisa: (j['previous_due_paisa'] as num).toInt(),
        clientDuePaisa: (j['client_due_paisa'] as num).toInt(),
        netProfitPaisa: (j['net_profit_paisa'] as num).toInt(),
      );
}

class WorkTxn {
  const WorkTxn({
    required this.id,
    required this.workId,
    required this.txType,
    required this.amountPaisa,
    required this.txDate,
    required this.title,
    required this.paymentSource,
    this.category,
    this.ownerId,
    this.notes,
  });

  final String id;
  final String workId;
  final String txType; // 'work_expense' | 'client_payment' | 'previous_client_due'
  final int amountPaisa;
  final String txDate;
  final String? category;
  final String title;
  final String paymentSource;
  final String? ownerId;
  final String? notes;

  Money get amount => Money(amountPaisa);

  factory WorkTxn.fromJson(Map<String, dynamic> j) => WorkTxn(
        id: j['id'] as String,
        workId: j['work_id'] as String,
        txType: j['tx_type'] as String,
        amountPaisa: (j['amount_paisa'] as num).toInt(),
        txDate: j['tx_date'] as String,
        category: j['category'] as String?,
        title: j['title'] as String,
        paymentSource: j['payment_source'] as String,
        ownerId: j['owner_id'] as String?,
        notes: j['notes'] as String?,
      );
}

class BillExpenseRecord {
  const BillExpenseRecord({
    required this.id,
    required this.sector,
    required this.category,
    required this.title,
    required this.amountPaisa,
    required this.txDate,
    required this.isPaid,
    required this.paymentSource,
    this.paidDate,
    this.ownerId,
    this.notes,
  });

  final String id;
  final String sector; // 'bill' | 'expense'
  final String category;
  final String title;
  final int amountPaisa;
  final String txDate;
  final bool isPaid;
  final String? paidDate;
  final String paymentSource;
  final String? ownerId;
  final String? notes;

  Money get amount => Money(amountPaisa);

  factory BillExpenseRecord.fromJson(Map<String, dynamic> j) =>
      BillExpenseRecord(
        id: j['id'] as String,
        sector: j['sector'] as String,
        category: j['category'] as String,
        title: j['title'] as String,
        amountPaisa: (j['amount_paisa'] as num).toInt(),
        txDate: j['tx_date'] as String,
        isPaid: j['is_paid'] as bool,
        paidDate: j['paid_date'] as String?,
        paymentSource: j['payment_source'] as String,
        ownerId: j['owner_id'] as String?,
        notes: j['notes'] as String?,
      );
}

// ---------------------------------------------------------------------------
// Comprehensive Monthly Audit Report Models (#10)
// ---------------------------------------------------------------------------
class AuditCashBox {
  const AuditCashBox({
    required this.openingBalancePaisa,
    required this.cashInPaisa,
    required this.cashOutPaisa,
    required this.closingBalancePaisa,
    required this.workExpBoxPaisa,
    required this.staffPaidBoxPaisa,
    required this.billsPaidBoxPaisa,
    required this.ownerDrawBoxPaisa,
  });

  final int openingBalancePaisa;
  final int cashInPaisa;
  final int cashOutPaisa;
  final int closingBalancePaisa;
  final int workExpBoxPaisa;
  final int staffPaidBoxPaisa;
  final int billsPaidBoxPaisa;
  final int ownerDrawBoxPaisa;

  factory AuditCashBox.fromJson(Map<String, dynamic> j) => AuditCashBox(
        openingBalancePaisa: (j['opening_balance_paisa'] as num).toInt(),
        cashInPaisa: (j['cash_in_paisa'] as num).toInt(),
        cashOutPaisa: (j['cash_out_paisa'] as num).toInt(),
        closingBalancePaisa: (j['closing_balance_paisa'] as num).toInt(),
        workExpBoxPaisa: (j['work_exp_box_paisa'] as num).toInt(),
        staffPaidBoxPaisa: (j['staff_paid_box_paisa'] as num).toInt(),
        billsPaidBoxPaisa: (j['bills_paid_box_paisa'] as num).toInt(),
        ownerDrawBoxPaisa: (j['owner_draw_box_paisa'] as num).toInt(),
      );
}

class AuditProfitMerge {
  const AuditProfitMerge({
    required this.worksContractPaisa,
    required this.worksCostPaisa,
    required this.worksCollectedPaisa,
    required this.worksProfitPaisa,
    required this.clientDuePaisa,
    required this.billsTotalPaisa,
    required this.expensesTotalPaisa,
    required this.unpaidBillsPaisa,
    required this.salariesAccruedPaisa,
    required this.salariesPaidPaisa,
    required this.pendingSalariesPaisa,
    required this.companyInvestTotalPaisa,
    required this.mergedNetProfitPaisa,
  });

  final int worksContractPaisa;
  final int worksCostPaisa;
  final int worksCollectedPaisa;
  final int worksProfitPaisa;
  final int clientDuePaisa;
  final int billsTotalPaisa;
  final int expensesTotalPaisa;
  final int unpaidBillsPaisa;
  final int salariesAccruedPaisa;
  final int salariesPaidPaisa;
  final int pendingSalariesPaisa;
  final int companyInvestTotalPaisa;
  final int mergedNetProfitPaisa;

  factory AuditProfitMerge.fromJson(Map<String, dynamic> j) => AuditProfitMerge(
        worksContractPaisa: (j['works_contract_paisa'] as num).toInt(),
        worksCostPaisa: (j['works_cost_paisa'] as num).toInt(),
        worksCollectedPaisa: (j['works_collected_paisa'] as num).toInt(),
        worksProfitPaisa: (j['works_profit_paisa'] as num).toInt(),
        clientDuePaisa: (j['client_due_paisa'] as num).toInt(),
        billsTotalPaisa: (j['bills_total_paisa'] as num).toInt(),
        expensesTotalPaisa: (j['expenses_total_paisa'] as num).toInt(),
        unpaidBillsPaisa: (j['unpaid_bills_paisa'] as num).toInt(),
        salariesAccruedPaisa: (j['salaries_accrued_paisa'] as num).toInt(),
        salariesPaidPaisa: (j['salaries_paid_paisa'] as num).toInt(),
        pendingSalariesPaisa: (j['pending_salaries_paisa'] as num).toInt(),
        companyInvestTotalPaisa: (j['company_invest_total_paisa'] as num).toInt(),
        mergedNetProfitPaisa: (j['merged_net_profit_paisa'] as num).toInt(),
      );
}

class AuditWorkItem {
  const AuditWorkItem({
    required this.workCode,
    required this.title,
    required this.workDate,
    required this.status,
    required this.contractAmountPaisa,
    required this.expensePaisa,
    required this.collectedPaisa,
    required this.clientDuePaisa,
    required this.netProfitPaisa,
    this.clientName,
  });

  final String workCode;
  final String title;
  final String? clientName;
  final String workDate;
  final String status;
  final int contractAmountPaisa;
  final int expensePaisa;
  final int collectedPaisa;
  final int clientDuePaisa;
  final int netProfitPaisa;

  factory AuditWorkItem.fromJson(Map<String, dynamic> j) => AuditWorkItem(
        workCode: j['work_code'] as String,
        title: j['title'] as String,
        clientName: j['client_name'] as String?,
        workDate: j['work_date'] as String,
        status: j['status'] as String,
        contractAmountPaisa: (j['contract_amount_paisa'] as num).toInt(),
        expensePaisa: (j['expense_paisa'] as num).toInt(),
        collectedPaisa: (j['collected_paisa'] as num).toInt(),
        clientDuePaisa: (j['client_due_paisa'] as num).toInt(),
        netProfitPaisa: (j['net_profit_paisa'] as num).toInt(),
      );
}

class AuditWorkforceItem {
  const AuditWorkforceItem({
    required this.roleType,
    required this.fullName,
    required this.monthlySalaryPaisa,
    required this.accruedInMonthPaisa,
    required this.paidInMonthPaisa,
    required this.pendingEndPaisa,
    this.designation,
  });

  final String roleType;
  final String fullName;
  final String? designation;
  final int monthlySalaryPaisa;
  final int accruedInMonthPaisa;
  final int paidInMonthPaisa;
  final int pendingEndPaisa;

  factory AuditWorkforceItem.fromJson(Map<String, dynamic> j) =>
      AuditWorkforceItem(
        roleType: j['role_type'] as String,
        fullName: j['full_name'] as String,
        designation: j['designation'] as String?,
        monthlySalaryPaisa: (j['monthly_salary_paisa'] as num).toInt(),
        accruedInMonthPaisa: (j['accrued_in_month_paisa'] as num).toInt(),
        paidInMonthPaisa: (j['paid_in_month_paisa'] as num).toInt(),
        pendingEndPaisa: (j['pending_end_paisa'] as num).toInt(),
      );
}

class AuditBillItem {
  const AuditBillItem({
    required this.sector,
    required this.category,
    required this.title,
    required this.amountPaisa,
    required this.txDate,
    required this.isPaid,
    required this.paymentSource,
  });

  final String sector;
  final String category;
  final String title;
  final int amountPaisa;
  final String txDate;
  final bool isPaid;
  final String paymentSource;

  factory AuditBillItem.fromJson(Map<String, dynamic> j) => AuditBillItem(
        sector: j['sector'] as String,
        category: j['category'] as String,
        title: j['title'] as String,
        amountPaisa: (j['amount_paisa'] as num).toInt(),
        txDate: j['tx_date'] as String,
        isPaid: j['is_paid'] as bool,
        paymentSource: j['payment_source'] as String,
      );
}

class AuditOwnerItem {
  const AuditOwnerItem({
    required this.name,
    required this.depositMonthPaisa,
    required this.ownerWithdrawMonthPaisa,
    required this.boxWithdrawMonthPaisa,
    required this.directSpendMonthPaisa,
    required this.transferInMonthPaisa,
    required this.transferOutMonthPaisa,
    required this.currentBalancePaisa,
  });

  final String name;
  final int depositMonthPaisa;
  final int ownerWithdrawMonthPaisa;
  final int boxWithdrawMonthPaisa;
  final int directSpendMonthPaisa;
  final int transferInMonthPaisa;
  final int transferOutMonthPaisa;
  final int currentBalancePaisa;

  factory AuditOwnerItem.fromJson(Map<String, dynamic> j) => AuditOwnerItem(
        name: j['name'] as String,
        depositMonthPaisa: (j['deposit_month_paisa'] as num).toInt(),
        ownerWithdrawMonthPaisa: (j['owner_withdraw_month_paisa'] as num).toInt(),
        boxWithdrawMonthPaisa: (j['box_withdraw_month_paisa'] as num).toInt(),
        directSpendMonthPaisa: (j['direct_spend_month_paisa'] as num).toInt(),
        transferInMonthPaisa: (j['transfer_in_month_paisa'] as num).toInt(),
        transferOutMonthPaisa: (j['transfer_out_month_paisa'] as num).toInt(),
        currentBalancePaisa: (j['current_balance_paisa'] as num).toInt(),
      );
}

class MonthlyAuditReport {
  const MonthlyAuditReport({
    required this.month,
    required this.monthLabel,
    required this.periodStart,
    required this.periodEnd,
    required this.isMonthClosed,
    required this.generatedAt,
    required this.cashBox,
    required this.profitMerge,
    required this.works,
    required this.workforce,
    required this.billsExpenses,
    required this.owners,
  });

  final String month;
  final String monthLabel;
  final String periodStart;
  final String periodEnd;
  final bool isMonthClosed;
  final String generatedAt;
  final AuditCashBox cashBox;
  final AuditProfitMerge profitMerge;
  final List<AuditWorkItem> works;
  final List<AuditWorkforceItem> workforce;
  final List<AuditBillItem> billsExpenses;
  final List<AuditOwnerItem> owners;

  factory MonthlyAuditReport.fromJson(Map<String, dynamic> j) =>
      MonthlyAuditReport(
        month: j['month'] as String,
        monthLabel: (j['month_label'] as String).replaceAll(RegExp(r'\s+'), ' ').trim(),
        periodStart: j['period_start'] as String,
        periodEnd: j['period_end'] as String,
        isMonthClosed: j['is_month_closed'] as bool,
        generatedAt: j['generated_at'] as String,
        cashBox: AuditCashBox.fromJson(
            Map<String, dynamic>.from(j['cash_box'] as Map)),
        profitMerge: AuditProfitMerge.fromJson(
            Map<String, dynamic>.from(j['profit_merge'] as Map)),
        works: (j['works'] as List)
            .map((e) =>
                AuditWorkItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        workforce: (j['workforce'] as List)
            .map((e) => AuditWorkforceItem.fromJson(
                Map<String, dynamic>.from(e as Map)))
            .toList(),
        billsExpenses: (j['bills_expenses'] as List)
            .map((e) =>
                AuditBillItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        owners: (j['owners'] as List)
            .map((e) =>
                AuditOwnerItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}
