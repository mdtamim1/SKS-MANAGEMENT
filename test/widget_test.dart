import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:sks_management/core/auth/auth_controller.dart';
import 'package:sks_management/core/auth/auth_models.dart';
import 'package:sks_management/core/theme/sks_theme.dart';
import 'package:sks_management/l10n/app_localizations.dart';
import 'package:sks_management/portals/auth/login_screen.dart';
import 'package:sks_management/shared/widgets/portal_guard_screens.dart';

class _FakeSignedOutAuth extends AuthController {
  @override
  SksAuthState build() => const AuthSignedOut();
}

Widget _wrapTest(Widget child) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_FakeSignedOutAuth.new),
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
        home: child,
      ),
    ),
  );
}

void main() {
  testWidgets('Mobile LoginScreen shows only single Login form without sign-up or portal split', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrapTest(const LoginScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Work Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign In'), findsNWidgets(2));
    expect(find.text('Sign Up'), findsNothing);
    expect(find.text('Owner Portal'), findsNothing);
    expect(find.text('Super Admin Control Center'), findsNothing);
  });

  testWidgets('Desktop LoginScreen toggles EN/বাংলা smoothly without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_wrapTest(const LoginScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('EN / বাংলা'));
    await tester.pumpAndSettle();
    expect(find.text('সাইন ইন করুন'), findsNWidgets(2));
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
