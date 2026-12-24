import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:sks_management/core/auth/auth_controller.dart';
import 'package:sks_management/core/auth/auth_models.dart';
import 'package:sks_management/core/theme/sks_theme.dart';
import 'package:sks_management/core/update/app_update_models.dart';
import 'package:sks_management/core/update/app_update_service.dart';
import 'package:sks_management/l10n/app_localizations.dart';
import 'package:sks_management/portals/auth/login_screen.dart';
import 'package:sks_management/shared/widgets/portal_guard_screens.dart';

class _FakeSignedOutAuth extends AuthController {
  @override
  SksAuthState build() => const AuthSignedOut();

  @override
  Future<void> enterGuestMode() async {
    state = const AuthGuest();
  }
}

Widget _wrapTest(Widget child, {ThemeData? theme}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_FakeSignedOutAuth.new),
    ],
    child: Consumer(
      builder: (context, ref, _) => MaterialApp(
        theme: theme ?? SksTheme.light(),
        locale: ref.watch(localeProvider),
        supportedLocales: const [Locale('en'), Locale('bn')],
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: child,
      ),
    ),
  );
}

void main() {
  testWidgets('Mobile LoginScreen shows single Login form with Google Auth 2FA notice and no portal split', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrapTest(const LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Work Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign In'), findsNWidgets(2));
    expect(find.text('Single-Operator Control • Google Auth 2FA'), findsOneWidget);
    expect(find.byKey(const Key('view_as_guest_button')), findsOneWidget);
    expect(find.text('View as Guest (Read-Only)'), findsOneWidget);
    expect(find.byKey(const Key('download_our_apps_button')), findsOneWidget);
    expect(find.text('Download Our Apps'), findsOneWidget);
    expect(find.text('Sign Up'), findsNothing);
    expect(find.text('Owner Portal'), findsNothing);
    expect(find.text('Super Admin Control Center'), findsNothing);

    await tester.tap(find.byKey(const Key('view_as_guest_button')));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LoginScreen)),
    );
    expect(container.read(authControllerProvider), isA<AuthGuest>());
  });

  testWidgets('Desktop LoginScreen toggles EN/বাংলা smoothly without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrapTest(const LoginScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('EN / BN'));
    await tester.pumpAndSettle();
    expect(find.text('সাইন ইন করুন'), findsNWidgets(2));
    expect(find.text('আমাদের অ্যাপ ডাউনলোড করুন'), findsOneWidget);
  });

  testWidgets('Web LoginScreen Download Our Apps displays live APK version & MB', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeSignedOutAuth.new),
          latestAndroidReleaseProvider.overrideWith(
            (_) async => const AppReleaseInfo(
              id: 'rel-2',
              abi: 'arm64-v8a',
              versionCode: 2,
              versionName: '1.0.2',
              apkUrl: 'https://github.com/mdtamim1/SKS-MANAGEMENT/releases/download/v1.0.2/sks-management-v1.0.2-arm64-v8a.apk',
              fileSizeBytes: 23101481,
            ),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: SksTheme.light(),
            locale: ref.watch(localeProvider),
            supportedLocales: const [Locale('en'), Locale('bn')],
            localizationsDelegates: const [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: const LoginScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Download Our Apps'), findsOneWidget);
    expect(find.text('Android APK • v1.0.2 • 22.0 MB'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MfaGateScreen prompts Google Authenticator 6-digit verification (#11)', (tester) async {
    await tester.pumpWidget(
      _wrapTest(
        const MfaGateScreen(
          state: AuthMfaRequired(
            needsEnrollment: false,
            factorId: 'fac-1',
          ),
        ),
        theme: SksTheme.dark(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Google Authenticator Verification'), findsOneWidget);
    expect(find.text('6-Digit Authenticator Code'), findsOneWidget);
    expect(find.text('Verify & Enter Panel'), findsOneWidget);
  });

  testWidgets('DisplacedSessionScreen renders displacement reason and sign in CTA', (tester) async {
    await tester.pumpWidget(
      _wrapTest(
        DisplacedSessionScreen(
          state: AuthDisplaced(
            DisplacementInfo(
              revokedAt: DateTime(2026, 12, 22, 10, 0),
              reason: 'displaced',
              deviceLabel: 'Android Mobile App',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Signed Out on This Device'), findsOneWidget);
    expect(find.text('Reason: displaced'), findsOneWidget);
    expect(find.text('Sign In Again'), findsOneWidget);
  });
}
