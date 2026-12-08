import '../../../core/network/api_client.dart';
import 'notification_models.dart';

class NotificationsRepository {
  const NotificationsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<NotificationPage> fetchNotifications({
    String status = 'all',
    String? notificationType,
  }) async {
    final response = await apiClient.fetchNotifications(
      token: token,
      status: status,
      notificationType: notificationType,
    );
    return NotificationPage.fromJson(response);
  }

  Future<NotificationUpdates> fetchUpdates({DateTime? since}) async {
    final response = await apiClient.fetchNotificationUpdates(
      token: token,
      since: since,
    );
    return NotificationUpdates.fromJson(response);
  }

  Future<AppNotification> markRead(int notificationId) async {
    final response = await apiClient.markNotificationRead(
      token: token,
      notificationId: notificationId,
    );
    return AppNotification.fromJson(response);
  }

  Future<int> markAllRead() async {
    final response = await apiClient.markAllNotificationsRead(token);
    final value = response['marked_read'];
    return value is int ? value : int.tryParse('$value') ?? 0;
  }

  Future<NotificationPreferences> fetchPreferences() async {
    final response = await apiClient.fetchNotificationPreferences(token);
    return NotificationPreferences.fromJson(response);
  }

  Future<NotificationPreferences> updatePreferences(
    Map<String, dynamic> payload,
  ) async {
    final response = await apiClient.updateNotificationPreferences(
      token: token,
      payload: payload,
    );
    return NotificationPreferences.fromJson(response);
  }
}
