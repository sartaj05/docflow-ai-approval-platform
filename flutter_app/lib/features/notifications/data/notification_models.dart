class NotificationPage {
  const NotificationPage({
    required this.count,
    required this.unreadCount,
    required this.next,
    required this.previous,
    required this.results,
  });

  final int count;
  final int unreadCount;
  final String? next;
  final String? previous;
  final List<AppNotification> results;

  bool get hasNext => next != null;

  int get nextPage => _pageFromUrl(next) ?? 2;

  NotificationPage append(NotificationPage page) {
    return NotificationPage(
      count: page.count,
      unreadCount: page.unreadCount,
      next: page.next,
      previous: previous,
      results: [...results, ...page.results],
    );
  }

  factory NotificationPage.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return NotificationPage(
      count: _asInt(json['count']),
      unreadCount: _asInt(json['unread_count']),
      next: _asNullableString(json['next']),
      previous: _asNullableString(json['previous']),
      results: rawResults is List
          ? rawResults
                .whereType<Map<String, dynamic>>()
                .map(AppNotification.fromJson)
                .toList(growable: false)
          : const <AppNotification>[],
    );
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.notificationType,
    required this.title,
    required this.message,
    required this.targetUrl,
    required this.objectType,
    required this.objectId,
    required this.isRead,
    required this.readAt,
    required this.actorName,
    required this.createdAt,
  });

  final int id;
  final String notificationType;
  final String title;
  final String message;
  final String targetUrl;
  final String objectType;
  final String objectId;
  final bool isRead;
  final DateTime? readAt;
  final String? actorName;
  final DateTime? createdAt;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: _asInt(json['id']),
      notificationType: _asString(json['notification_type']),
      title: _asString(json['title']),
      message: _asString(json['message']),
      targetUrl: _asString(json['target_url']),
      objectType: _asString(json['object_type']),
      objectId: _asString(json['object_id']),
      isRead: json['is_read'] == true,
      readAt: _asDateTime(json['read_at']),
      actorName: _asNullableString(json['actor_name']),
      createdAt: _asDateTime(json['created_at']),
    );
  }

  AppNotification copyWith({bool? isRead, DateTime? readAt}) {
    return AppNotification(
      id: id,
      notificationType: notificationType,
      title: title,
      message: message,
      targetUrl: targetUrl,
      objectType: objectType,
      objectId: objectId,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      actorName: actorName,
      createdAt: createdAt,
    );
  }
}

class NotificationUpdates {
  const NotificationUpdates({
    required this.unreadCount,
    required this.latestId,
    required this.latestCreatedAt,
    required this.hasNew,
    required this.notifications,
  });

  final int unreadCount;
  final int? latestId;
  final DateTime? latestCreatedAt;
  final bool hasNew;
  final List<AppNotification> notifications;

  factory NotificationUpdates.fromJson(Map<String, dynamic> json) {
    final rawNotifications = json['notifications'];
    return NotificationUpdates(
      unreadCount: _asInt(json['unread_count']),
      latestId: _asNullableInt(json['latest_id']),
      latestCreatedAt: _asDateTime(json['latest_created_at']),
      hasNew: json['has_new'] == true,
      notifications: rawNotifications is List
          ? rawNotifications
                .whereType<Map<String, dynamic>>()
                .map(AppNotification.fromJson)
                .toList(growable: false)
          : const <AppNotification>[],
    );
  }
}

class NotificationDelivery {
  const NotificationDelivery({
    required this.id,
    required this.channel,
    required this.status,
    required this.notificationType,
    required this.subject,
    required this.recipientEmail,
    required this.retryCount,
    required this.maxRetries,
    required this.error,
    required this.createdAt,
    required this.lastAttemptAt,
    required this.sentAt,
  });

  final int id;
  final String channel;
  final String status;
  final String notificationType;
  final String subject;
  final String recipientEmail;
  final int retryCount;
  final int maxRetries;
  final String error;
  final DateTime? createdAt;
  final DateTime? lastAttemptAt;
  final DateTime? sentAt;

  bool get canRetry => status.toUpperCase() == 'FAILED' && retryCount < maxRetries;

  factory NotificationDelivery.fromJson(Map<String, dynamic> json) {
    return NotificationDelivery(
      id: _asInt(json['id']),
      channel: _asString(json['channel']),
      status: _asString(json['status']),
      notificationType: _asString(json['notification_type']),
      subject: _asString(json['subject']),
      recipientEmail: _asString(json['recipient_email']),
      retryCount: _asInt(json['retry_count']),
      maxRetries: _asInt(json['max_retries']),
      error: _asString(json['error']),
      createdAt: _asDateTime(json['created_at']),
      lastAttemptAt: _asDateTime(json['last_attempt_at']),
      sentAt: _asDateTime(json['sent_at']),
    );
  }
}

class NotificationDeliveryPage {
  const NotificationDeliveryPage({
    required this.count,
    required this.next,
    required this.results,
  });

  final int count;
  final String? next;
  final List<NotificationDelivery> results;

  factory NotificationDeliveryPage.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return NotificationDeliveryPage(
      count: _asInt(json['count']),
      next: _asNullableString(json['next']),
      results: rawResults is List
          ? rawResults
                .whereType<Map<String, dynamic>>()
                .map(NotificationDelivery.fromJson)
                .toList(growable: false)
          : const <NotificationDelivery>[],
    );
  }
}

class NotificationPreferences {
  const NotificationPreferences({required this.values});

  final Map<String, bool> values;

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    return NotificationPreferences(
      values: {
        for (final entry in json.entries)
          if (entry.value is bool) entry.key: entry.value as bool,
      },
    );
  }

  bool get(String key) => values[key] ?? false;

  NotificationPreferences copyWith(String key, bool value) {
    return NotificationPreferences(values: {...values, key: value});
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

int? _pageFromUrl(String? value) {
  if (value == null) return null;
  return int.tryParse(Uri.parse(value).queryParameters['page'] ?? '');
}

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

String _asString(Object? value) => value is String ? value : '';

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
