import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/notifications/data/notifications_repository.dart';
import 'package:docflow_flutter/features/notifications/presentation/notifications_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test(
    'loads notification list with backend filters and unread count',
    () async {
      final client = _FakeHttpClient((request) {
        expect(request.method, 'GET');
        expect(request.url.path, '/api/v1/notifications/');
        expect(request.url.queryParameters, {
          'status': 'unread',
          'notification_type': 'REQUEST_ASSIGNED',
          'page': '2',
        });
        expect(request.headers['authorization'], 'Token session-token');
        return http.Response(
          jsonEncode({
            'count': 1,
            'unread_count': 3,
            'results': [
              {
                'id': 8,
                'notification_type': 'REQUEST_ASSIGNED',
                'title': 'Approval assigned',
                'message': 'Review REQ-00042.',
                'target_url': '/requests/42/',
                'object_type': 'DocumentRequest',
                'object_id': '42',
                'is_read': false,
                'read_at': null,
                'actor_name': 'Asha',
                'created_at': '2026-12-08T09:00:00Z',
              },
            ],
          }),
          200,
        );
      });
      final apiClient = ApiClient(
        client: client,
        baseUrl: 'http://localhost/api/v1',
      );

      final result = await apiClient.fetchNotifications(
        token: 'session-token',
        status: 'unread',
        notificationType: 'REQUEST_ASSIGNED',
        page: 2,
      );

      expect(result['unread_count'], 3);
      expect((result['results'] as List).single['id'], 8);
    },
  );

  test(
    'uses notification updates, read-all, and preferences endpoints',
    () async {
      final calls = <String>[];
      final client = _FakeHttpClient((request) {
        calls.add('${request.method} ${request.url.path}');
        expect(request.headers['authorization'], 'Token session-token');
        if (request.url.path.endsWith('/updates/')) {
          expect(
            request.url.queryParameters['since'],
            '2026-12-08T09:00:00.000Z',
          );
          return http.Response(
            jsonEncode({
              'unread_count': 2,
              'latest_id': 9,
              'latest_created_at': '2026-12-08T09:01:00Z',
              'has_new': true,
              'notifications': [],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/read-all/')) {
          return http.Response(jsonEncode({'marked_read': 2}), 200);
        }
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode({'in_app_enabled': true, 'email_enabled': false}),
            200,
          );
        }
        expect(request.headers['content-type'], 'application/json');
        expect(jsonDecode((request as http.Request).body), {
          'email_enabled': true,
        });
        return http.Response(
          jsonEncode({'in_app_enabled': true, 'email_enabled': true}),
          200,
        );
      });
      final apiClient = ApiClient(
        client: client,
        baseUrl: 'http://localhost/api/v1',
      );

      final updates = await apiClient.fetchNotificationUpdates(
        token: 'session-token',
        since: DateTime.utc(2026, 12, 8, 9),
      );
      final marked = await apiClient.markAllNotificationsRead('session-token');
      final preferences = await apiClient.fetchNotificationPreferences(
        'session-token',
      );
      final updated = await apiClient.updateNotificationPreferences(
        token: 'session-token',
        payload: {'email_enabled': true},
      );

      expect(updates['has_new'], true);
      expect(marked['marked_read'], 2);
      expect(preferences['email_enabled'], false);
      expect(updated['email_enabled'], true);
      expect(calls, [
        'GET /api/v1/notifications/updates/',
        'POST /api/v1/notifications/read-all/',
        'GET /api/v1/notifications/preferences/',
        'PATCH /api/v1/notifications/preferences/',
      ]);
    },
  );

  testWidgets('renders notification center with unread state and filters', (
    tester,
  ) async {
    final client = _FakeHttpClient((request) {
      expect(request.url.path, '/api/v1/notifications/');
      return http.Response(
        jsonEncode({
          'count': 1,
          'unread_count': 1,
          'results': [
            {
              'id': 8,
              'notification_type': 'REQUEST_ASSIGNED',
              'title': 'Approval assigned',
              'message': 'Review REQ-00042.',
              'target_url': '',
              'object_type': '',
              'object_id': '',
              'is_read': false,
              'read_at': null,
              'actor_name': null,
              'created_at': '2026-12-08T09:00:00Z',
            },
          ],
        }),
        200,
      );
    });
    final repository = NotificationsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NotificationsPage(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('1 unread'), findsOneWidget);
    expect(find.text('Approval assigned'), findsOneWidget);
    expect(find.text('Read status'), findsOneWidget);
    expect(find.text('Notification type'), findsOneWidget);
    expect(find.text('Mark read'), findsOneWidget);
  });
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);

  final http.Response Function(http.BaseRequest request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = _handler(request);
    return http.StreamedResponse(
      Stream<List<int>>.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}
