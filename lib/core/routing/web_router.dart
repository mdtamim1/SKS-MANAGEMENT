import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../portals/auth/login_screen.dart';
import '../../portals/unified/unified_shell.dart';
import '../../shared/widgets/portal_guard_screens.dart';
import '../../shared/widgets/sks_logo.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';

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
      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      return switch (auth) {
        AuthLoading() => loc == '/splash' ? null : '/splash',
        AuthSignedOut() => loc == '/login' ? null : '/login',
        AuthWrongPortal() => loc == '/wrong-portal' ? null : '/wrong-portal',
        AuthDisplaced() => loc == '/displaced' ? null : '/displaced',
        AuthMfaRequired() => loc == '/mfa' ? null : '/mfa',
        AuthAuthenticated() || AuthGuest() => loc == '/' ? null : '/',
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
        path: '/login',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          final err = auth is AuthSignedOut ? auth.errorMessage : null;
          return LoginScreen(errorMessage: err);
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
        path: '/wrong-portal',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          return AuthWrongPortalScreen(
            state: auth is AuthWrongPortal
                ? auth
                : const AuthWrongPortal(
                    attemptedPortal: AppRole.owner,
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
        path: '/',
        builder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          if (auth is AuthGuest) {
            return const UnifiedMainShell(auth: null);
          }
          if (auth is AuthAuthenticated) {
            return UnifiedMainShell(auth: auth);
          }
          return const SizedBox.shrink();
        },
      ),
    ],
  );
});
