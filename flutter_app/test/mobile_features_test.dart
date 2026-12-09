import 'package:docflow_flutter/core/navigation/deep_link_router.dart';
import 'package:docflow_flutter/features/notifications/data/notification_models.dart';
import 'package:docflow_flutter/features/requests/data/request_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses request and document deep links', () {
    final request = DeepLinkTarget.parse(
      Uri.parse('https://app.example.com/requests/42'),
    );
    final documents = DeepLinkTarget.parse(
      Uri.parse('https://app.example.com/requests/42/documents'),
    );

    expect(request?.requestId, 42);
    expect(request?.openDocuments, false);
    expect(documents?.requestId, 42);
    expect(documents?.openDocuments, true);
  });

  test(
    'parses request deep links delivered through a universal-link fragment',
    () {
      final target = DeepLinkTarget.parse(
        Uri.parse('https://app.example.com/#/requests/84/documents'),
      );

      expect(target?.requestId, 84);
      expect(target?.openDocuments, true);
    },
  );

  test('merges paginated request and notification pages', () {
    final requestPage = RequestPage.fromJson({
      'count': 2,
      'next': 'https://app.example.com/api/requests/?page=2',
      'previous': null,
      'results': [_requestJson(1)],
    });
    final nextRequestPage = RequestPage.fromJson({
      'count': 2,
      'next': null,
      'previous': 'https://app.example.com/api/requests/?page=1',
      'results': [_requestJson(2)],
    });
    final notifications = NotificationPage.fromJson({
      'count': 2,
      'unread_count': 1,
      'next': 'https://app.example.com/api/notifications/?page=2',
      'previous': null,
      'results': [_notificationJson(1)],
    });
    final nextNotifications = NotificationPage.fromJson({
      'count': 2,
      'unread_count': 1,
      'next': null,
      'previous': 'https://app.example.com/api/notifications/?page=1',
      'results': [_notificationJson(2)],
    });

    expect(requestPage.nextPage, 2);
    expect(requestPage.append(nextRequestPage).results, hasLength(2));
    expect(notifications.nextPage, 2);
    expect(notifications.append(nextNotifications).results, hasLength(2));
  });
}

Map<String, dynamic> _requestJson(int id) {
  return {
    'id': id,
    'request_number': 'REQ-$id',
    'title': 'Request $id',
    'category': 'GENERAL',
    'priority': 'MEDIUM',
    'status': 'DRAFT',
  };
}

Map<String, dynamic> _notificationJson(int id) {
  return {
    'id': id,
    'notification_type': 'INFO',
    'title': 'Notification $id',
    'message': 'Message $id',
    'is_read': false,
  };
}
