import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../sync/sync_status.dart';
import 'auth_models.dart';
import 'auth_repository.dart';
import 'device_fingerprint.dart';

final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final deviceFingerprintProvider = Provider<DeviceFingerprintService>(
  (ref) => DeviceFingerprintService(),
);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(supabaseClientProvider),
    ref.watch(deviceFingerprintProvider),
  ),
);

class LocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() => const Locale('en');

  void toggle() {
    state = state.languageCode == 'en'
        ? const Locale('bn')
        : const Locale('en');
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.light;

  void toggle() {
    state = state == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class AuthController extends Notifier<SksAuthState> {
  RealtimeChannel? _displacementChannel;
  AppRole? _pendingPortal;

  @override
  SksAuthState build() {
    ref.onDispose(_disposeChannel);
    Future.microtask(restore);
    return const AuthLoading();
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  Future<void> restore() async {
    state = const AuthLoading();
    final next = await _repo.restoreSession();
    _applyState(next);
  }

  Future<void> signInUnified({
    required String email,
    required String password,
  }) async {
    _pendingPortal = null;
    state = const AuthLoading();
    final next = await _repo.signInUnified(email: email, password: password);
    _applyState(next);
  }

  Future<void> signIn({
    required String email,
    required String password,
    required AppRole portal,
  }) async {
    _pendingPortal = portal;
    state = const AuthLoading();
    final next = await _repo.signInToPortal(
      email: email,
      password: password,
      portal: portal,
    );
    _applyState(next);
  }

  Future<void> verifyMfa({
    required String factorId,
    required String code,
  }) async {
    final portal = _pendingPortal ?? AppRole.superAdmin;
    state = const AuthLoading();
    final next = await _repo.verifyMfaAndComplete(
      factorId: factorId,
      code: code,
      portal: portal,
    );
    _applyState(next);
  }

  Future<void> verifySessionOnResume() async {
    final current = state;
    if (current is! AuthAuthenticated) return;
    final ok = await _repo.isCurrentSessionStillActive(current.session.id);
    if (!ok) {
      await _handleDisplacement(
        DisplacementInfo(
          revokedAt: DateTime.now(),
          reason: 'displaced',
          deviceLabel: current.session.deviceLabel,
        ),
      );
    }
  }

  Future<void> signOut() async {
    final current = state;
    String? sessionId;
    if (current is AuthAuthenticated) {
      sessionId = current.session.id;
    }
    _disposeChannel();
    ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.offline);
    await _repo.signOutLocal(deviceSessionId: sessionId);
    state = const AuthSignedOut();
  }

  void returnToPortalSelector({AppRole? portal}) {
    _disposeChannel();
    state = AuthSignedOut(selectedPortal: portal);
  }

  void _applyState(SksAuthState next) {
    _disposeChannel();
    if (next is AuthAuthenticated) {
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.liveSynced);
      _displacementChannel = _repo.subscribeToDisplacement(
        deviceSessionId: next.session.id,
        onDisplaced: (updated) {
          _handleDisplacement(
            DisplacementInfo(
              revokedAt: updated.revokedAt ?? DateTime.now(),
              reason: updated.revokedReason ?? 'displaced',
              deviceLabel: updated.deviceLabel,
            ),
          );
        },
      );
    } else {
      ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.offline);
    }
    state = next;
  }

  Future<void> _handleDisplacement(DisplacementInfo info) async {
    _disposeChannel();
    ref.read(syncStatusProvider.notifier).setStatus(SyncHealth.offline);
    await _repo.signOutLocal();
    state = AuthDisplaced(info);
  }

  void _disposeChannel() {
    final ch = _displacementChannel;
    _displacementChannel = null;
    if (ch != null) {
      ref.read(supabaseClientProvider).removeChannel(ch);
    }
  }
}

final authControllerProvider = NotifierProvider<AuthController, SksAuthState>(
  AuthController.new,
);

/// Changes whenever the authenticated user or active device session changes.
/// Data providers watch this so stale caches never survive logout or role switches.
final activeSessionKeyProvider = Provider<String?>((ref) {
  final auth = ref.watch(authControllerProvider);
  return switch (auth) {
    AuthAuthenticated(:final profile, :final session) =>
      '${profile.id}:${session.id}',
    _ => null,
  };
});
