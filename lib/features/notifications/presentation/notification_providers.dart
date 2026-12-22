import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../../core/auth/auth_controller.dart';
import '../data/fcm_push_service.dart';
import '../data/notification_repository.dart';
import '../data/payslip_pdf_service.dart';
import '../domain/notification_models.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository(ref.watch(supabaseClientProvider)),
);

final payslipPdfServiceProvider = Provider<PayslipPdfService>(
  (ref) => PayslipPdfService(ref.watch(supabaseClientProvider)),
);

final fcmPushServiceProvider = Provider<FcmPushService>(
  (ref) => FcmPushService(ref.watch(supabaseClientProvider)),
);

final notificationsProvider = FutureProvider<List<AppNotification>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(notificationRepositoryProvider).fetchMyNotifications();
});

final unreadNotificationCountProvider = Provider<int>((ref) {
  final list = ref.watch(notificationsProvider).asData?.value;
  if (list == null) return 0;
  return list.where((n) => n.isUnread).length;
});

final notificationDeliveriesProvider =
    FutureProvider<List<NotificationDeliveryRecord>>((ref) async {
  if (ref.watch(activeSessionKeyProvider) == null) return const [];
  return ref.watch(notificationRepositoryProvider).fetchDeliveries();
});

void invalidateAllNotificationProviders(
  void Function(ProviderOrFamily) invalidate,
) {
  invalidate(notificationsProvider);
  invalidate(notificationDeliveriesProvider);
}
