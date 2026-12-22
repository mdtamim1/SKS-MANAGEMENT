import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../admin/presentation/admin_control_center.dart';
import '../../portals/auth/portal_selector_screen.dart';
import '../../portals/manager/manager_shell.dart';
import '../../portals/owner/owner_shell.dart';
import '../../portals/staff/staff_shell.dart';
import '../../shared/widgets/portal_guard_screens.dart';
import '../../shared/widgets/sks_logo.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';
import 'browser_guard_stub.dart'
    if (dart.library.js_interop) 'browser_guard_web.dart';

class _WebRouterNotifier extends ChangeNotifier {
  _WebRouterNotifier(Ref ref) {
    ref.listen<SksAuthState>(authControllerProvider, (_, _) => notifyListeners());
  }
}

final webRouterProvider = Provider<GoRouter>((ref) {
  final notifier = _WebRouterNotifier(ref);
  ref.onDispose(notifier.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: notifier,
    redirect: (context, state) {
      final width = MediaQuery.sizeOf(context).width;
      if (kIsWeb && isPhoneWebBrowser(width)) {
        return state.matchedLocation == '/use-android' ? null : '/use-android';
      }

      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      return switch (auth) {
        AuthLoading() => loc == '/splash' ? null : '/splash',
        AuthSignedOut() => loc == '/auth' ? null : '/auth',
        AuthWrongPortal() => loc == '/wrong-portal' ? null : '/wrong-portal',
        AuthDisplaced() => loc == '/displaced' ? null : '/displaced',
        AuthMfaRequired() => loc == '/mfa' ? null : '/mfa',
        AuthAuthenticated(:final profile, :final aal) => switch (profile.role) {
          AppRole.superAdmin =>
            (kIsWeb && aal == 'aal2')
                ? (loc.startsWith('/admin') ? null : '/admin')
                : '/mfa',
          AppRole.owner => loc.startsWith('/owner') ? null : '/owner',
          AppRole.manager => loc.startsWith('/manager') ? null : '/manager',
          AppRole.staff => loc.startsWith('/staff') ? null : '/staff',
        },
      };
    },
    routes: [
      GoRoute(
        path: '/use-android',
        builder: (context, state) => const UseAndroidAppScreen(),
      ),
      GoRoute(
        path: '/splash',
        builder: (context, state) => const Scaffold(
          body: Center(child: SksLogo(size: 56)),
        ),
      ),
      GoRoute(
        path: '/auth',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          final out = auth is AuthSignedOut ? auth : null;
          return PortalSelectorScreen(
            allowSuperAdminPortal: kIsWeb,
            initialPortal: out?.selectedPortal,
            errorMessage: out?.errorMessage,
          );
        },
      ),
      GoRoute(
        path: '/wrong-portal',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          return AuthWrongPortalScreen(
            state: auth is AuthWrongPortal
                ? auth
                : const AuthWrongPortal(
                    attemptedPortal: AppRole.superAdmin,
                    actualRole: AppRole.staff,
                  ),
          );
        },
      ),
      GoRoute(
        path: '/displaced',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          return DisplacedSessionScreen(
            state: auth is AuthDisplaced
                ? auth
                : AuthDisplaced(
                    DisplacementInfo(
                      revokedAt: DateTime.now(),
                      reason: 'displaced',
                    ),
                  ),
          );
        },
      ),
      GoRoute(
        path: '/mfa',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          return MfaGateScreen(
            state: auth is AuthMfaRequired
                ? auth
                : const AuthMfaRequired(needsEnrollment: false),
          );
        },
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          if (!kIsWeb ||
              auth is! AuthAuthenticated ||
              auth.profile.role != AppRole.superAdmin ||
              auth.aal != 'aal2') {
            return const UseAndroidAppScreen();
          }
          return AdminControlCenter(auth: auth);
        },
      ),
      GoRoute(
        path: '/owner',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider) as AuthAuthenticated;
          return OwnerShell(auth: auth);
        },
      ),
      GoRoute(
        path: '/manager',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider) as AuthAuthenticated;
          return ManagerShell(auth: auth);
        },
      ),
      GoRoute(
        path: '/staff',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider) as AuthAuthenticated;
          return StaffShell(auth: auth);
        },
      ),
    ],
  );
});
