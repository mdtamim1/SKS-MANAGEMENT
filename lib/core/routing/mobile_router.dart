import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../portals/auth/portal_selector_screen.dart';
import '../../portals/manager/manager_shell.dart';
import '../../portals/owner/owner_shell.dart';
import '../../portals/staff/staff_shell.dart';
import '../../shared/widgets/sks_logo.dart';
import '../../shared/widgets/portal_guard_screens.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';

class _RouterNotifier extends ChangeNotifier {
  _RouterNotifier(Ref ref) {
    ref.listen<SksAuthState>(authControllerProvider, (_, _) => notifyListeners());
  }
}

final mobileRouterProvider = Provider<GoRouter>((ref) {
  final notifier = _RouterNotifier(ref);
  ref.onDispose(notifier.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: notifier,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      return switch (auth) {
        AuthLoading() => loc == '/splash' ? null : '/splash',
        AuthSignedOut() => loc == '/auth' ? null : '/auth',
        AuthWrongPortal() => loc == '/wrong-portal' ? null : '/wrong-portal',
        AuthDisplaced() => loc == '/displaced' ? null : '/displaced',
        AuthMfaRequired() => loc == '/mfa' ? null : '/mfa',
        AuthAuthenticated(:final profile) => switch (profile.role) {
          AppRole.superAdmin => '/wrong-portal', // Super Admin strictly blocked on Android
          AppRole.owner => loc.startsWith('/owner') ? null : '/owner',
          AppRole.manager => loc.startsWith('/manager') ? null : '/manager',
          AppRole.staff => loc.startsWith('/staff') ? null : '/staff',
        },
      };
    },
    routes: [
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
            allowSuperAdminPortal: false, // NO Super Admin on Android APK
            initialPortal: out?.selectedPortal,
            errorMessage: out?.errorMessage,
          );
        },
      ),
      GoRoute(
        path: '/wrong-portal',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          if (auth is AuthWrongPortal) {
            return AuthWrongPortalScreen(state: auth);
          }
          return const AuthWrongPortalScreen(
            state: AuthWrongPortal(
              attemptedPortal: AppRole.superAdmin,
              actualRole: AppRole.superAdmin,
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
