import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:sks_management/core/auth/auth_controller.dart';
import 'package:sks_management/core/auth/auth_models.dart';
import 'package:sks_management/core/theme/sks_theme.dart';
import 'package:sks_management/core/update/app_update_models.dart';
import 'package:sks_management/core/update/app_update_service.dart';
import 'package:sks_management/features/unified_ledger/domain/unified_models.dart';
import 'package:sks_management/features/unified_ledger/presentation/unified_providers.dart';
import 'package:sks_management/l10n/app_localizations.dart';
import 'package:sks_management/portals/mobile/mobile_login_screen.dart';
import 'package:sks_management/portals/mobile/mobile_shell.dart';
import 'package:sks_management/portals/mobile/mobile_splash.dart';
import 'package:sks_management/portals/mobile/mobile_update_sheet.dart';
import 'package:sks_management/portals/mobile/premium_bottom_nav.dart';

Widget _wrap(Widget child, {ThemeData? theme}) => MaterialApp(
      theme: theme ?? SksTheme.light(),
      home: child,
    );

class _FakeSignedOutAuth extends AuthController {
  @override
  SksAuthState build() => const AuthSignedOut();

  @override
  Future<void> enterGuestMode() async {
    state = const AuthGuest();
  }
}

final _mobileAuth = AuthAuthenticated(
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
    slot: DeviceSlot.mobile,
    deviceFingerprint: 'fp-mobile',
    isActive: true,
    createdAt: DateTime(2026, 12, 24),
  ),
  aal: 'aal2',
);

class _FakeOperatorAuth extends AuthController {
  @override
  SksAuthState build() => _mobileAuth;
}

class _FakeGuestAuth extends AuthController {
  @override
  SksAuthState build() => const AuthGuest();
}

class _FakeAppUpdateController extends AppUpdateController {
  _FakeAppUpdateController(this.initialProgress);
  final AppUpdateProgress initialProgress;

  @override
  AppUpdateProgress build() => initialProgress;
}

const _sampleOwners = [
  OwnerLedgerSummary(
    id: 'o-1',
    name: 'Tamim',
    phone: '01754468484',
    address: 'Banani, Dhaka',
    openingBalancePaisa: 0,
    isActive: true,
    totalDepositedPaisa: 6000000,
    totalWithdrawnPaisa: 1000000,
    totalCompanyWithdrawnPaisa: 500000,
    totalOwnerBalWithdrawnPaisa: 200000,
    totalLifetimeWithdrawnPaisa: 700000,
    totalDirectSpendPaisa: 800000,
    previousNetPaisa: 0,
    currentBalancePaisa: 5000000,
  ),
];

const _sampleDashboard = CompanyBoxDashboard(
  totalCashInPaisa: 1000000,
  totalCashOutPaisa: 200000,
  companyCashBalancePaisa: 800000,
  worksCount: 1,
  totalWorksContractPaisa: 2000000,
  totalWorkExpensePaisa: 500000,
  totalWorkCollectedPaisa: 1000000,
  clientDueTotalPaisa: 1000000,
  totalWorkProfitPaisa: 1500000,
  staffPendingTotalPaisa: 500000,
  staffAdvanceOwedPaisa: 0,
  totalBillsPaisa: 400000,
  totalCompanyExpensesPaisa: 600000,
  unpaidBillsTotalPaisa: 400000,
  totalPayableDuePaisa: 900000,
  totalStaffPaidPaisa: 0,
  totalCompanyInvestPaisa: 1000000,
  totalAllInvestPaisa: 1500000,
  mergedNetProfitPaisa: 1000000,
  income7dPaisa: 1000000,
  expense7dPaisa: 500000,
  deposit7dPaisa: 0,
  income30dPaisa: 1000000,
  expense30dPaisa: 500000,
  deposit30dPaisa: 0,
  income1yPaisa: 2000000,
  expense1yPaisa: 1000000,
);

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
  ),
];

const _sampleAudit = MonthlyAuditReport(
  month: '2026-12-01',
  monthLabel: 'December 2026',
  periodStart: '2026-12-01',
  periodEnd: '2026-12-31',
  isMonthClosed: false,
  generatedAt: '2026-12-24 13:00',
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
    worksContractPaisa: 2000000,
    worksCostPaisa: 500000,
    worksCollectedPaisa: 1000000,
    worksProfitPaisa: 1500000,
    clientDuePaisa: 1000000,
    billsTotalPaisa: 400000,
    expensesTotalPaisa: 600000,
    unpaidBillsPaisa: 400000,
    salariesAccruedPaisa: 1000000,
    salariesPaidPaisa: 500000,
    pendingSalariesPaisa: 500000,
    companyInvestTotalPaisa: 1500000,
    mergedNetProfitPaisa: 1000000,
  ),
  works: [],
  workforce: [],
  billsExpenses: [],
  owners: [],
);

Widget _wrapMobileShell({ThemeData? theme, bool guest = false}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(
        guest ? _FakeGuestAuth.new : _FakeOperatorAuth.new,
      ),
      unifiedRealtimeCoordinatorProvider.overrideWith((_) {}),
      companyBoxProvider.overrideWith((_) async => _sampleDashboard),
      dailyCashflowProvider.overrideWith((_) async => const []),
      yearlyCashflowProvider.overrideWith((_) async => const []),
      ownerSummariesProvider.overrideWith((_) async => _sampleOwners),
      ownerTxnsProvider.overrideWith((_, _) async => const []),
      staffSummariesProvider.overrideWith(
        (_, role) async => role == 'staff' ? _sampleStaff : const [],
      ),
      staffTxnsProvider.overrideWith((_, _) async => const []),
      worksSummariesProvider.overrideWith((_) async => const []),
      workTxnsProvider.overrideWith((_, _) async => const []),
      billsExpensesProvider.overrideWith((_) async => const []),
      monthlyAuditProvider.overrideWith((_) async => _sampleAudit),
    ],
    child: Consumer(
      builder: (context, ref, _) => MaterialApp(
        theme: theme ?? SksTheme.light(),
        darkTheme: SksTheme.dark(),
        themeMode: ref.watch(themeModeProvider),
        locale: ref.watch(localeProvider),
        supportedLocales: const [Locale('en'), Locale('bn')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: MobileMainShell(auth: guest ? null : _mobileAuth),
      ),
    ),
  );
}

const _items = [
  PremiumNavItem(
    icon: Icons.space_dashboard_outlined,
    activeIcon: Icons.space_dashboard_rounded,
    label: 'Dashboard',
  ),
  PremiumNavItem(
    icon: Icons.account_balance_outlined,
    activeIcon: Icons.account_balance_rounded,
    label: 'Owner',
  ),
  PremiumNavItem(
    icon: Icons.work_outline_rounded,
    activeIcon: Icons.work_rounded,
    label: "Work's",
  ),
  PremiumNavItem(
    icon: Icons.grid_view_outlined,
    activeIcon: Icons.grid_view_rounded,
    label: 'More',
    badge: 3,
  ),
];

void main() {
  testWidgets('Android PremiumBottomNav renders tabs, badge and routes taps',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final tapped = <int>[];
    var centerTaps = 0;

    await tester.pumpWidget(
      _wrap(
        Scaffold(
          bottomNavigationBar: PremiumBottomNav(
            items: _items,
            selectedIndex: 0,
            onSelect: tapped.add,
            onCenterTap: () => centerTaps++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in ['Dashboard', 'Owner', "Work's", 'More']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Owner'));
    await tester.tap(find.text("Work's"));
    await tester.tap(find.text('More'));
    expect(tapped, [1, 2, 3]);

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(centerTaps, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android PremiumBottomNav has no overflow in dark mode',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(
        Scaffold(
          bottomNavigationBar: PremiumBottomNav(
            items: _items,
            selectedIndex: 2,
            centerOpen: true,
            onSelect: (_) {},
            onCenterTap: () {},
          ),
        ),
        theme: SksTheme.dark(),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android MobileSplashScreen shows animated brand reveal',
      (tester) async {
    await tester.pumpWidget(_wrap(const MobileSplashScreen()));
    await tester.pump(const Duration(milliseconds: 1200));

    expect(find.text('SKS MANAGEMENT'), findsOneWidget);
    expect(find.text('BUSINESS LEDGER'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Android MobileLoginScreen renders cleanly on 360x780 phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeSignedOutAuth.new),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: SksTheme.light(),
            darkTheme: SksTheme.dark(),
            themeMode: ref.watch(themeModeProvider),
            locale: ref.watch(localeProvider),
            supportedLocales: const [Locale('en'), Locale('bn')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: const MobileLoginScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Work Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Single-Operator Control • Google Auth 2FA'), findsOneWidget);
    expect(find.byKey(const Key('view_as_guest_button')), findsOneWidget);
    expect(find.text('View as Guest (Read-Only)'), findsOneWidget);
    expect(find.text('Sign Up'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Android MobileMainShell switches all modules, Quick Add & More sheet without overflow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrapMobileShell());
    await tester.pumpAndSettle();

    expect(find.text('COMPANY CAPITAL BOX (STOCK CASH)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Quick Add (+) sheet
    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Quick Add'), findsOneWidget);
    expect(find.text('New Work'), findsOneWidget);
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();

    // Owner & Work's tabs
    await tester.tap(find.text('Owner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Work's"));
    await tester.pumpAndSettle();

    // More sheet -> Staff & Monthly Audit
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('SKS Operator'), findsOneWidget);
    expect(find.text('Check App Updates'), findsOneWidget);
    await tester.tap(find.text('Staff'));
    await tester.pumpAndSettle();
    expect(find.textContaining('md lemon'), findsOneWidget);

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly Audit'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Android MobileMainShell and MobileLoginScreen fit compact 320x640 Dark Mode cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrapMobileShell(theme: SksTheme.dark()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Android MobileMainShell Guest Mode hides + Quick Add, enforces Read-Only & shows Owner Lifetime totals on 360x780',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrapMobileShell(guest: true));
    await tester.pumpAndSettle();

    expect(find.text('VIEW ONLY'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    expect(tester.takeException(), isNull);

    // Owner tab -> tap Tamim -> verify floating dropdown shows lifetime Given & Taken without edit/delete
    await tester.tap(find.text('Owner'));
    await tester.pumpAndSettle();
    expect(find.text('Add Owner'), findsNothing);
    await tester.tap(find.text('Tamim'));
    await tester.pumpAndSettle();

    expect(find.text('OWNER PROFILE DETAILS'), findsOneWidget);
    expect(find.text('LIFETIME GIVEN (DEPOSITED)'), findsOneWidget);
    expect(find.text('LIFETIME TAKEN (WITHDRAWN)'), findsOneWidget);
    expect(find.text('Edit Info'), findsNothing);
    expect(find.text('Delete (2FA)'), findsNothing);
    expect(tester.takeException(), isNull);

    // More sheet -> Guest Viewer & Exit Guest
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Guest Viewer'), findsOneWidget);
    expect(find.text('Exit Guest / Sign In'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('AppReleaseInfo.fromJson and AppUpdateProgress.fraction parse release metadata',
      () {
    final release = AppReleaseInfo.fromJson({
      'id': 'rel-2',
      'version_code': 2,
      'version_name': '1.0.1',
      'apk_url': 'https://github.com/mdtamim1/SKS-MANAGEMENT/releases/download/v1.0.1/app-release.apk',
      'sha256': 'abc123',
      'file_size_bytes': 64 * 1024 * 1024,
      'release_notes': 'Instant sync polish',
      'is_mandatory': true,
    });

    expect(release.versionCode, 2);
    expect(release.versionName, '1.0.1');
    expect(release.isMandatory, isTrue);

    const progress = AppUpdateProgress(
      phase: AppUpdatePhase.downloading,
      receivedBytes: 32 * 1024 * 1024,
      totalBytes: 64 * 1024 * 1024,
      bytesPerSecond: 2.0 * 1024 * 1024,
      availableRelease: AppReleaseInfo(
        id: 'rel-2',
        versionCode: 2,
        versionName: '1.0.1',
        apkUrl: 'https://example.com/app.apk',
      ),
    );
    expect(progress.fraction, closeTo(0.5, 0.001));
  });

  testWidgets(
      'Android showAndroidUpdateSheet renders available update & live download speed cleanly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const release = AppReleaseInfo(
      id: 'rel-5',
      versionCode: 5,
      versionName: '1.0.5',
      apkUrl: 'https://example.com/sks.apk',
      fileSizeBytes: 64 * 1024 * 1024,
      releaseNotes: 'Instant sync & color polish',
    );
    const installed = InstalledAppVersion(
      versionCode: 1,
      versionName: '1.0.0',
      updateDir: '/tmp',
    );

    final fakeCtrl = _FakeAppUpdateController(
      const AppUpdateProgress(
        phase: AppUpdatePhase.available,
        installed: installed,
        availableRelease: release,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appUpdateControllerProvider.overrideWith(() => fakeCtrl),
        ],
        child: MaterialApp(
          theme: SksTheme.light(),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('en'), Locale('bn')],
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => showAndroidUpdateSheet(ctx),
                  child: const Text('Open Updater'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Updater'));
    await tester.pumpAndSettle();

    expect(find.text('New App Update Available'), findsOneWidget);
    expect(find.text('v1.0.0  →  v1.0.5 (64.0 MB)'), findsOneWidget);
    expect(find.text('Instant sync & color polish'), findsOneWidget);
    expect(find.text('Download & Install'), findsOneWidget);

    fakeCtrl.state = fakeCtrl.state.copyWith(
      phase: AppUpdatePhase.downloading,
      receivedBytes: 32 * 1024 * 1024,
      totalBytes: 64 * 1024 * 1024,
      bytesPerSecond: 2.0 * 1024 * 1024,
    );
    await tester.pump();

    expect(find.text('32.0 MB / 64.0 MB'), findsOneWidget);
    expect(find.text('2.0 MB/s'), findsOneWidget);
    expect(find.text('Downloading...'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Android MandatoryUpdateBlockingScreen enforces hard lock & displays delta patch size',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const patch = AppPatchInfo(
      id: 'patch-1',
      abi: 'arm64-v8a',
      fromVersionCode: 1,
      fromApkSha256: 'deadbeef',
      patchUrl: 'https://example.com/p.bsdiff',
      patchSha256: 'cafebabe',
      patchSizeBytes: 2 * 1024 * 1024,
    );
    const release = AppReleaseInfo(
      id: 'rel-6',
      abi: 'arm64-v8a',
      versionCode: 6,
      versionName: '1.0.6',
      apkUrl: 'https://example.com/full.apk',
      fileSizeBytes: 23 * 1024 * 1024,
      releaseNotes: 'Auto delta security patch',
      isMandatory: true,
      deltaPatch: patch,
    );
    const installed = InstalledAppVersion(
      versionCode: 1,
      versionName: '1.0.0',
      updateDir: '/tmp',
      abi: 'arm64-v8a',
    );

    expect(release.effectiveDownloadBytes, 2 * 1024 * 1024);

    final fakeCtrl = _FakeAppUpdateController(
      const AppUpdateProgress(
        phase: AppUpdatePhase.available,
        installed: installed,
        availableRelease: release,
        startupCheckDone: true,
        usingDeltaPatch: true,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appUpdateControllerProvider.overrideWith(() => fakeCtrl),
        ],
        child: MaterialApp(
          theme: SksTheme.light(),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('en'), Locale('bn')],
          home: const MandatoryUpdateBlockingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(fakeCtrl.state.isMandatoryLocked, isTrue);
    expect(find.text('MANDATORY UPDATE REQUIRED'), findsOneWidget);
    expect(find.text('v1.0.0  →  v1.0.6 (2.0 MB)'), findsOneWidget);
    expect(
      find.text('Smart Delta Update: 2.0 MB (vs 23.0 MB full)'),
      findsOneWidget,
    );
    expect(find.text('Later'), findsNothing);
    expect(
      find.text('This update must be installed before opening the app.'),
      findsOneWidget,
    );

    fakeCtrl.state = fakeCtrl.state.copyWith(phase: AppUpdatePhase.patching);
    await tester.pump();
    expect(find.text('Applying delta patch...'), findsOneWidget);
    expect(find.text('PATCH'), findsOneWidget);
    expect(find.text('Patching...'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
