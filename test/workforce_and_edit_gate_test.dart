import 'package:flutter_test/flutter_test.dart';
import 'package:sks_management/core/money/money.dart';
import 'package:sks_management/features/workforce/domain/workforce_models.dart';

void main() {
  group('Phase 5 Payroll Proration Math (Exact Integer BigInt Rounding)', () {
    test('calendarDaysForMonth handles standard, Feb, and leap-year Feb accurately', () {
      expect(calendarDaysForMonth(DateTime(2026, 2, 1)), 28);
      expect(calendarDaysForMonth(DateTime(2028, 2, 1)), 29);
      expect(calendarDaysForMonth(DateTime(2026, 4, 1)), 30);
      expect(calendarDaysForMonth(DateTime(2026, 12, 1)), 31);
    });

    test('exact half-up proration matches Postgres round((rate * worked) / days)', () {
      // Exact half month in Feb 2026: 14 / 28 * 28,000.00 = 14,000.00
      expect(
        computeProratedSalaryPaisa(
          monthlyRatePaisa: 2800000,
          calendarDaysInMonth: 28,
          workedDays: 14,
        ),
        1400000,
      );

      // Non-divisible 25,000.00 * 17 / 30 = 14,166.6666... -> 1,416,667 paisa
      expect(
        computeProratedSalaryPaisa(
          monthlyRatePaisa: 2500000,
          calendarDaysInMonth: 30,
          workedDays: 17,
        ),
        1416667,
      );

      // Exact half-paisa boundary 100 paisa * 1 / 200 -> 0.5 -> rounds half-up to 1
      expect(
        computeProratedSalaryPaisa(
          monthlyRatePaisa: 100,
          calendarDaysInMonth: 200,
          workedDays: 1,
        ),
        1,
      );

      // Worked days clamped to calendarDaysInMonth and zero stays zero
      expect(
        computeProratedSalaryPaisa(
          monthlyRatePaisa: 1800000,
          calendarDaysInMonth: 30,
          workedDays: 0,
        ),
        0,
      );
      expect(
        computeProratedSalaryPaisa(
          monthlyRatePaisa: 1800000,
          calendarDaysInMonth: 30,
          workedDays: 35,
        ),
        1800000,
      );
    });
  });

  group('Phase 5 Staff Financials, Payout & Approval Models', () {
    test('StaffFinancialSummary parses nullable last salary and formats balances cleanly', () {
      final summary = StaffFinancialSummary.fromJson({
        'profile_id': 'u-1',
        'staff_code': 'STF-001',
        'full_name': 'Kamrul Hasan',
        'role': 'staff',
        'designation': 'Electrician',
        'status': 'active',
        'current_monthly_rate_paisa': 1800000,
        'last_salary_cash_paisa': 500000,
        'last_salary_gross_paisa': 800000,
        'last_salary_recovery_paisa': 300000,
        'last_salary_date': '2026-12-19',
        'last_salary_channel': 'Cash',
        'total_earned_paisa': 1200000,
        'total_paid_paisa': 700000,
        'latest_payroll_month': '2026-12-01',
        'remaining_advance_paisa': 100000,
        'payable_paisa': 400000,
      });

      expect(summary.currentMonthlyRate, const Money(1800000));
      expect(summary.lastSalaryCash, const Money(500000));
      expect(summary.totalPaid, const Money(700000));
      expect(summary.latestPayrollMonth, '2026-12-01');
      expect(summary.payable.format(), '৳4,000.00');
      expect(summary.remainingAdvance.format(), '৳1,000.00');
    });

    test('ApprovalItem and PeriodLockRecord deserialize governance payloads accurately', () {
      final approval = ApprovalItem.fromJson({
        'id': 'app-1',
        'entity_type': 'drawing',
        'entity_id': 'tx-1',
        'requested_by': 'owner-1',
        'amount_paisa': 1500000,
        'status': 'pending',
        'payload_snapshot': {'tx_no': 'DRW-261222-ABCD'},
        'created_at': '2026-12-22T04:00:00Z',
      });
      expect(approval.amount.format(), '৳15,000.00');
      expect(approval.payloadSnapshot['tx_no'], 'DRW-261222-ABCD');

      final lock = PeriodLockRecord.fromJson({
        'period_month': '2026-11-01',
        'is_locked': true,
        'locked_at': '2026-12-01T00:00:00Z',
        'reason': 'November books closed',
      });
      expect(lock.isLocked, isTrue);
      expect(lock.periodMonth, '2026-11-01');
    });
  });
}
