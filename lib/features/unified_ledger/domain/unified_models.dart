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
    this.phone,
    this.notes,
  });

  final String id;
  final String name;
  final String? phone;
  final String? notes;
  final int openingBalancePaisa;
  final bool isActive;
  final int totalDepositedPaisa;
  final int totalWithdrawnPaisa;
  final int previousNetPaisa;
  final int currentBalancePaisa;

  Money get currentBalance => Money(currentBalancePaisa);
  Money get deposited => Money(totalDepositedPaisa);
  Money get withdrawn => Money(totalWithdrawnPaisa);
  Money get previousNet => Money(previousNetPaisa);

  factory OwnerLedgerSummary.fromJson(Map<String, dynamic> j) =>
      OwnerLedgerSummary(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String?,
        notes: j['notes'] as String?,
        openingBalancePaisa: (j['opening_balance_paisa'] as num).toInt(),
        isActive: j['is_active'] as bool,
        totalDepositedPaisa: (j['total_deposited_paisa'] as num).toInt(),
        totalWithdrawnPaisa: (j['total_withdrawn_paisa'] as num).toInt(),
        previousNetPaisa: (j['previous_net_paisa'] as num).toInt(),
        currentBalancePaisa: (j['current_balance_paisa'] as num).toInt(),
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
    this.notes,
  });

  final String id;
  final String ownerId;
  final String txType;
  final int amountPaisa;
  final String txDate;
  final String title;
  final String? notes;

  Money get amount => Money(amountPaisa);

  bool get isCredit =>
      txType == 'deposit' || txType == 'previous_receivable';

  factory OwnerTxn.fromJson(Map<String, dynamic> j) => OwnerTxn(
        id: j['id'] as String,
        ownerId: j['owner_id'] as String,
        txType: j['tx_type'] as String,
        amountPaisa: (j['amount_paisa'] as num).toInt(),
        txDate: j['tx_date'] as String,
        title: j['title'] as String,
        notes: j['notes'] as String?,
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
    this.notes,
    this.latestSalaryMonth,
    this.lastPaidDate,
  });

  final String id;
  final String roleType; // 'manager' | 'staff'
  final String fullName;
  final String? phone;
  final String? designation;
  final int monthlySalaryPaisa;
  final String joinDate;
  final String? notes;
  final bool isActive;
  final int totalAccruedPaisa;
  final int totalPreviousDuePaisa;
  final int totalAdvanceTakenPaisa;
  final int totalPaidPaisa;
  final int pendingBalancePaisa;
  final String? latestSalaryMonth;
  final String? lastPaidDate;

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
        monthlySalaryPaisa: (j['monthly_salary_paisa'] as num).toInt(),
        joinDate: j['join_date'] as String,
        notes: j['notes'] as String?,
        isActive: j['is_active'] as bool,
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
  final String title;
  final String? notes;

  Money get amount => Money(amountPaisa);

  bool get increasesPending =>
      txType == 'monthly_salary' || txType == 'previous_due';

  factory StaffTxn.fromJson(Map<String, dynamic> j) => StaffTxn(
        id: j['id'] as String,
        personId: j['person_id'] as String,
        txType: j['tx_type'] as String,
        amountPaisa: (j['amount_paisa'] as num).toInt(),
        txDate: j['tx_date'] as String,
        salaryMonth: j['salary_month'] as String?,
        paymentSource: j['payment_source'] as String,
        ownerId: j['owner_id'] as String?,
        title: j['title'] as String,
        notes: j['notes'] as String?,
      );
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
    this.dueDate,
    this.notes,
  });

  final String id;
  final String workCode;
  final String title;
  final String? clientName;
  final String? clientPhone;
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
