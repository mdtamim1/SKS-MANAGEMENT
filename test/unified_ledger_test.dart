import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:sks_management/core/auth/auth_controller.dart';
import 'package:sks_management/core/auth/auth_models.dart';
import 'package:sks_management/core/theme/sks_theme.dart';
import 'package:sks_management/core/theme/sks_tokens.dart';
import 'package:sks_management/features/unified_ledger/data/monthly_audit_pdf_service.dart';
import 'package:sks_management/features/unified_ledger/domain/unified_models.dart';
import 'package:sks_management/features/unified_ledger/presentation/unified_providers.dart';
import 'package:sks_management/features/unified_ledger/presentation/widgets/unified_dialogs.dart';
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
  aal: 'aal2',
);

class _FakeOperatorAuth extends AuthController {
  @override
  SksAuthState build() => _testAuth;
}

class _FakeGuestAuth extends AuthController {
  @override
  SksAuthState build() => const AuthGuest();
}

const _sampleDashboard = CompanyBoxDashboard(
  totalCashInPaisa: 1000000,
  totalCashOutPaisa: 200000,
  companyCashBalancePaisa: 800000,
  worksCount: 2,
  totalWorksContractPaisa: 3000000,
  totalWorkExpensePaisa: 500000,
  totalWorkCollectedPaisa: 1000000,
  clientDueTotalPaisa: 2000000,
  totalWorkProfitPaisa: 2500000,
  staffPendingTotalPaisa: 500000,
  staffAdvanceOwedPaisa: 0,
  totalBillsPaisa: 400000,
  totalCompanyExpensesPaisa: 600000,
  unpaidBillsTotalPaisa: 400000,
  totalPayableDuePaisa: 900000,
  totalStaffPaidPaisa: 0,
  totalCompanyInvestPaisa: 1000000,
  totalAllInvestPaisa: 1500000,
  mergedNetProfitPaisa: 1500000,
  income7dPaisa: 1000000,
  expense7dPaisa: 500000,
  deposit7dPaisa: 0,
  income30dPaisa: 1000000,
  expense30dPaisa: 500000,
  deposit30dPaisa: 0,
  income1yPaisa: 3000000,
  expense1yPaisa: 1500000,
);

const _sampleOwners = [
  OwnerLedgerSummary(
    id: 'o-1',
    name: 'Tamim',
    phone: '01754468484',
    address: 'Banani, Dhaka',
    openingBalancePaisa: 0,
    isActive: true,
    totalDepositedPaisa: 2000000,
    totalWithdrawnPaisa: 100000,
    totalCompanyWithdrawnPaisa: 200000,
    totalOwnerBalWithdrawnPaisa: 100000,
    totalLifetimeWithdrawnPaisa: 300000,
    totalDirectSpendPaisa: 50000,
    previousNetPaisa: 0,
    currentBalancePaisa: 1900000,
  ),
  OwnerLedgerSummary(
    id: 'o-2',
    name: 'Lemon',
    openingBalancePaisa: 0,
    isActive: true,
    totalDepositedPaisa: 500000,
    totalWithdrawnPaisa: 0,
    previousNetPaisa: 0,
    currentBalancePaisa: 500000,
  ),
];

const _sampleStaff = [
  StaffLedgerSummary(
    id: 's-1',
    roleType: 'staff',
    fullName: 'md lemon',
    phone: '01811223344',
    designation: 'Editor',
    address: 'Mirpur-10, Dhaka',
    monthlySalaryPaisa: 1000000,
    joinDate: '2026-12-01',
    isActive: true,
    totalAccruedPaisa: 1000000,
    totalPreviousDuePaisa: 0,
    totalAdvanceTakenPaisa: 0,
    totalPaidPaisa: 500000,
    pendingBalancePaisa: 500000,
    lastPaidDate: '2026-12-15',
  ),
];

const _sampleWorks = [
  WorkLedgerSummary(
    id: 'w-1',
    workCode: 'WRK-261223-ACTIVE',
    title: 'Active Interior Job',
    clientName: 'Rahim Corp',
    clientPhone: '01711000111',
    clientAddress: 'Gulshan-2, Dhaka',
    contractAmountPaisa: 2000000,
    openingDuePaisa: 0,
    workDate: '2026-12-23',
    status: 'active',
    totalExpensePaisa: 500000,
    collectedPaisa: 1000000,
    previousDuePaisa: 0,
    clientDuePaisa: 1000000,
    netProfitPaisa: 1500000,
  ),
  WorkLedgerSummary(
    id: 'w-2',
    workCode: 'WRK-261220-DONE',
    title: 'Completed Video Edit',
    clientName: 'Nadia Studio',
    contractAmountPaisa: 1000000,
    openingDuePaisa: 0,
    workDate: '2026-12-20',
    status: 'completed',
    totalExpensePaisa: 0,
    collectedPaisa: 0,
    previousDuePaisa: 0,
    clientDuePaisa: 1000000,
    netProfitPaisa: 1000000,
  ),
];

const _sampleBills = [
  BillExpenseRecord(
    id: 'b-1',
    sector: 'bill',
    category: 'Electricity / Current Bill',
    title: 'Dec DESCO Bill',
    amountPaisa: 400000,
    txDate: '2026-12-23',
    isPaid: false,
    paymentSource: 'unpaid',
  ),
  BillExpenseRecord(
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

const _sampleAudit = MonthlyAuditReport(
  month: '2026-12-01',
  monthLabel: 'December 2026',
  periodStart: '2026-12-01',
  periodEnd: '2026-12-31',
  isMonthClosed: false,
  generatedAt: '2026-12-23 17:15',
  cashBox: AuditCashBox(
    openingBalancePaisa: 0,
    cashInPaisa: 1000000,
    cashOutPaisa: 200000,
    closingBalancePaisa: 800000,
    workExpBoxPaisa: 200000,
    staffPaidBoxPaisa: 0,
    billsPaidBoxPaisa: 0,
    ownerDrawBoxPaisa: 0,
  ),
  profitMerge: AuditProfitMerge(
    worksContractPaisa: 3000000,
    worksCostPaisa: 500000,
    worksCollectedPaisa: 1000000,
    worksProfitPaisa: 2500000,
    clientDuePaisa: 2000000,
    billsTotalPaisa: 400000,
    expensesTotalPaisa: 600000,
    unpaidBillsPaisa: 400000,
    salariesAccruedPaisa: 1000000,
    salariesPaidPaisa: 500000,
    pendingSalariesPaisa: 500000,
    companyInvestTotalPaisa: 1500000,
    mergedNetProfitPaisa: 1000000,
  ),
  works: [
    AuditWorkItem(
      workCode: 'WRK-261223-ACTIVE',
      title: 'Active Interior Job',
      clientName: 'Rahim Corp',
      workDate: '2026-12-23',
      status: 'active',
      contractAmountPaisa: 2000000,
      expensePaisa: 500000,
      collectedPaisa: 1000000,
      clientDuePaisa: 1000000,
      netProfitPaisa: 1500000,
    ),
  ],
  workforce: [
    AuditWorkforceItem(
      roleType: 'staff',
      fullName: 'md lemon',
      monthlySalaryPaisa: 1000000,
      accruedInMonthPaisa: 1000000,
      paidInMonthPaisa: 500000,
      pendingEndPaisa: 500000,
    ),
  ],
  billsExpenses: [
    AuditBillItem(
      sector: 'bill',
      category: 'Electricity / Current Bill',
      title: 'Dec DESCO Bill',
      amountPaisa: 400000,
      txDate: '2026-12-23',
      isPaid: false,
      paymentSource: 'unpaid',
    ),
  ],
  owners: [
    AuditOwnerItem(
      name: 'Tamim',
      depositMonthPaisa: 2000000,
      ownerWithdrawMonthPaisa: 0,
      boxWithdrawMonthPaisa: 0,
      directSpendMonthPaisa: 0,
      transferInMonthPaisa: 0,
      transferOutMonthPaisa: 0,
      currentBalancePaisa: 2000000,
    ),
  ],
);

Widget _buildShellApp({ThemeData? theme, bool guest = false}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
        guest ? _FakeGuestAuth.new : _FakeOperatorAuth.new,
      ),
      unifiedRealtimeCoordinatorProvider.overrideWith((_) {}),
      companyBoxProvider.overrideWith((_) async => _sampleDashboard),
      dailyCashflowProvider.overrideWith(
        (_) async => const [
          DailyCashflowPoint(
            dayDate: '2026-12-23',
            incomePaisa: 1000000,
            expensePaisa: 500000,
            depositPaisa: 0,
          ),
        ],
      ),
      yearlyCashflowProvider.overrideWith(
        (_) async => const [
          YearlyCashflowPoint(
            monthDate: '2026-12-01',
            monthLabel: 'Dec 26',
            incomePaisa: 3000000,
            expensePaisa: 1500000,
          ),
        ],
      ),
      ownerSummariesProvider.overrideWith((_) async => _sampleOwners),
      ownerTxnsProvider.overrideWith(
        (_, id) async => [
          OwnerTxn(
            id: 'ot-1',
            ownerId: id,
            txType: 'deposit',
            amountPaisa: 2000000,
            txDate: '2026-12-23',
            title: 'Owner Capital Deposit',
          ),
        ],
      ),
      staffSummariesProvider.overrideWith(
        (_, role) async => role == 'staff' ? _sampleStaff : const [],
      ),
      staffTxnsProvider.overrideWith((_, _) async => const []),
      worksSummariesProvider.overrideWith((_) async => _sampleWorks),
      workTxnsProvider.overrideWith((_, _) async => const []),
      billsExpensesProvider.overrideWith((_) async => _sampleBills),
      monthlyAuditProvider.overrideWith((_) async => _sampleAudit),
    ],
    child: MaterialApp(
      theme: theme ?? SksTheme.light(),
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('bn')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: UnifiedMainShell(auth: guest ? null : _testAuth),
    ),
  );
}

void main() {
  test('computeEqualOwnerSplits distributes remainder paisa accurately', () {
    const owners3 = [
      OwnerLedgerSummary(
        id: '1',
        name: 'A',
        openingBalancePaisa: 0,
        isActive: true,
        totalDepositedPaisa: 0,
        totalWithdrawnPaisa: 0,
        previousNetPaisa: 0,
        currentBalancePaisa: 100000,
      ),
      OwnerLedgerSummary(
        id: '2',
        name: 'B',
        openingBalancePaisa: 0,
        isActive: true,
        totalDepositedPaisa: 0,
        totalWithdrawnPaisa: 0,
        previousNetPaisa: 0,
        currentBalancePaisa: 100000,
      ),
      OwnerLedgerSummary(
        id: '3',
        name: 'C',
        openingBalancePaisa: 0,
        isActive: true,
        totalDepositedPaisa: 0,
        totalWithdrawnPaisa: 0,
        previousNetPaisa: 0,
        currentBalancePaisa: 100000,
      ),
    ];
    final splits = computeEqualOwnerSplits(10000, owners3);
    expect(splits.length, 3);
    expect(splits.fold<int>(0, (s, x) => s + x.amountPaisa), 10000);
    expect(splits[0].amountPaisa, 3334);
    expect(splits[1].amountPaisa, 3333);
    expect(splits[2].amountPaisa, 3333);
  });

  test('MonthlyAuditPdfService generates full-color multi-page PDF bytes', () async {
    final pdfBytes = await MonthlyAuditPdfService().buildAuditPdf(_sampleAudit);
    expect(pdfBytes.length, greaterThan(1000));
    expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
  });

  testWidgets(
    'ERP v2 renders 7 modules, clean Dashboard without buttons + Yearly, Owner Transfer & Withdraw Source, Completed Work lock, TOTP Delete & Monthly Audit',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildShellApp());
      await tester.pumpAndSettle();

      // 7 sidebar modules including Monthly Audit below Bill & Expenses
      expect(find.text('Dashboard'), findsNWidgets(2));
      expect(find.text('Owner'), findsOneWidget);
      expect(find.text('Manager'), findsOneWidget);
      expect(find.text('Staff'), findsOneWidget);
      expect(find.text("Work's"), findsOneWidget);
      expect(find.text('Bill & Expenses'), findsOneWidget);
      expect(find.text('Monthly Audit'), findsOneWidget);

      // #7: Removed New Work and Bill / Expense buttons from Company Capital Box
      expect(find.text('New Work'), findsNothing);
      expect(find.text('Bill / Expense'), findsNothing);

      // Company Capital Box label white & balance green
      final capHeader = tester.widget<Text>(
        find.text('COMPANY CAPITAL BOX (STOCK CASH)'),
      );
      expect(capHeader.style?.color, const Color(0xFFFFFFFF));
      final capBalance = tester.widget<Text>(
        find.text(_sampleDashboard.companyCash.format()),
      );
      expect(capBalance.style?.color, SksColors.positiveDark);

      // #9: Yearly analytics option works cleanly
      expect(find.text('7 Days'), findsOneWidget);
      expect(find.text('1 Month'), findsOneWidget);
      expect(find.text('Yearly'), findsOneWidget);
      await tester.tap(find.text('Yearly'));
      await tester.pumpAndSettle();
      expect(find.text('INCOME & EXPENSE ANALYTICS (YEARLY (12 MONTHS))'),
          findsOneWidget);

      // #3, #4, #2, #8 on Owner tab + Owner Floating Profile Dropdown + Owner Address + TOTP Delete
      await tester.tap(find.text('Owner'));
      await tester.pumpAndSettle();
      expect(find.text('OVERALL OWNERS BALANCE (2)'), findsOneWidget);
      expect(find.text('Transfer'), findsOneWidget);

      await tester.tap(find.text('Tamim').first);
      await tester.pumpAndSettle();
      expect(find.text('OWNER PROFILE DETAILS'), findsOneWidget);
      expect(find.text('LIFETIME GIVEN (DEPOSITED)'), findsNWidgets(2));
      expect(find.text('LIFETIME TAKEN (WITHDRAWN)'), findsNWidgets(2));
      expect(find.text('Banani, Dhaka'), findsOneWidget);
      expect(find.textContaining('Banani, Dhaka'), findsNWidgets(2));
      await tester.tap(find.text('Delete (2FA)'));
      await tester.pumpAndSettle();
      expect(find.text('Google Authenticator Required'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add Owner'));
      await tester.pumpAndSettle();
      expect(find.text('Owner Address (Optional)'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Tapping Transfer opens Owner-to-Owner Transfer dialog with Google Authenticator gate
      await tester.tap(find.text('Transfer'));
      await tester.pumpAndSettle();
      expect(find.text('Owner-to-Owner Transfer / Borrow'), findsOneWidget);
      expect(find.text('To Owner (Recipient) *'), findsOneWidget);
      expect(find.byKey(const Key('settlement_totp_field')), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer Amount (৳) *'),
        '100',
      );
      await tester.tap(find.text('Verify & Confirm Transfer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a valid 6-digit Google Authenticator code.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Tapping Withdraw opens Withdraw From Balance selector + Authenticator gate
      await tester.tap(find.text('− Withdraw'));
      await tester.pumpAndSettle();
      expect(find.text('Withdraw From Balance *'), findsOneWidget);
      expect(find.byKey(const Key('settlement_totp_field')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // #8: Tapping history delete opens Google Authenticator prompt
      await tester.tap(find.byIcon(Icons.delete_outline).first);
      await tester.pumpAndSettle();
      expect(find.text('Google Authenticator Required'), findsOneWidget);
      expect(find.text('Verify & Delete'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // #1: Staff Pay Salary -> Owner Split UI + Floating Profile Dropdown + Address + Delete/Deactivate
      await tester.tap(find.text('Staff'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('md lemon • Editor'));
      await tester.pumpAndSettle();
      expect(find.text('STAFF PROFILE DETAILS'), findsOneWidget);
      expect(find.text('Mirpur-10, Dhaka'), findsOneWidget);
      expect(find.text('Deactivate'), findsNWidgets(2));
      await tester.tap(find.text('Delete (2FA)'));
      await tester.pumpAndSettle();
      expect(find.text('Google Authenticator Required'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add Staff'));
      await tester.pumpAndSettle();
      expect(find.text('Staff Address (Optional)'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pay Salary').first);
      await tester.pumpAndSettle();
      expect(find.text('Pay From'), findsOneWidget);
      expect(find.byKey(const Key('settlement_totp_field')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // #5 & #6: Active work allows Edit Contract, Completed work is locked, Client Info & Address visible, Work TOTP delete available
      await tester.tap(find.text("Work's"));
      await tester.pumpAndSettle();
      expect(find.text('CLIENT INFORMATION'), findsOneWidget);
      expect(find.text('Gulshan-2, Dhaka'), findsOneWidget);
      expect(find.text('01711000111'), findsOneWidget);
      expect(find.text('Edit Contract'), findsNWidgets(2));
      expect(find.text('Completed & locked (edits disabled)'), findsOneWidget);
      expect(find.text('COMPLETED'), findsOneWidget);

      await tester.tap(find.text('Add Work'));
      await tester.pumpAndSettle();
      expect(find.text('Client Address (Optional)'), findsOneWidget);
      expect(find.byKey(const Key('settlement_totp_field')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Complete').first);
      await tester.pumpAndSettle();
      expect(find.text('Complete & Lock Work?'), findsOneWidget);
      expect(find.byKey(const Key('settlement_totp_field')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bill & Expenses'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Bill').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settlement_totp_field')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Paid').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('settlement_totp_field')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text("Work's"));
      await tester.pumpAndSettle();

      // Selecting the completed work locks its detail panel too
      await tester.tap(find.text('Completed Video Edit'));
      await tester.pumpAndSettle();
      expect(find.text('LOCKED'), findsOneWidget);
      await tester.tap(
        find.byTooltip('Delete work (Google Authenticator)').last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Google Authenticator Required'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // #10: Monthly Audit module renders overall audit + Color Print + Full Offline JSON Backup
      await tester.tap(find.text('Monthly Audit'));
      await tester.pumpAndSettle();
      expect(find.text('OVERALL MONTHLY AUDIT • DECEMBER 2026'), findsOneWidget);
      expect(find.text('1. COMPANY CASH BOX RECONCILIATION'), findsOneWidget);
      expect(find.text('Backup JSON'), findsOneWidget);
      expect(find.text('Save Color PDF'), findsOneWidget);
      expect(find.text('Color Print'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('6. OFFLINE DATABASE BACKUP (JSON)'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('6. OFFLINE DATABASE BACKUP (JSON)'), findsOneWidget);
      expect(find.text('Download Full Backup (.json)'), findsOneWidget);
    },
  );

  testWidgets('Dark Mode renders Executive Slate palette without errors (#13)',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildShellApp(theme: SksTheme.dark()));
    await tester.pumpAndSettle();

    final ctx = tester.element(find.byType(UnifiedMainShell));
    expect(SksPalette.of(ctx).isDark, isTrue);
    expect(SksPalette.of(ctx).surfaceAlt, SksColors.surfaceAltDark);
    expect(find.text('COMPANY CAPITAL BOX (STOCK CASH)'), findsOneWidget);

    await tester.tap(find.text('Monthly Audit'));
    await tester.pumpAndSettle();
    expect(find.text('OVERALL MONTHLY AUDIT • DECEMBER 2026'), findsOneWidget);
  });

  testWidgets('Guest Mode enforces strict read-only across all 7 Web panels while showing Owner Lifetime Totals',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildShellApp(guest: true));
    await tester.pumpAndSettle();

    expect(find.text('GUEST • VIEW ONLY'), findsOneWidget);
    expect(find.text('Guest Viewer'), findsOneWidget);

    // Owner panel: View allowed + lifetime Given/Taken visible, all edits/deletes hidden
    await tester.tap(find.text('Owner'));
    await tester.pumpAndSettle();
    expect(find.text('Add Owner'), findsNothing);
    expect(find.text('+ Deposit'), findsNothing);
    expect(find.text('− Withdraw'), findsNothing);
    expect(find.text('Transfer'), findsNothing);
    expect(find.text('Edit Info'), findsNothing);
    expect(find.text('Read-Only Guest View • Transactions & edits disabled'), findsOneWidget);

    await tester.tap(find.text('Tamim').first);
    await tester.pumpAndSettle();
    expect(find.text('OWNER PROFILE DETAILS'), findsOneWidget);
    expect(find.text('LIFETIME GIVEN (DEPOSITED)'), findsNWidgets(2));
    expect(find.text('LIFETIME TAKEN (WITHDRAWN)'), findsNWidgets(2));
    expect(find.text('Delete (2FA)'), findsNothing);

    // Staff & Manager panels: read-only
    await tester.tap(find.text('Staff'));
    await tester.pumpAndSettle();
    expect(find.text('Add Staff'), findsNothing);
    expect(find.text('Sync 1st-of-Month'), findsNothing);
    expect(find.text('Pay Salary'), findsNothing);
    expect(find.text('md lemon • Editor'), findsOneWidget);

    // Works panel: read-only
    await tester.tap(find.text("Work's"));
    await tester.pumpAndSettle();
    expect(find.text('Add Work'), findsNothing);
    expect(find.text('Edit Contract'), findsNothing);
    expect(find.text('Complete'), findsNothing);
    expect(find.text('Active Interior Job'), findsOneWidget);

    // Bill & Expenses panel: read-only
    await tester.tap(find.text('Bill & Expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Add Bill'), findsNothing);
    expect(find.text('Add Expense'), findsNothing);
    expect(find.text('Mark Paid'), findsNothing);
    expect(find.text('Dec DESCO Bill'), findsOneWidget);

    // Monthly Audit panel: view allowed, Backup/PDF/Print hidden
    await tester.tap(find.text('Monthly Audit'));
    await tester.pumpAndSettle();
    expect(find.text('GUEST • READ-ONLY AUDIT'), findsOneWidget);
    expect(find.text('OVERALL MONTHLY AUDIT • DECEMBER 2026'), findsOneWidget);
    expect(find.text('Backup JSON'), findsNothing);
    expect(find.text('Save Color PDF'), findsNothing);
    expect(find.text('Color Print'), findsNothing);
    expect(find.text('Download Full Backup (.json)'), findsNothing);
  });
}
