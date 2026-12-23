import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sks_management/core/auth/auth_controller.dart';
import 'package:sks_management/core/auth/auth_models.dart';
import 'package:sks_management/core/theme/sks_theme.dart';
import 'package:sks_management/l10n/app_localizations.dart';
import 'package:sks_management/portals/auth/portal_selector_screen.dart';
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
    child: MaterialApp(
      theme: SksTheme.light(),
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('bn')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: child,
    ),
  );
}

void main() {
  testWidgets('Mobile portal selector hides Super Admin portal', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 884));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapTest(const PortalSelectorScreen(allowSuperAdminPortal: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Owner Portal'), findsNWidgets(2));
    expect(find.text('Manager Portal'), findsOneWidget);
    expect(find.text('Staff Portal'), findsOneWidget);
    expect(find.text('Super Admin Control Center'), findsNothing);
  });

  testWidgets('Web portal selector exposes Super Admin Control Center without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapTest(const PortalSelectorScreen(allowSuperAdminPortal: true)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Owner Portal'), findsNWidgets(2));
    expect(find.text('Manager Portal'), findsOneWidget);
    expect(find.text('Staff Portal'), findsOneWidget);
    expect(find.text('Super Admin Control Center'), findsOneWidget);

    await tester.ensureVisible(find.text('Super Admin Control Center'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Super Admin Control Center'));
    await tester.pumpAndSettle();
    expect(find.text('Super Admin Control Center'), findsNWidgets(2));
  });

  testWidgets('Desktop Dashboard opens first with Left Sidebar Panel Modules', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrapTest(const PortalSelectorScreen(allowSuperAdminPortal: true)),
    );
    await tester.pumpAndSettle();

    expect(find.text('TALLYKHATA BUSINESS DASHBOARD'), findsOneWidget);
    expect(find.text('Owner Panel'), findsNWidgets(2));
    expect(find.text('Manager Panel'), findsNWidgets(2));
    expect(find.text('Staff Panel'), findsNWidgets(2));

    await tester.tap(find.text('Manager Panel').first);
    await tester.pumpAndSettle();
    expect(find.text('MANAGER PANEL'), findsOneWidget);
    expect(find.text('Manager Portal'), findsOneWidget);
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
