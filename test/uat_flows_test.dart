import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sks_management/core/auth/auth_controller.dart';
import 'package:sks_management/core/auth/auth_models.dart';
import 'package:sks_management/core/money/money.dart';
import 'package:sks_management/core/theme/sks_theme.dart';
import 'package:sks_management/features/ledger/domain/ledger_models.dart';
import 'package:sks_management/features/ledger/presentation/ledger_providers.dart';
import 'package:sks_management/features/ledger/presentation/views/expenses_investments_view.dart';
import 'package:sks_management/features/ledger/presentation/views/owner_overview_view.dart';
import 'package:sks_management/features/ledger/presentation/views/work_income_view.dart';
import 'package:sks_management/features/ledger/presentation/widgets/attribution_chip.dart';
import 'package:sks_management/features/notifications/domain/notification_models.dart';
import 'package:sks_management/features/notifications/presentation/notification_providers.dart';
import 'package:sks_management/features/notifications/presentation/views/notifications_inbox_view.dart';
import 'package:sks_management/features/workforce/domain/workforce_models.dart';
import 'package:sks_management/features/workforce/presentation/views/approvals_and_audit_view.dart';
import 'package:sks_management/features/workforce/presentation/workforce_providers.dart';
import 'package:sks_management/l10n/app_localizations.dart';

class _FakeAuthOwner extends AuthController {
  @override
  SksAuthState build() => AuthAuthenticated(
        profile: const UserProfile(
          id: 'owner-a',
          staffCode: 'OWN-001',
          fullName: 'Lemon Owner',
          role: AppRole.owner,
          email: 'lemon@sks.com',
          status: 'active',
        ),
        session: DeviceSession(
          id: 'sess-1',
          userId: 'owner-a',
          authSessionId: 'auth-sess-1',
          slot: DeviceSlot.desktop,
          deviceFingerprint: 'fp-1',
          isActive: true,
          createdAt: DateTime(2026, 12, 22),
        ),
        aal: 'aal1',
      );
}

void main() {
  test('Mobile APK entrypoint contains zero imports of lib/admin/', () {
    final mobileMain = File('lib/main_mobile.dart').readAsStringSync();
    final mobileRouter = File('lib/core/routing/mobile_router.dart').readAsStringSync();

    expect(mobileMain.contains('/admin/'), isFalse);
    expect(mobileMain.contains('AdminControlCenter'), isFalse);
    expect(mobileRouter.contains('/admin/'), isFalse);
    expect(mobileRouter.contains('AdminControlCenter'), isFalse);
    // Android uses its own premium shell; the web keeps UnifiedMainShell.
    expect(mobileRouter.contains('MobileMainShell'), isTrue);
    expect(mobileRouter.contains('MobileLoginScreen'), isTrue);
    expect(mobileRouter.contains('MobileSplashScreen'), isTrue);
    final webRouter = File('lib/core/routing/web_router.dart').readAsStringSync();
    expect(webRouter.contains('UnifiedMainShell'), isTrue);
    expect(webRouter.contains('LoginScreen'), isTrue);
    expect(webRouter.contains('MobileMainShell'), isFalse);
    expect(webRouter.contains('MobileLoginScreen'), isFalse);
    expect(webRouter.contains('MobileSplashScreen'), isFalse);
  });

  testWidgets('OwnerOverview, WorkIncome, Expenses Matrix, Approvals, and Inbox render cleanly', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final wallets = [
      const WalletBalance(
        walletId: 'w1',
        name: 'Main Cash',
        walletType: 'cash',
        allowNegative: false,
        isActive: true,
        balancePaisa: 5000000,
      ),
    ];

    final owners = [
      const OwnerPosition(
        ownerId: 'owner-a',
        staffCode: 'OWN-001',
        fullName: 'Lemon Owner',
        status: 'active',
        currentBasisPoints: 5000,
        partnerPositionQPaisa: 500000,
        companyAccountBPaisa: 250000,
        netBalancePaisa: 750000,
        capitalInvestedPaisa: 500000,
        totalProfitCreditedPaisa: 250000,
        totalDrawingsPaisa: 0,
      ),
      const OwnerPosition(
        ownerId: 'owner-b',
        staffCode: 'OWN-002',
        fullName: 'Karim Owner',
        status: 'active',
        currentBasisPoints: 5000,
        partnerPositionQPaisa: -500000,
        companyAccountBPaisa: 250000,
        netBalancePaisa: -250000,
        capitalInvestedPaisa: 0,
        totalProfitCreditedPaisa: 250000,
        totalDrawingsPaisa: 0,
      ),
    ];

    final jobs = [
      JobProfitSummary(
        jobId: 'j1',
        jobCode: 'JOB-2612-0001',
        title: 'Gulshan Electrical Retrofit',
        workDate: '2026-12-20',
        status: 'partially_paid',
        isLocked: false,
        agreedRevenuePaisa: 1000000,
        collectedPaisa: 700000,
        writtenOffPaisa: 0,
        clientCreditPaisa: 0,
        duePaisa: 300000,
        approvedExpensesPaisa: 400000,
        approvedJobBillsPaisa: 100000,
        totalCostEPaisa: 500000,
        netProfitPPaisa: 500000,
        alreadyAllocatedPaisa: 0,
        allocatableNowPaisa: 200000,
        overAllocated: false,
        createdByName: 'Rafiq Manager',
        createdByRole: 'manager',
        lastEditedByName: 'Lemon Owner',
        lastEditedByRole: 'owner',
        lastEditedAt: DateTime(2026, 12, 21),
        version: 2,
      ),
    ];

    final approvals = [
      ApprovalItem(
        id: 'app-self',
        entityType: 'drawing',
        entityId: 'tx-1',
        requestedBy: 'owner-a', // Same user as logged in!
        amountPaisa: 500000,
        status: 'pending',
        payloadSnapshot: const {'tx_no': 'DRW-SELF'},
        createdAt: DateTime(2026, 12, 22),
      ),
      ApprovalItem(
        id: 'app-other',
        entityType: 'expense',
        entityId: 'exp-1',
        requestedBy: 'mgr-1',
        amountPaisa: 1200000,
        status: 'pending',
        payloadSnapshot: const {'voucher_no': 'EXP-12K'},
        createdAt: DateTime(2026, 12, 22),
      ),
    ];

    final notifications = [
      AppNotification(
        id: 'n1',
        recipientId: 'owner-a',
        category: 'payout_received',
        titleEn: 'Salary / Payout Received',
        titleBn: 'বেতন সম্পন্ন',
        bodyEn: 'Payout PAY-001 processed',
        bodyBn: 'PAY-001 সম্পন্ন',
        metadata: const {'cash_paid_paisa': 500000, 'channel': 'Cash'},
        createdAt: DateTime(2026, 12, 22),
      ),
    ];

    Widget host(Widget child) => ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_FakeAuthOwner.new),
            walletsProvider.overrideWith((_) async => wallets),
            companyPnlProvider.overrideWith(
              (_) async => const CompanyPnlSummary(
                totalJobProfitPaisa: 500000,
                nonJobOperatingExpensesPaisa: 0,
                nonJobPayrollPaisa: 0,
                netCompanyProfitPaisa: 500000,
                totalWalletCashPaisa: 5000000,
                unpaidStaffPayablesPaisa: 0,
                undrawnOwnerObligationsPaisa: 500000,
                companyFreeCashPaisa: 4500000,
              ),
            ),
            ownerPositionsProvider.overrideWith((_) async => owners),
            receivableAgingProvider.overrideWith((_) async => const []),
            expensesProvider.overrideWith((_) async => const []),
            expenseSectorsProvider.overrideWith((_) async => const []),
            jobsProvider.overrideWith((_) async => jobs),
            directoryProfilesProvider.overrideWith((_, _) async => const []),
            jobBillsProvider.overrideWith((_, _) async => const []),
            approvalsProvider.overrideWith((_) async => approvals),
            periodLocksProvider.overrideWith((_) async => const []),
            auditLogsProvider.overrideWith((_) async => const []),
            approvalThresholdsProvider.overrideWith((_) async => const []),
            managerPermissionsProvider.overrideWith((_) async => const []),
            notificationsProvider.overrideWith((_) async => notifications),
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

    // 1. Overview renders 3D wallet + Q + পাওনা / − দেনা explicit tags
    await tester.pumpWidget(host(OwnerOverviewView(onNavigate: (_, {jobId}) {})));
    await tester.pumpAndSettle();
    expect(find.text('MAIN CASH'), findsOneWidget);
    expect(find.text('Q + পাওনা'), findsOneWidget);
    expect(find.text('Q − দেনা'), findsOneWidget);

    // 2. Work Income shows job equations & Edit Job lock-open button
    await tester.pumpWidget(host(const WorkIncomeView(isManager: false)));
    await tester.pumpAndSettle();
    expect(find.text('Edit Job'), findsOneWidget);
    expect(find.text('Allocate Profit'), findsOneWidget);

    // 3. Partner Matrix renders minimum settlement suggestion
    await tester.pumpWidget(host(const ExpensesInvestmentsView(isManager: false)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Partner Investment Split & Settlement'));
    await tester.pumpAndSettle();
    expect(find.text('Karim Owner  ->  Lemon Owner'), findsOneWidget);

    // 4. Approval Queue disables self-approval while allowing non-self approval
    await tester.pumpWidget(
      host(
        const ApprovalsAndAuditView(
          currentUserId: 'owner-a',
          isSuperAdmin: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Self-approval forbidden: a co-owner or Super Admin must decide this request.'),
      findsOneWidget,
    );
    expect(find.text('Approve'), findsOneWidget);

    // 5. Notification inbox renders unread count and PDF Payslip action
    await tester.pumpWidget(
      host(
        const NotificationsInboxView(
          canScanOverdue: true,
          canDispatch: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unread (1)'), findsOneWidget);
    expect(find.text('PDF Payslip'), findsOneWidget);
  });

  test('AttributionChip helper formats roles cleanly', () {
    expect(formatRoleShort('owner'), 'Owner');
    expect(formatRoleShort('manager'), 'Manager');
    expect(formatRoleShort('staff'), 'Staff');
    expect(formatRoleShort('super_admin'), 'Super Admin');
    expect(const Money(500000).format(showPlusSign: true), '+৳5,000.00');
  });
}
