import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../portals/mobile/mobile_login_screen.dart';
import '../../portals/mobile/mobile_shell.dart';
import '../../portals/mobile/mobile_splash.dart';
import '../../shared/widgets/portal_guard_screens.dart';
import '../auth/auth_controller.dart';
import '../auth/auth_models.dart';

/// Smooth premium fade + subtle zoom between top-level mobile screens.
CustomTransitionPage<void> _premiumPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 450),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 1.03, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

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
        pageBuilder: (context, state) =>
            _premiumPage(state, const MobileSplashScreen()),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          final err = auth is AuthSignedOut ? auth.errorMessage : null;
          return _premiumPage(state, MobileLoginScreen(errorMessage: err));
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
        pageBuilder: (context, state) {
          final auth = ref.watch(authControllerProvider);
          if (auth is AuthGuest) {
            return _premiumPage(state, const MobileMainShell(auth: null));
          }
          if (auth is AuthAuthenticated) {
            return _premiumPage(state, MobileMainShell(auth: auth));
          }
          return _premiumPage(state, const SizedBox.shrink());
        },
      ),
    ],
  );
});
