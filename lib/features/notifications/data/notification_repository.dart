import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/notification_models.dart';

class NotificationRepository {
  NotificationRepository(this._client);

  final SupabaseClient _client;

  Future<List<AppNotification>> fetchMyNotifications() async {
    final rows = await _client
        .from('notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(150);
    return rows.map((r) => AppNotification.fromJson(r)).toList();
  }

  Future<void> markRead(String notificationId) async {
    await _client.rpc(
      'mark_notification_read',
      params: {'p_notification_id': notificationId},
    );
  }

  Future<int> markAllRead() async {
    final res = await _client.rpc('mark_all_notifications_read');
    return (res as num).toInt();
  }

  Future<int> scanOverdueReceivables() async {
    final res = await _client.rpc('scan_overdue_receivables');
    return (res as num).toInt();
  }

  Future<List<NotificationDeliveryRecord>> fetchDeliveries() async {
    final rows = await _client
        .from('notification_deliveries')
        .select()
        .order('created_at', ascending: false)
        .limit(200);
    return rows.map((r) => NotificationDeliveryRecord.fromJson(r)).toList();
  }

  Future<void> retryDelivery(String deliveryId) async {
    await _client.rpc(
      'retry_notification_delivery',
      params: {'p_delivery_id': deliveryId},
    );
  }

  Future<Map<String, dynamic>> dispatchDeliveries({int limit = 25}) async {
    final res = await _client.functions.invoke(
      'dispatch-notification-deliveries',
      body: {'limit': limit},
    );
    if (res.data is Map) {
      final map = Map<String, dynamic>.from(res.data as Map);
      if (map['error'] != null) {
        throw Exception(map['error'].toString());
      }
      return map;
    }
    return const {'processed': 0, 'sent': 0, 'failed': 0, 'skipped': 0};
  }
}
