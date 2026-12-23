import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:sks_management/core/auth/auth_controller.dart';
import 'package:sks_management/core/auth/auth_models.dart';
import 'package:sks_management/core/theme/sks_theme.dart';
import 'package:sks_management/features/unified_ledger/domain/unified_models.dart';
import 'package:sks_management/features/unified_ledger/presentation/unified_providers.dart';
import 'package:sks_management/l10n/app_localizations.dart';
import 'package:sks_management/portals/unified/unified_shell.dart';

final _testAuth = AuthAuthenticated(
  profile: const UserProfile(
    id: 'op-1',
    staffCode: 'ADM-001',
    fullName: 'SKS Operator',
    role: AppRole.superAdmin,
    email: 'admin@sksmedia.com',
    status: 'active',
  ),
  session: DeviceSession(
    id: 'sess-1',
    userId: 'op-1',
    authSessionId: 'auth-1',
    slot: DeviceSlot.desktop,
    deviceFingerprint: 'fp-1',
    isActive: true,
    createdAt: DateTime(2026, 12, 23),
  ),
  aal: 'aal1',
);

class _FakeOperatorAuth extends AuthController {
  @override
  SksAuthState build() => _testAuth;
}

void main() {
  testWidgets(
    'UnifiedMainShell renders exact 6 modules, Dashboard Invest/Profit Merge, Empty Owners & Staff, Works, and Bills/Expenses',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const dashboardData = CompanyBoxDashboard(
        totalCashInPaisa: 1000000,
        totalCashOutPaisa: 1000000,
        companyCashBalancePaisa: 0,
        worksCount: 1,
        totalWorksContractPaisa: 2000000,
        totalWorkExpensePaisa: 500000,
        totalWorkCollectedPaisa: 0,
        clientDueTotalPaisa: 2000000,
        totalWorkProfitPaisa: 1500000,
        staffPendingTotalPaisa: 0,
        staffAdvanceOwedPaisa: 0,
        totalBillsPaisa: 400000,
        totalCompanyExpensesPaisa: 600000,
        unpaidBillsTotalPaisa: 400000,
        totalPayableDuePaisa: 400000,
        totalStaffPaidPaisa: 0,
        totalCompanyInvestPaisa: 1000000,
        totalAllInvestPaisa: 1500000,
        mergedNetProfitPaisa: 500000,
        income7dPaisa: 0,
        expense7dPaisa: 500000,
        deposit7dPaisa: 1000000,
        income30dPaisa: 0,
        expense30dPaisa: 500000,
        deposit30dPaisa: 1000000,
      );

      final works = [
        const WorkLedgerSummary(
          id: 'w-1',
          workCode: 'WRK-261223-ABCD',
          title: 'Gulshan Electrical Contract',
          clientName: 'Rahim Corp',
          contractAmountPaisa: 2000000,
          openingDuePaisa: 0,
          workDate: '2026-12-23',
          status: 'active',
          totalExpensePaisa: 500000,
          collectedPaisa: 0,
          previousDuePaisa: 0,
          clientDuePaisa: 2000000,
          netProfitPaisa: 1500000,
        ),
      ];

      final bills = [
        const BillExpenseRecord(
          id: 'b-1',
          sector: 'bill',
          category: 'Electricity / Current Bill',
          title: 'Dec DESCO Bill',
          amountPaisa: 400000,
          txDate: '2026-12-23',
          isPaid: false,
          paymentSource: 'unpaid',
        ),
        const BillExpenseRecord(
          id: 'b-2',
          sector: 'expense',
          category: 'Office Table / Furniture',
          title: 'Office Monitor & Desk',
          amountPaisa: 600000,
          txDate: '2026-12-23',
          isPaid: true,
          paymentSource: 'company_box',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_FakeOperatorAuth.new),
            unifiedRealtimeCoordinatorProvider.overrideWith((_) {}),
            companyBoxProvider.overrideWith((_) async => dashboardData),
            dailyCashflowProvider.overrideWith(
              (_) async => const [
                DailyCashflowPoint(
                  dayDate: '2026-12-23',
                  incomePaisa: 1500000,
                  expensePaisa: 500000,
                  depositPaisa: 1000000,
                ),
              ],
            ),
            ownerSummariesProvider.overrideWith((_) async => const []),
            staffSummariesProvider.overrideWith((_, _) async => const []),
            worksSummariesProvider.overrideWith((_) async => works),
            workTxnsProvider.overrideWith((_, _) async => const []),
            billsExpensesProvider.overrideWith((_) async => bills),
          ],
          child: MaterialApp(
            theme: SksTheme.light(),
            locale: const Locale('en'),
            supportedLocales: const [Locale('en'), Locale('bn')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: UnifiedMainShell(auth: _testAuth),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Exact 6 left sidebar modules
      expect(find.text('Dashboard'), findsNWidgets(2));
      expect(find.text('Owner'), findsOneWidget);
      expect(find.text('Manager'), findsOneWidget);
      expect(find.text('Staff'), findsOneWidget);
      expect(find.text("Work's"), findsOneWidget);
      expect(find.text('Bill & Expenses'), findsOneWidget);

      // Dashboard Cash Box = ৳0.00 & Invest (10k) vs Profit (15k) => Merge (+5k)
      expect(find.text('৳0.00'), findsWidgets);
      expect(find.text('+৳5,000.00'), findsNWidgets(2));
      expect(find.text('7 Days'), findsOneWidget);
      expect(find.text('1 Month'), findsOneWidget);

      // Empty Owner page with Add Owner
      await tester.tap(find.text('Owner'));
      await tester.pumpAndSettle();
      expect(find.text('OVERALL OWNERS BALANCE (0)'), findsOneWidget);
      expect(find.text('No Owners Added Yet'), findsOneWidget);
      expect(find.text('Add First Owner'), findsOneWidget);

      // Empty Manager & Staff pages with Sync 1st-of-Month
      await tester.tap(find.text('Manager'));
      await tester.pumpAndSettle();
      expect(find.text('No Managers Added Yet'), findsOneWidget);
      expect(find.text('Sync 1st-of-Month'), findsOneWidget);

      await tester.tap(find.text('Staff'));
      await tester.pumpAndSettle();
      expect(find.text('No Staff Added Yet'), findsOneWidget);

      // Work's contract 20k - 5k = +15k Auto Profit
      await tester.tap(find.text("Work's"));
      await tester.pumpAndSettle();
      expect(find.text('Gulshan Electrical Contract'), findsOneWidget);
      expect(find.text('+৳15,000.00'), findsNWidgets(2));

      // Bill & Expenses 2 distinct sectors
      await tester.tap(find.text('Bill & Expenses'));
      await tester.pumpAndSettle();
      expect(find.text('Dec DESCO Bill'), findsOneWidget);
      expect(find.text('Office Monitor & Desk'), findsOneWidget);
      expect(find.text('Mark Paid'), findsOneWidget);
    },
  );
}
