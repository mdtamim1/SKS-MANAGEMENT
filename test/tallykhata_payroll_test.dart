import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sks_management/core/auth/auth_controller.dart';
import 'package:sks_management/core/auth/auth_models.dart';
import 'package:sks_management/core/theme/sks_theme.dart';
import 'package:sks_management/features/ledger/domain/ledger_models.dart';
import 'package:sks_management/features/ledger/presentation/ledger_providers.dart';
import 'package:sks_management/features/ledger/presentation/views/work_income_view.dart';
import 'package:sks_management/features/workforce/domain/workforce_models.dart';
import 'package:sks_management/features/workforce/presentation/views/payroll_and_drawings_view.dart';
import 'package:sks_management/features/workforce/presentation/workforce_providers.dart';
import 'package:sks_management/l10n/app_localizations.dart';

class _FakeManagerAuth extends AuthController {
  @override
  SksAuthState build() => AuthAuthenticated(
        profile: const UserProfile(
          id: 'mgr-1',
          staffCode: 'MGR-001',
          fullName: 'Lemon Manager',
          role: AppRole.manager,
          email: 'mgr@sks.test',
          status: 'active',
        ),
        session: DeviceSession(
          id: 'sess-1',
          userId: 'mgr-1',
          authSessionId: 'auth-1',
          slot: DeviceSlot.desktop,
          deviceFingerprint: 'fp-1',
          isActive: true,
          createdAt: DateTime(2026, 12, 1),
        ),
        aal: 'aal1',
      );
}

void main() {
  testWidgets(
    'WorkIncomeView renders TallyKhata Work Bites & PayrollAndDrawingsView enables joint Manager salary controls',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final jobs = [
        JobProfitSummary(
          jobId: 'job-1',
          jobCode: 'JOB-101',
          title: 'Mirpur Office Renovation',
          workDate: '2026-12-10',
          status: 'partially_paid',
          isLocked: false,
          agreedRevenuePaisa: 5000000,
          collectedPaisa: 3000000,
          writtenOffPaisa: 0,
          clientCreditPaisa: 0,
          duePaisa: 2000000,
          approvedExpensesPaisa: 1800000,
          approvedJobBillsPaisa: 200000,
          totalCostEPaisa: 2000000,
          netProfitPPaisa: 3000000,
          alreadyAllocatedPaisa: 0,
          allocatableNowPaisa: 1000000,
          overAllocated: false,
          createdByName: 'Lemon Manager',
          createdByRole: 'manager',
          lastEditedByName: 'Lemon Manager',
          lastEditedByRole: 'manager',
          lastEditedAt: DateTime(2026, 12, 10),
          version: 1,
        ),
      ];

      final staff = [
        StaffFinancialSummary.fromJson({
          'profile_id': 'stf-1',
          'staff_code': 'STF-001',
          'full_name': 'Kamrul Technician',
          'role': 'staff',
          'designation': 'Technician',
          'status': 'active',
          'current_monthly_rate_paisa': 1500000,
          'last_salary_cash_paisa': 500000,
          'last_salary_gross_paisa': 500000,
          'last_salary_recovery_paisa': 0,
          'last_salary_date': '2026-11-30',
          'last_salary_channel': 'Cash',
          'total_earned_paisa': 2000000,
          'total_paid_paisa': 500000,
          'latest_payroll_month': '2026-12-01',
          'remaining_advance_paisa': 0,
          'payable_paisa': 1500000,
        }),
      ];

      Widget host(Widget child) => ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeManagerAuth.new),
              jobsProvider.overrideWith((_) async => jobs),
              companyPnlProvider.overrideWith(
                (_) async => const CompanyPnlSummary(
                  totalJobProfitPaisa: 3000000,
                  nonJobOperatingExpensesPaisa: 0,
                  nonJobPayrollPaisa: 0,
                  netCompanyProfitPaisa: 3000000,
                  totalWalletCashPaisa: 4000000,
                  unpaidStaffPayablesPaisa: 1500000,
                  undrawnOwnerObligationsPaisa: 0,
                  companyFreeCashPaisa: 2500000,
                ),
              ),
              walletsProvider.overrideWith(
                (_) async => const [
                  WalletBalance(
                    walletId: 'w-1',
                    name: 'Main Cash',
                    walletType: 'cash',
                    allowNegative: false,
                    isActive: true,
                    balancePaisa: 4000000,
                  ),
                ],
              ),
              receivableAgingProvider.overrideWith((_) async => const []),
              expensesProvider.overrideWith((_) async => const []),
              expenseSectorsProvider.overrideWith((_) async => const []),
              ownerPositionsProvider.overrideWith((_) async => const []),
              directoryProfilesProvider.overrideWith((_, _) async => const []),
              jobBillsProvider.overrideWith((_, _) async => const []),
              staffFinancialsProvider.overrideWith((_) async => staff),
              payoutsProvider.overrideWith((_, _) async => const []),
              advancesProvider.overrideWith((_, _) async => const []),
              ownerTransactionsProvider.overrideWith((_) async => const []),
            ],
            child: MaterialApp(
              theme: SksTheme.light(),
              locale: const Locale('en'),
              supportedLocales: const [Locale('en'), Locale('bn')],
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              home: Scaffold(body: child),
            ),
          );

      await tester.pumpWidget(host(const WorkIncomeView(isManager: true)));
      await tester.pumpAndSettle();

      expect(find.text('Mirpur Office Renovation'), findsOneWidget);
      expect(find.text('+ Invest'), findsOneWidget);
      expect(find.text('+ Collect'), findsOneWidget);
      expect(find.text('+ Bill'), findsOneWidget);
      expect(find.text('Auto Profit (P = R − E) • 60.0%'), findsOneWidget);
      expect(find.text('PENDING SALARIES'), findsOneWidget);

      await tester.pumpWidget(
        host(
          const PayrollAndDrawingsView(
            currentUserId: 'mgr-1',
            isManager: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Run Monthly Payroll'), findsOneWidget);
      expect(find.text('Sync 1st-of-Month'), findsOneWidget);
      expect(find.text('Notify Managers'), findsOneWidget);
      expect(find.text('TOTAL SALARIES PAID'), findsOneWidget);
      expect(find.text('Set Rate'), findsOneWidget);
      expect(find.text('Pay Now'), findsNWidgets(2));
    },
  );
}
