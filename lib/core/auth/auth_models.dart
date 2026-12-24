enum AppRole {
  superAdmin('super_admin'),
  owner('owner'),
  manager('manager'),
  staff('staff');

  const AppRole(this.dbValue);
  final String dbValue;

  static AppRole fromDb(String value) {
    return AppRole.values.firstWhere(
      (r) => r.dbValue == value,
      orElse: () => AppRole.staff,
    );
  }
}

enum DeviceSlot {
  mobile('mobile'),
  desktop('desktop');

  const DeviceSlot(this.dbValue);
  final String dbValue;

  static DeviceSlot fromDb(String value) =>
      value == 'desktop' ? DeviceSlot.desktop : DeviceSlot.mobile;
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.staffCode,
    required this.fullName,
    required this.role,
    required this.email,
    required this.status,
    this.designation,
    this.phone,
    this.avatarPath,
  });

  final String id;
  final String staffCode;
  final String fullName;
  final AppRole role;
  final String email;
  final String status;
  final String? designation;
  final String? phone;
  final String? avatarPath;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      staffCode: json['staff_code'] as String,
      fullName: json['full_name'] as String,
      role: AppRole.fromDb(json['role'] as String),
      email: json['email'] as String,
      status: json['status'] as String,
      designation: json['designation'] as String?,
      phone: json['phone'] as String?,
      avatarPath: json['avatar_path'] as String?,
    );
  }
}

class DeviceSession {
  const DeviceSession({
    required this.id,
    required this.userId,
    required this.authSessionId,
    required this.slot,
    required this.deviceFingerprint,
    required this.isActive,
    required this.createdAt,
    this.deviceLabel,
    this.revokedAt,
    this.revokedReason,
  });

  final String id;
  final String userId;
  final String authSessionId;
  final DeviceSlot slot;
  final String deviceFingerprint;
  final String? deviceLabel;
  final bool isActive;
  final DateTime createdAt;
  final DateTime? revokedAt;
  final String? revokedReason;

  factory DeviceSession.fromJson(Map<String, dynamic> json) {
    return DeviceSession(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      authSessionId: json['auth_session_id'] as String,
      slot: DeviceSlot.fromDb(json['device_slot'] as String),
      deviceFingerprint: json['device_fingerprint'] as String,
      deviceLabel: json['device_label'] as String?,
      isActive: json['is_active'] as bool,
      createdAt: DateTime.parse(json['created_at'] as String),
      revokedAt: json['revoked_at'] != null
          ? DateTime.parse(json['revoked_at'] as String)
          : null,
      revokedReason: json['revoked_reason'] as String?,
    );
  }
}

class DisplacementInfo {
  const DisplacementInfo({
    required this.revokedAt,
    required this.reason,
    this.deviceLabel,
  });

  final DateTime revokedAt;
  final String reason;
  final String? deviceLabel;
}

sealed class SksAuthState {
  const SksAuthState();
}

final class AuthLoading extends SksAuthState {
  const AuthLoading();
}

final class AuthSignedOut extends SksAuthState {
  const AuthSignedOut({this.selectedPortal, this.errorMessage});
  final AppRole? selectedPortal;
  final String? errorMessage;
}

final class AuthMfaRequired extends SksAuthState {
  const AuthMfaRequired({
    required this.needsEnrollment,
    this.factorId,
    this.qrSvgDataUri,
    this.totpSecret,
    this.errorMessage,
  });

  final bool needsEnrollment;
  final String? factorId;
  final String? qrSvgDataUri;
  final String? totpSecret;
  final String? errorMessage;
}

final class AuthWrongPortal extends SksAuthState {
  const AuthWrongPortal({
    required this.attemptedPortal,
    required this.actualRole,
  });

  final AppRole attemptedPortal;
  final AppRole actualRole;
}

final class AuthDisplaced extends SksAuthState {
  const AuthDisplaced(this.info);
  final DisplacementInfo info;
}

final class AuthGuest extends SksAuthState {
  const AuthGuest();
}

final class AuthAuthenticated extends SksAuthState {
  const AuthAuthenticated({
    required this.profile,
    required this.session,
    required this.aal,
  });

  final UserProfile profile;
  final DeviceSession session;
  final String aal;
}
