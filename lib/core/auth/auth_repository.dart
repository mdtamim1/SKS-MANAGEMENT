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
    required AppRole portal,
  }) async {
    try {
      await _client.auth.mfa.challengeAndVerify(
        factorId: factorId,
        code: code.trim(),
      );
      return await _completeSessionRegistration(portal: portal.dbValue);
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

  Future<SksAuthState> restoreSession() async {
    final session = _client.auth.currentSession;
    if (session == null) {
      return const AuthSignedOut();
    }

    final authSid = currentAuthSessionId();
    if (authSid == null) {
      await _client.auth.signOut(scope: SignOutScope.local);
      return const AuthSignedOut();
    }

    try {
      // Exception in RLS allows user to read their own user_device_sessions row even when revoked.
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
      return const AuthSignedOut();
    } catch (_) {
      return const AuthSignedOut();
    }
  }

  Future<SksAuthState> _completeSessionRegistration({
    required String portal,
  }) async {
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
    if (factors.totp.isNotEmpty) {
      return AuthMfaRequired(
        needsEnrollment: false,
        factorId: factors.totp.first.id,
      );
    }
    final enrolled = await _client.auth.mfa.enroll(
      factorType: FactorType.totp,
      issuer: 'SKS MANAGEMENT',
      friendlyName: 'SKS Super Admin',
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
    // NEVER use SignOutScope.others — keep simultaneous Mobile/Desktop intact!
    await _client.auth.signOut(scope: SignOutScope.local);
  }

  Future<void> sendPasswordReset(String email) async {
    await _client.auth.resetPasswordForEmail(email.trim().toLowerCase());
  }
}
