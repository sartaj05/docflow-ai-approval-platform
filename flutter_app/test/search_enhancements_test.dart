import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/search/data/search_repository.dart';
import 'package:docflow_flutter/features/search/presentation/search_enhancements_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads semantic results and manages search alerts', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/search/semantic/') {
        expect(request.url.queryParameters, {'q': 'supplier payment'});
        return http.Response(jsonEncode(_semanticResults), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/search/alerts/') {
        return http.Response(jsonEncode([_alert]), 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/search/alerts/') {
        expect(jsonDecode((request as http.Request).body), {
          'name': 'Finance documents',
          'query': 'supplier payment',
          'filters': {},
          'frequency': 'HOURLY',
        });
        return http.Response(jsonEncode(_alert), 201);
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/search/alerts/5/') {
        expect(jsonDecode((request as http.Request).body), {
          'is_active': false,
        });
        return http.Response(jsonEncode({..._alert, 'is_active': false}), 200);
      }
      if (request.method == 'DELETE' &&
          request.url.path == '/api/v1/search/alerts/5/') {
        return http.Response('', 204);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = SearchRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final results = await repository.semanticSearch(query: 'supplier payment');
    final alerts = await repository.fetchAlerts();
    final created = await repository.createAlert(
      name: 'Finance documents',
      query: 'supplier payment',
      frequency: 'HOURLY',
    );
    final paused = await repository.updateAlert(alertId: 5, isActive: false);
    await repository.deleteAlert(5);

    expect(results.results.single.filename, 'invoice.txt');
    expect(results.results.single.score, 1.0);
    expect(alerts.single.frequency, 'DAILY');
    expect(created.name, 'Finance documents');
    expect(paused.isActive, isFalse);
  });

  testWidgets('renders semantic search results and alert controls', (
    tester,
  ) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/search/alerts/') {
        return http.Response(jsonEncode([_alert]), 200);
      }
      if (request.url.path == '/api/v1/search/semantic/') {
        return http.Response(jsonEncode(_semanticResults), 200);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = SearchRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(home: SearchEnhancementsPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Semantic search & alerts'), findsNWidgets(2));
    expect(find.text('Finance documents'), findsOneWidget);
    expect(find.text('New alert'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'supplier payment');
    await tester.tap(find.text('Search documents'));
    await tester.pumpAndSettle();

    expect(find.text('invoice.txt'), findsOneWidget);
    expect(find.text('REQ-00042 · supplier, payment'), findsOneWidget);
  });
}

const _semanticResults = <String, dynamic>{
  'query': 'supplier payment',
  'results': [
    {
      'id': 7,
      'filename': 'invoice.txt',
      'request_id': 42,
      'request_number': 'REQ-00042',
      'score': 1.0,
      'matched_terms': ['supplier', 'payment'],
      'created_at': '2026-12-10T09:30:00Z',
    },
  ],
};

const _alert = <String, dynamic>{
  'id': 5,
  'name': 'Finance documents',
  'query': 'supplier payment',
  'filters': {},
  'frequency': 'DAILY',
  'is_active': true,
  'last_run_at': null,
  'last_notified_at': null,
  'created_at': '2026-12-10T09:30:00Z',
};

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
