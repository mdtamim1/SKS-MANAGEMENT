import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/auth/auth_models.dart';

class AdminRepository {
  AdminRepository(this._client);

  final SupabaseClient _client;

  Future<List<UserProfile>> listUsers() async {
    final rows = await _client
        .from('profiles')
        .select()
        .order('created_at', ascending: false);
    return rows.map((r) => UserProfile.fromJson(r)).toList();
  }

  Future<List<Map<String, dynamic>>> listDeviceSessions() async {
    final res = await _client.functions.invoke(
      'admin-manage-user',
      body: {'action': 'list_sessions'},
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error']);
    }
    return List<Map<String, dynamic>>.from(data['sessions'] as List);
  }

  Future<UserProfile> createUser({
    required String email,
    required String password,
    required String fullName,
    required String staffCode,
    required AppRole role,
    String? designation,
    String? phone,
    String? nidNumber,
    int? monthlyRatePaisa,
  }) async {
    final res = await _client.functions.invoke(
      'admin-manage-user',
      body: {
        'action': 'create_user',
        'email': email,
        'password': password,
        'full_name': fullName,
        'staff_code': staffCode,
        'role': role.dbValue,
        'designation': designation,
        'phone': phone,
        'nid_number': nidNumber,
        'monthly_rate_paisa': monthlyRatePaisa,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error']);
    }
    return UserProfile.fromJson(Map<String, dynamic>.from(data['user'] as Map));
  }

  Future<UserProfile> updateUser({
    required String targetUserId,
    AppRole? role,
    String? status,
    String? reason,
  }) async {
    final res = await _client.functions.invoke(
      'admin-manage-user',
      body: {
        'action': 'update_user',
        'target_user_id': targetUserId,
        'role': ?role?.dbValue,
        'status': ?status,
        'reason': ?reason,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error']);
    }
    return UserProfile.fromJson(Map<String, dynamic>.from(data['user'] as Map));
  }

  Future<void> resetPassword({
    required String targetUserId,
    required String newPassword,
    required String reason,
  }) async {
    final res = await _client.functions.invoke(
      'admin-manage-user',
      body: {
        'action': 'reset_password',
        'target_user_id': targetUserId,
        'new_password': newPassword,
        'reason': reason,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error']);
    }
  }

  Future<void> forceLogoutSession({
    required String sessionId,
    String reason = 'admin_force_logout',
  }) async {
    final res = await _client.functions.invoke(
      'admin-manage-user',
      body: {
        'action': 'force_logout',
        'session_id': sessionId,
        'reason': reason,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error']);
    }
  }

  Future<List<Map<String, dynamic>>> listAuditLogs() async {
    final rows = await _client
        .from('audit_logs')
        .select()
        .order('created_at', ascending: false)
        .limit(50);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<Map<String, dynamic>> exportBackupSnapshot() async {
    final res = await _client.functions.invoke('export-backup', body: {});
    final data = Map<String, dynamic>.from(res.data as Map);
    if (data['error'] != null) {
      throw Exception(data['error']);
    }
    return data;
  }
}
