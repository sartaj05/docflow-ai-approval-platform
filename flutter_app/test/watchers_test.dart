import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/requests/data/requests_repository.dart';
import 'package:docflow_flutter/features/requests/presentation/watch_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('uses the request watch and preference endpoints', () async {
    final calls = <String>[];
    final client = _FakeHttpClient((request) {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['authorization'], 'Token session-token');
      if (request.url.path.endsWith('/watch/')) {
        expect(jsonDecode((request as http.Request).body), {'watching': true});
        return http.Response(
          jsonEncode({
            'request_id': 42,
            'watching': true,
            'active_watcher_count': 2,
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/watchers/')) {
        return http.Response(
          jsonEncode([
            {
              'user_id': 7,
              'name': 'Asha Singh',
              'username': 'asha',
              'role': 'STAFF',
              'since': '2026-12-08T09:00:00Z',
            },
          ]),
          200,
        );
      }
      if (request.method == 'GET') {
        expect(request.url.path, '/api/v1/requests/42/watch/preferences/');
        return http.Response(
          jsonEncode({
            'receive_comment_notifications': true,
            'receive_document_notifications': false,
          }),
          200,
        );
      }
      expect(request.url.path, '/api/v1/requests/42/watch/preferences/');
      expect(request.headers['content-type'], 'application/json');
      expect(jsonDecode((request as http.Request).body), {
        'receive_document_notifications': true,
      });
      return http.Response(
        jsonEncode({
          'receive_comment_notifications': true,
          'receive_document_notifications': true,
        }),
        200,
      );
    });
    final repository = RequestsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final state = await repository.setWatching(requestId: 42, watching: true);
    final watchers = await repository.fetchWatchers(42);
    final preferences = await repository.fetchWatchPreferences(42);
    final updated = await repository.updateWatchPreferences(
      requestId: 42,
      payload: {'receive_document_notifications': true},
    );

    expect(state.watching, true);
    expect(watchers.single.userId, 7);
    expect(preferences.get('receive_document_notifications'), false);
    expect(updated.get('receive_document_notifications'), true);
    expect(calls, [
      'POST /api/v1/requests/42/watch/',
      'GET /api/v1/requests/42/watchers/',
      'GET /api/v1/requests/42/watch/preferences/',
      'PATCH /api/v1/requests/42/watch/preferences/',
    ]);
  });

  testWidgets('renders watcher state and preferences action', (tester) async {
    final client = _FakeHttpClient((request) {
      expect(request.url.path, '/api/v1/requests/42/watchers/');
      return http.Response(
        jsonEncode([
          {
            'user_id': 7,
            'name': 'Asha Singh',
            'username': 'asha',
            'role': 'STAFF',
            'since': '2026-12-08T09:00:00Z',
          },
        ]),
        200,
      );
    });
    final repository = RequestsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RequestWatchCard(
            repository: repository,
            requestId: 42,
            currentUserId: 7,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Request watchers'), findsOneWidget);
    expect(find.text('Stop watching'), findsOneWidget);
    expect(find.text('Notification preferences'), findsOneWidget);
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
