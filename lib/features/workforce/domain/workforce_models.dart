import '../../../core/money/money.dart';

/// Deterministic integer-paisa salary proration matching SQL:
/// `round((monthly_rate_paisa::numeric * worked_days) / calendar_days)`.
int computeProratedSalaryPaisa({
  required int monthlyRatePaisa,
  required int calendarDaysInMonth,
  required int workedDays,
}) {
  if (monthlyRatePaisa <= 0 || workedDays <= 0 || calendarDaysInMonth <= 0) {
    return 0;
  }
  final clampedWorked =
      workedDays > calendarDaysInMonth ? calendarDaysInMonth : workedDays;
  final num = BigInt.from(monthlyRatePaisa) * BigInt.from(clampedWorked);
  final den = BigInt.from(calendarDaysInMonth);
  // Half-up rounding matching Postgres numeric ROUND
  return ((num * BigInt.two + den) ~/ (den * BigInt.two)).toInt();
}

int calendarDaysForMonth(DateTime month) =>
    DateTime(month.year, month.month + 1, 0).day;

class StaffFinancialSummary {
  const StaffFinancialSummary({
    required this.profileId,
    required this.staffCode,
    required this.fullName,
    required this.role,
    required this.status,
    required this.currentMonthlyRatePaisa,
    required this.totalEarnedPaisa,
    required this.remainingAdvancePaisa,
    required this.payablePaisa,
    this.totalPaidPaisa = 0,
    this.latestPayrollMonth,
    this.designation,
    this.lastSalaryCashPaisa,
    this.lastSalaryGrossPaisa,
    this.lastSalaryRecoveryPaisa,
    this.lastSalaryDate,
    this.lastSalaryChannel,
  });

  final String profileId;
  final String staffCode;
  final String fullName;
  final String role;
  final String? designation;
  final String status;
  final int currentMonthlyRatePaisa;
  final int? lastSalaryCashPaisa;
  final int? lastSalaryGrossPaisa;
  final int? lastSalaryRecoveryPaisa;
  final String? lastSalaryDate;
  final String? lastSalaryChannel;
  final int totalEarnedPaisa;
  final int remainingAdvancePaisa;
  final int payablePaisa;
  final int totalPaidPaisa;
  final String? latestPayrollMonth;

  Money get currentMonthlyRate => Money(currentMonthlyRatePaisa);
  Money get totalEarned => Money(totalEarnedPaisa);
  Money get remainingAdvance => Money(remainingAdvancePaisa);
  Money get payable => Money(payablePaisa);
  Money get totalPaid => Money(totalPaidPaisa);
  Money? get lastSalaryCash =>
      lastSalaryCashPaisa != null ? Money(lastSalaryCashPaisa!) : null;

  factory StaffFinancialSummary.fromJson(Map<String, dynamic> json) {
    return StaffFinancialSummary(
      profileId: json['profile_id'] as String,
      staffCode: json['staff_code'] as String,
      fullName: json['full_name'] as String,
      role: json['role'] as String,
      designation: json['designation'] as String?,
      status: json['status'] as String,
      currentMonthlyRatePaisa:
          (json['current_monthly_rate_paisa'] as num?)?.toInt() ?? 0,
      lastSalaryCashPaisa: (json['last_salary_cash_paisa'] as num?)?.toInt(),
      lastSalaryGrossPaisa: (json['last_salary_gross_paisa'] as num?)?.toInt(),
      lastSalaryRecoveryPaisa:
          (json['last_salary_recovery_paisa'] as num?)?.toInt(),
      lastSalaryDate: json['last_salary_date'] as String?,
      lastSalaryChannel: json['last_salary_channel'] as String?,
      totalEarnedPaisa: (json['total_earned_paisa'] as num?)?.toInt() ?? 0,
      remainingAdvancePaisa:
          (json['remaining_advance_paisa'] as num?)?.toInt() ?? 0,
      payablePaisa: (json['payable_paisa'] as num?)?.toInt() ?? 0,
      totalPaidPaisa: (json['total_paid_paisa'] as num?)?.toInt() ?? 0,
      latestPayrollMonth: json['latest_payroll_month'] as String?,
    );
  }
}

class PayrollAccrualRecord {
  const PayrollAccrualRecord({
    required this.id,
    required this.personId,
    required this.payrollMonth,
    required this.baseRatePaisa,
    required this.calendarDaysInMonth,
    required this.workedDays,
    required this.proratedSalaryPaisa,
    required this.bonusPaisa,
    required this.manualAdjustmentPaisa,
    required this.grossAccruedPaisa,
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
  final String personId;
  final String payrollMonth;
  final int baseRatePaisa;
  final int calendarDaysInMonth;
  final int workedDays;
  final int proratedSalaryPaisa;
  final int bonusPaisa;
  final int manualAdjustmentPaisa;
  final int grossAccruedPaisa;
  final String status;
  final String? notes;
  final String createdByName;
  final String createdByRole;
  final String lastEditedByName;
  final String lastEditedByRole;
  final DateTime lastEditedAt;
  final int version;

  Money get grossAccrued => Money(grossAccruedPaisa);

  factory PayrollAccrualRecord.fromJson(Map<String, dynamic> json) {
    return PayrollAccrualRecord(
      id: json['id'] as String,
      personId: json['person_id'] as String,
      payrollMonth: json['payroll_month'] as String,
      baseRatePaisa: (json['base_rate_paisa'] as num).toInt(),
      calendarDaysInMonth: (json['calendar_days_in_month'] as num).toInt(),
      workedDays: (json['worked_days'] as num).toInt(),
      proratedSalaryPaisa: (json['prorated_salary_paisa'] as num).toInt(),
      bonusPaisa: (json['bonus_paisa'] as num).toInt(),
      manualAdjustmentPaisa: (json['manual_adjustment_paisa'] as num).toInt(),
      grossAccruedPaisa: (json['gross_accrued_paisa'] as num).toInt(),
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

class AdvanceRecord {
  const AdvanceRecord({
    required this.id,
    required this.personId,
    required this.walletId,
    required this.advanceDate,
    required this.amountPaisa,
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
  final String personId;
  final String walletId;
  final String advanceDate;
  final int amountPaisa;
  final String status;
  final String? notes;
  final String createdByName;
  final String createdByRole;
  final String lastEditedByName;
  final String lastEditedByRole;
  final DateTime lastEditedAt;
  final int version;

  Money get amount => Money(amountPaisa);

  factory AdvanceRecord.fromJson(Map<String, dynamic> json) {
    return AdvanceRecord(
      id: json['id'] as String,
      personId: json['person_id'] as String,
      walletId: json['wallet_id'] as String,
      advanceDate: json['advance_date'] as String,
      amountPaisa: (json['amount_paisa'] as num).toInt(),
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

class PayoutRecord {
  const PayoutRecord({
    required this.id,
    required this.payoutNo,
    required this.personId,
    required this.payoutDate,
    required this.payoutKind,
    required this.grossSettledPaisa,
    required this.advanceRecoveredPaisa,
    required this.cashPaidPaisa,
    required this.channel,
    required this.status,
    required this.createdByName,
    required this.createdByRole,
    required this.lastEditedByName,
    required this.lastEditedByRole,
    required this.lastEditedAt,
    required this.version,
    this.walletId,
    this.payslipPath,
    this.notes,
  });

  final String id;
  final String payoutNo;
  final String personId;
  final String? walletId;
  final String payoutDate;
  final String payoutKind;
  final int grossSettledPaisa;
  final int advanceRecoveredPaisa;
  final int cashPaidPaisa;
  final String channel;
  final String? payslipPath;
  final String status;
  final String? notes;
  final String createdByName;
  final String createdByRole;
  final String lastEditedByName;
  final String lastEditedByRole;
  final DateTime lastEditedAt;
  final int version;

  Money get grossSettled => Money(grossSettledPaisa);
  Money get advanceRecovered => Money(advanceRecoveredPaisa);
  Money get cashPaid => Money(cashPaidPaisa);

  factory PayoutRecord.fromJson(Map<String, dynamic> json) {
    return PayoutRecord(
      id: json['id'] as String,
      payoutNo: json['payout_no'] as String,
      personId: json['person_id'] as String,
      walletId: json['wallet_id'] as String?,
      payoutDate: json['payout_date'] as String,
      payoutKind: json['payout_kind'] as String,
      grossSettledPaisa: (json['gross_settled_paisa'] as num).toInt(),
      advanceRecoveredPaisa: (json['advance_recovered_paisa'] as num).toInt(),
      cashPaidPaisa: (json['cash_paid_paisa'] as num).toInt(),
      channel: json['channel'] as String,
      payslipPath: json['payslip_path'] as String?,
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

class PartyEntryRecord {
  const PartyEntryRecord({
    required this.id,
    required this.personId,
    required this.entryDate,
    required this.ledgerBook,
    required this.amountPaisa,
    required this.sourceType,
    required this.sourceId,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final String personId;
  final String entryDate;
  final String ledgerBook;
  final int amountPaisa;
  final String sourceType;
  final String sourceId;
  final String description;
  final DateTime createdAt;

  Money get amount => Money(amountPaisa);

  factory PartyEntryRecord.fromJson(Map<String, dynamic> json) {
    return PartyEntryRecord(
      id: json['id'] as String,
      personId: json['person_id'] as String,
      entryDate: json['entry_date'] as String,
      ledgerBook: json['ledger_book'] as String,
      amountPaisa: (json['amount_paisa'] as num).toInt(),
      sourceType: json['source_type'] as String,
      sourceId: json['source_id'] as String,
      description: json['description'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class OwnerTransactionRecord {
  const OwnerTransactionRecord({
    required this.id,
    required this.txNo,
    required this.txType,
    required this.txDate,
    required this.ownerId,
    required this.amountPaisa,
    required this.status,
    required this.createdByName,
    required this.createdByRole,
    required this.lastEditedByName,
    required this.lastEditedByRole,
    required this.lastEditedAt,
    required this.version,
    this.counterpartyOwnerId,
    this.walletId,
    this.notes,
  });

  final String id;
  final String txNo;
  final String txType;
  final String txDate;
  final String ownerId;
  final String? counterpartyOwnerId;
  final String? walletId;
  final int amountPaisa;
  final String status;
  final String? notes;
  final String createdByName;
  final String createdByRole;
  final String lastEditedByName;
  final String lastEditedByRole;
  final DateTime lastEditedAt;
  final int version;

  Money get amount => Money(amountPaisa);

  factory OwnerTransactionRecord.fromJson(Map<String, dynamic> json) {
    return OwnerTransactionRecord(
      id: json['id'] as String,
      txNo: json['tx_no'] as String,
      txType: json['tx_type'] as String,
      txDate: json['tx_date'] as String,
      ownerId: json['owner_id'] as String,
      counterpartyOwnerId: json['counterparty_owner_id'] as String?,
      walletId: json['wallet_id'] as String?,
      amountPaisa: (json['amount_paisa'] as num).toInt(),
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

class ApprovalItem {
  const ApprovalItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.requestedBy,
    required this.amountPaisa,
    required this.status,
    required this.payloadSnapshot,
    required this.createdAt,
    this.decidedBy,
    this.decidedAt,
    this.decisionNote,
  });

  final String id;
  final String entityType;
  final String entityId;
  final String requestedBy;
  final int amountPaisa;
  final String status;
  final String? decidedBy;
  final DateTime? decidedAt;
  final String? decisionNote;
  final Map<String, dynamic> payloadSnapshot;
  final DateTime createdAt;

  Money get amount => Money(amountPaisa);

  factory ApprovalItem.fromJson(Map<String, dynamic> json) {
    return ApprovalItem(
      id: json['id'] as String,
      entityType: json['entity_type'] as String,
      entityId: json['entity_id'] as String,
      requestedBy: json['requested_by'] as String,
      amountPaisa: (json['amount_paisa'] as num).toInt(),
      status: json['status'] as String,
      decidedBy: json['decided_by'] as String?,
      decidedAt: json['decided_at'] != null
          ? DateTime.parse(json['decided_at'] as String)
          : null,
      decisionNote: json['decision_note'] as String?,
      payloadSnapshot: Map<String, dynamic>.from(
        (json['payload_snapshot'] as Map?) ?? const {},
      ),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class PeriodLockRecord {
  const PeriodLockRecord({
    required this.periodMonth,
    required this.isLocked,
    required this.lockedAt,
    this.lockedBy,
    this.unlockedBy,
    this.unlockedAt,
    this.reason,
  });

  final String periodMonth;
  final bool isLocked;
  final String? lockedBy;
  final DateTime lockedAt;
  final String? unlockedBy;
  final DateTime? unlockedAt;
  final String? reason;

  factory PeriodLockRecord.fromJson(Map<String, dynamic> json) {
    return PeriodLockRecord(
      periodMonth: json['period_month'] as String,
      isLocked: json['is_locked'] as bool,
      lockedBy: json['locked_by'] as String?,
      lockedAt: DateTime.parse(json['locked_at'] as String),
      unlockedBy: json['unlocked_by'] as String?,
      unlockedAt: json['unlocked_at'] != null
          ? DateTime.parse(json['unlocked_at'] as String)
          : null,
      reason: json['reason'] as String?,
    );
  }
}

class AuditLogRecord {
  const AuditLogRecord({
    required this.id,
    required this.actorName,
    required this.actorRole,
    required this.action,
    required this.entityType,
    required this.entityId,
    required this.createdAt,
    this.actorId,
    this.deviceSlot,
    this.reason,
    this.beforeJson,
    this.afterJson,
  });

  final String id;
  final String? actorId;
  final String actorName;
  final String actorRole;
  final String? deviceSlot;
  final String action;
  final String entityType;
  final String entityId;
  final String? reason;
  final Map<String, dynamic>? beforeJson;
  final Map<String, dynamic>? afterJson;
  final DateTime createdAt;

  factory AuditLogRecord.fromJson(Map<String, dynamic> json) {
    return AuditLogRecord(
      id: json['id'] as String,
      actorId: json['actor_id'] as String?,
      actorName: json['actor_name'] as String,
      actorRole: json['actor_role'] as String,
      deviceSlot: json['device_slot'] as String?,
      action: json['action'] as String,
      entityType: json['entity_type'] as String,
      entityId: json['entity_id'] as String,
      reason: json['reason'] as String?,
      beforeJson: json['before_json'] != null
          ? Map<String, dynamic>.from(json['before_json'] as Map)
          : null,
      afterJson: json['after_json'] != null
          ? Map<String, dynamic>.from(json['after_json'] as Map)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class ApprovalThresholdRecord {
  const ApprovalThresholdRecord({
    required this.id,
    required this.entityType,
    required this.thresholdPaisa,
    required this.updatedAt,
  });

  final String id;
  final String entityType;
  final int thresholdPaisa;
  final DateTime updatedAt;

  Money get threshold => Money(thresholdPaisa);

  factory ApprovalThresholdRecord.fromJson(Map<String, dynamic> json) {
    return ApprovalThresholdRecord(
      id: json['id'] as String,
      entityType: json['entity_type'] as String,
      thresholdPaisa: (json['threshold_paisa'] as num).toInt(),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }
}

class ManagerPermissionRecord {
  const ManagerPermissionRecord({
    required this.profileId,
    required this.canCreateJobs,
    required this.canEditOwnJobs,
    required this.canCreateExpenses,
    required this.canEditOwnExpenses,
    required this.canIssuePayouts,
    required this.maxPayoutPaisa,
    this.allowedWalletId,
  });

  final String profileId;
  final bool canCreateJobs;
  final bool canEditOwnJobs;
  final bool canCreateExpenses;
  final bool canEditOwnExpenses;
  final bool canIssuePayouts;
  final int maxPayoutPaisa;
  final String? allowedWalletId;

  Money get maxPayout => Money(maxPayoutPaisa);

  factory ManagerPermissionRecord.fromJson(Map<String, dynamic> json) {
    return ManagerPermissionRecord(
      profileId: json['profile_id'] as String,
      canCreateJobs: json['can_create_jobs'] as bool,
      canEditOwnJobs: json['can_edit_own_jobs'] as bool,
      canCreateExpenses: json['can_create_expenses'] as bool,
      canEditOwnExpenses: json['can_edit_own_expenses'] as bool,
      canIssuePayouts: json['can_issue_payouts'] as bool,
      maxPayoutPaisa: (json['max_payout_paisa'] as num).toInt(),
      allowedWalletId: json['allowed_wallet_id'] as String?,
    );
  }
}
