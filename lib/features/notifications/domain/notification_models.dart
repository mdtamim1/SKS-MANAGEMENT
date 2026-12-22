class AppNotification {
  const AppNotification({
    required this.id,
    required this.recipientId,
    required this.category,
    required this.titleEn,
    required this.titleBn,
    required this.bodyEn,
    required this.bodyBn,
    required this.metadata,
    required this.createdAt,
    this.entityType,
    this.entityId,
    this.readAt,
  });

  final String id;
  final String recipientId;
  final String category;
  final String titleEn;
  final String titleBn;
  final String bodyEn;
  final String bodyBn;
  final String? entityType;
  final String? entityId;
  final Map<String, dynamic> metadata;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get isUnread => readAt == null;

  String titleFor(String languageCode) =>
      languageCode == 'bn' && titleBn.isNotEmpty ? titleBn : titleEn;

  String bodyFor(String languageCode) =>
      languageCode == 'bn' && bodyBn.isNotEmpty ? bodyBn : bodyEn;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String,
      recipientId: json['recipient_id'] as String,
      category: json['category'] as String,
      titleEn: json['title_en'] as String,
      titleBn: json['title_bn'] as String,
      bodyEn: json['body_en'] as String,
      bodyBn: json['body_bn'] as String,
      entityType: json['entity_type'] as String?,
      entityId: json['entity_id'] as String?,
      metadata: Map<String, dynamic>.from(
        (json['metadata'] as Map?) ?? const {},
      ),
      readAt: json['read_at'] != null
          ? DateTime.parse(json['read_at'] as String)
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class NotificationDeliveryRecord {
  const NotificationDeliveryRecord({
    required this.id,
    required this.notificationId,
    required this.channel,
    required this.status,
    required this.attemptCount,
    required this.updatedAt,
    required this.createdAt,
    this.providerMessageId,
    this.lastError,
    this.nextRetryAt,
  });

  final String id;
  final String notificationId;
  final String channel;
  final String status;
  final int attemptCount;
  final String? providerMessageId;
  final String? lastError;
  final DateTime? nextRetryAt;
  final DateTime updatedAt;
  final DateTime createdAt;

  factory NotificationDeliveryRecord.fromJson(Map<String, dynamic> json) {
    return NotificationDeliveryRecord(
      id: json['id'] as String,
      notificationId: json['notification_id'] as String,
      channel: json['channel'] as String,
      status: json['status'] as String,
      attemptCount: (json['attempt_count'] as num).toInt(),
      providerMessageId: json['provider_message_id'] as String?,
      lastError: json['last_error'] as String?,
      nextRetryAt: json['next_retry_at'] != null
          ? DateTime.parse(json['next_retry_at'] as String)
          : null,
      updatedAt: DateTime.parse(json['updated_at'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}
