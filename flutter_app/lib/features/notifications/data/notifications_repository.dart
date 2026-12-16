import '../../../core/network/api_client.dart';
import '../../../core/storage/offline_json_cache.dart';
import 'notification_models.dart';

class NotificationsRepository {
  const NotificationsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;
  static final OfflineJsonCache _cache = OfflineJsonCache();

  Future<NotificationPage> fetchNotifications({
    String status = 'all',
    String? notificationType,
    int page = 1,
  }) async {
    final cacheKey = [
      'docflow.notifications',
      token,
      status,
      notificationType ?? '',
      page,
    ].join(':');
    try {
      final response = await apiClient.fetchNotifications(
        token: token,
        status: status,
        notificationType: notificationType,
        page: page,
      );
      await _cache.write(cacheKey, response);
      return NotificationPage.fromJson(response);
    } catch (_) {
      final cached = await _cache.read(cacheKey);
      if (cached != null) return NotificationPage.fromJson(cached);
      rethrow;
    }
  }

  Future<NotificationUpdates> fetchUpdates({DateTime? since}) async {
    final response = await apiClient.fetchNotificationUpdates(
      token: token,
      since: since,
    );
    return NotificationUpdates.fromJson(response);
  }

  Future<NotificationDeliveryPage> fetchDeliveryHistory({
    String? status,
    int page = 1,
  }) async {
    final response = await apiClient.fetchNotificationDeliveries(
      token: token,
      status: status,
      page: page,
    );
    return NotificationDeliveryPage.fromJson(response);
  }

  Future<NotificationDelivery> retryDelivery(int deliveryId) async {
    final response = await apiClient.retryNotificationDelivery(
      token: token,
      deliveryId: deliveryId,
    );
    return NotificationDelivery.fromJson(response);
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
