import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_models.dart';
import 'device_fingerprint.dart';

class AuthRepository {
  AuthRepository(this._client, this._fingerprintService);

  final SupabaseClient _client;
  final DeviceFingerprintService _fingerprintService;

  DeviceSlot get currentDeviceSlot =>
      kIsWeb ? DeviceSlot.desktop : DeviceSlot.mobile;

  Map<String, dynamic> decodeJwtClaims(String accessToken) {
    final parts = accessToken.split('.');
    if (parts.length != 3) return const {};
    final normalized = base64Url.normalize(parts[1]);
    final decoded = utf8.decode(base64Url.decode(normalized));
    return jsonDecode(decoded) as Map<String, dynamic>;
  }

  String currentAal() {
    final token = _client.auth.currentSession?.accessToken;
    if (token == null) return 'aal1';
    final claims = decodeJwtClaims(token);
    return (claims['aal'] as String?) ?? 'aal1';
  }

  String? currentAuthSessionId() {
    final token = _client.auth.currentSession?.accessToken;
    if (token == null) return null;
    final claims = decodeJwtClaims(token);
    return claims['session_id'] as String?;
  }

  Future<SksAuthState> signInUnified({
    required String email,
    required String password,
  }) async {
    await _fingerprintService.clearGuestMode();
    await _fingerprintService.savePendingPortal('unified');
    try {
      await _client.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
    } on AuthException catch (e) {
      await _fingerprintService.clearPendingPortal();
      return AuthSignedOut(errorMessage: e.message);
    }

    return _completeSessionRegistration(portal: 'unified');
  }

  Future<SksAuthState> signInToPortal({
    required String email,
    required String password,
    required AppRole portal,
  }) async {
    await _fingerprintService.clearGuestMode();
    await _fingerprintService.savePendingPortal(portal.dbValue);
    try {
      await _client.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
    } on AuthException catch (e) {
      await _fingerprintService.clearPendingPortal();
      return AuthSignedOut(
        selectedPortal: portal,
        errorMessage: e.message,
      );
    }

    return _completeSessionRegistration(portal: portal.dbValue);
  }

  Future<SksAuthState> verifyMfaAndComplete({
    required String factorId,
    required String code,
    String portalName = 'unified',
  }) async {
    try {
      await _client.auth.mfa.challengeAndVerify(
        factorId: factorId,
        code: code.trim(),
      );
      return await _completeSessionRegistration(portal: portalName);
    } on AuthException catch (e) {
      return AuthMfaRequired(
        needsEnrollment: false,
        factorId: factorId,
        errorMessage: e.message,
      );
    } catch (e) {
      return AuthMfaRequired(
        needsEnrollment: false,
        factorId: factorId,
        errorMessage: e.toString(),
      );
    }
  }

  /// Verifies a fresh 6-digit Google Authenticator TOTP code right before
  /// sensitive history deletions (#8), ensuring a fresh verified challenge.
  Future<void> verifyFreshTotpCode(String code) async {
    final trimmed = code.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      throw const AuthException('Enter a valid 6-digit Google Authenticator code.');
    }
    final factors = await _client.auth.mfa.listFactors();
    final verified = factors.totp
        .where((f) => f.status == FactorStatus.verified)
        .toList();
    if (verified.isEmpty) {
      throw const AuthException(
        'No verified Google Authenticator factor found on this account.',
      );
    }
    await _client.auth.mfa.challengeAndVerify(
      factorId: verified.first.id,
      code: trimmed,
    );
  }

  Future<SksAuthState> restoreSession() async {
    final session = _client.auth.currentSession;
    if (session == null) {
      if (await _fingerprintService.readGuestMode()) {
        return const AuthGuest();
      }
      return const AuthSignedOut();
    }

    final authSid = currentAuthSessionId();
    if (authSid == null) {
      await _client.auth.signOut(scope: SignOutScope.local);
      return const AuthSignedOut();
    }

    try {
      final rows = await _client
          .from('user_device_sessions')
          .select()
          .eq('user_id', session.user.id)
          .eq('auth_session_id', authSid)
          .limit(1);

      if (rows.isEmpty) {
        final pendingPortalRaw = await _fingerprintService.readPendingPortal();
        return await _completeSessionRegistration(
          portal: pendingPortalRaw ?? 'unified',
        );
      }

      final devSession = DeviceSession.fromJson(rows.first);
      if (!devSession.isActive) {
        await _client.auth.signOut(scope: SignOutScope.local);
        await _fingerprintService.clearPendingPortal();
        return AuthDisplaced(
          DisplacementInfo(
            revokedAt: devSession.revokedAt ?? DateTime.now(),
            reason: devSession.revokedReason ?? 'displaced',
            deviceLabel: devSession.deviceLabel,
          ),
        );
      }

      // Google Authenticator (AAL2) mandatory on login / reload (#11)
      if (currentAal() != 'aal2') {
        return await _prepareMfaPrompt();
      }

      final profileRow = await _client
          .from('profiles')
          .select()
          .eq('id', session.user.id)
          .single();
      final profile = UserProfile.fromJson(profileRow);

      return AuthAuthenticated(
        profile: profile,
        session: devSession,
        aal: currentAal(),
      );
    } on PostgrestException catch (e) {
      if (e.message.contains('SESSION_REVOKED')) {
        await _client.auth.signOut(scope: SignOutScope.local);
        return AuthDisplaced(
          DisplacementInfo(
            revokedAt: DateTime.now(),
            reason: 'displaced',
          ),
        );
      }
      if (e.message.contains('MFA_REQUIRED')) {
        return _prepareMfaPrompt();
      }
      return const AuthSignedOut();
    } catch (_) {
      return const AuthSignedOut();
    }
  }

  Future<SksAuthState> _completeSessionRegistration({
    required String portal,
  }) async {
    if (currentAal() != 'aal2') {
      return _prepareMfaPrompt();
    }

    final fingerprint = await _fingerprintService.getOrCreateFingerprint();
    try {
      final rawSession = await _client.rpc(
        'register_device_session',
        params: {
          'p_slot': currentDeviceSlot.dbValue,
          'p_portal': portal,
          'p_fingerprint': fingerprint,
          'p_label': _fingerprintService.deviceLabel(),
        },
      );

      final devSession = DeviceSession.fromJson(
        Map<String, dynamic>.from(rawSession as Map),
      );
      final profileRow = await _client
          .from('profiles')
          .select()
          .eq('id', devSession.userId)
          .single();
      final profile = UserProfile.fromJson(profileRow);

      await _fingerprintService.clearPendingPortal();
      return AuthAuthenticated(
        profile: profile,
        session: devSession,
        aal: currentAal(),
      );
    } on PostgrestException catch (e) {
      final msg = e.message;
      final attemptedRole = AppRole.fromDb(portal);
      if (msg.contains('PORTAL_MISMATCH')) {
        final match = RegExp(r'Role (\w+) cannot sign into').firstMatch(msg);
        final actual = match != null
            ? AppRole.fromDb(match.group(1)!)
            : AppRole.staff;
        await _client.auth.signOut(scope: SignOutScope.local);
        await _fingerprintService.clearPendingPortal();
        return AuthWrongPortal(attemptedPortal: attemptedRole, actualRole: actual);
      }
      if (msg.contains('MFA_REQUIRED')) {
        return _prepareMfaPrompt();
      }
      if (msg.contains('SESSION_REVOKED')) {
        await _client.auth.signOut(scope: SignOutScope.local);
        await _fingerprintService.clearPendingPortal();
        return AuthDisplaced(
          DisplacementInfo(revokedAt: DateTime.now(), reason: 'displaced'),
        );
      }
      await _client.auth.signOut(scope: SignOutScope.local);
      await _fingerprintService.clearPendingPortal();
      return AuthSignedOut(selectedPortal: attemptedRole, errorMessage: msg);
    } catch (e) {
      await _client.auth.signOut(scope: SignOutScope.local);
      await _fingerprintService.clearPendingPortal();
      return AuthSignedOut(errorMessage: e.toString());
    }
  }

  Future<SksAuthState> _prepareMfaPrompt() async {
    final factors = await _client.auth.mfa.listFactors();
    final verified = factors.totp
        .where((f) => f.status == FactorStatus.verified)
        .toList();
    if (verified.isNotEmpty) {
      return AuthMfaRequired(
        needsEnrollment: false,
        factorId: verified.first.id,
      );
    }

    // Clean up any stale unverified TOTP factors so re-enrollment succeeds cleanly
    for (final stale in factors.totp.where((f) => f.status != FactorStatus.verified)) {
      try {
        await _client.auth.mfa.unenroll(stale.id);
      } catch (_) {}
    }

    final enrolled = await _client.auth.mfa.enroll(
      factorType: FactorType.totp,
      issuer: 'SKS MANAGEMENT',
      friendlyName: 'SKS Authenticator',
    );
    return AuthMfaRequired(
      needsEnrollment: true,
      factorId: enrolled.id,
      qrSvgDataUri: enrolled.totp?.qrCode,
      totpSecret: enrolled.totp?.secret,
    );
  }

  RealtimeChannel subscribeToDisplacement({
    required String deviceSessionId,
    required void Function(DeviceSession updated) onDisplaced,
  }) {
    final channel = _client.channel('uds:$deviceSessionId');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'user_device_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: deviceSessionId,
          ),
          callback: (payload) {
            final record = payload.newRecord;
            if (record.isEmpty) return;
            final updated = DeviceSession.fromJson(record);
            if (!updated.isActive) {
              onDisplaced(updated);
            }
          },
        )
        .subscribe();
    return channel;
  }

  Future<bool> isCurrentSessionStillActive(String deviceSessionId) async {
    try {
      final rows = await _client
          .from('user_device_sessions')
          .select('is_active')
          .eq('id', deviceSessionId)
          .limit(1);
      if (rows.isEmpty) return false;
      return rows.first['is_active'] == true;
    } catch (_) {
      return false;
    }
  }

  /// Enters strictly read-only Guest View mode without signing in as an
  /// operator or claiming a device slot.
  Future<SksAuthState> enterGuestMode() async {
    try {
      if (_client.auth.currentSession != null) {
        await _client.auth.signOut(scope: SignOutScope.local);
      }
    } catch (_) {}
    await _fingerprintService.clearPendingPortal();
    await _fingerprintService.saveGuestMode(true);
    return const AuthGuest();
  }

  Future<void> signOutLocal({String? deviceSessionId}) async {
    try {
      if (deviceSessionId != null) {
        await _client.rpc(
          'revoke_session',
          params: {'p_session_id': deviceSessionId, 'p_reason': 'manual_logout'},
        );
      }
    } catch (_) {}
    await _fingerprintService.clearPendingPortal();
    await _fingerprintService.clearGuestMode();
    try {
      if (_client.auth.currentSession != null) {
        await _client.auth.signOut(scope: SignOutScope.local);
      }
    } catch (_) {}
  }

  Future<void> sendPasswordReset(String email) async {
    await _client.auth.resetPasswordForEmail(email.trim().toLowerCase());
  }
}
