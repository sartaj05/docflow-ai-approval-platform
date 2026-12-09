import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/search/data/search_repository.dart';
import 'package:docflow_flutter/features/search/presentation/search_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('searches with filters and loads suggestions', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.url.path == '/api/v1/search/') {
        expect(request.url.queryParameters, {
          'q': 'laptop',
          'search_type': 'requests',
          'status': 'APPROVED',
          'risk_level': 'HIGH',
          'date_from': '2026-12-01',
        });
        return http.Response(
          jsonEncode({
            'query': 'laptop',
            'search_type': 'requests',
            'requests': [
              {
                'id': 42,
                'request_number': 'REQ-00042',
                'title': 'Laptop purchase',
                'status': 'APPROVED',
                'risk_level': 'HIGH',
                'department': 'Finance',
                'created_at': '2026-12-08T09:00:00Z',
              },
            ],
            'users': [],
            'departments': [],
            'documents': [],
            'audit_logs': [],
            'counts': {
              'requests': 1,
              'users': 0,
              'departments': 0,
              'documents': 0,
              'audit_logs': 0,
              'total': 1,
            },
          }),
          200,
        );
      }
      expect(request.url.path, '/api/v1/search/suggestions/');
      expect(request.url.queryParameters['q'], 'lap');
      return http.Response(
        jsonEncode({
          'suggestions': [
            {
              'id': 42,
              'request_number': 'REQ-00042',
              'title': 'Laptop purchase',
              'status': 'APPROVED',
            },
          ],
        }),
        200,
      );
    });
    final repository = SearchRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final suggestions = await repository.suggestions('lap');
    final results = await repository.search(
      query: 'laptop',
      searchType: 'requests',
      status: 'APPROVED',
      riskLevel: 'HIGH',
      dateFrom: '2026-12-01',
    );

    expect(suggestions.single['request_number'], 'REQ-00042');
    expect(results.requests.single['title'], 'Laptop purchase');
  });

  test('uses saved filter list, create, and delete endpoints', () async {
    final calls = <String>[];
    final client = _FakeHttpClient((request) {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['authorization'], 'Token session-token');
      if (request.method == 'GET') {
        return http.Response(
          jsonEncode([
            {
              'id': 5,
              'name': 'High risk approvals',
              'filters': {'q': 'laptop', 'risk_level': 'HIGH'},
              'is_shared': false,
              'created_at': '2026-12-08T09:00:00Z',
              'updated_at': '2026-12-08T09:00:00Z',
            },
          ]),
          200,
        );
      }
      if (request.method == 'POST') {
        expect(jsonDecode((request as http.Request).body), {
          'name': 'High risk approvals',
          'filters': {'q': 'laptop', 'risk_level': 'HIGH'},
          'is_shared': false,
        });
        return http.Response(
          jsonEncode({
            'id': 5,
            'name': 'High risk approvals',
            'filters': {'q': 'laptop', 'risk_level': 'HIGH'},
            'is_shared': false,
          }),
          201,
        );
      }
      expect(request.method, 'DELETE');
      return http.Response('', 204);
    });
    final repository = SearchRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final filters = await repository.fetchSavedFilters();
    final created = await repository.createSavedFilter(
      name: 'High risk approvals',
      filters: {'q': 'laptop', 'risk_level': 'HIGH'},
    );
    await repository.deleteSavedFilter(created.id);

    expect(filters.single.name, 'High risk approvals');
    expect(calls, [
      'GET /api/v1/search/saved-filters/',
      'POST /api/v1/search/saved-filters/',
      'DELETE /api/v1/search/saved-filters/5/',
    ]);
  });

  testWidgets('renders search controls and result sections', (tester) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/search/saved-filters/') {
        return http.Response(jsonEncode([]), 200);
      }
      if (request.url.path == '/api/v1/search/suggestions/') {
        return http.Response(jsonEncode({'suggestions': []}), 200);
      }
      expect(request.url.path, '/api/v1/search/');
      return http.Response(
        jsonEncode({
          'query': 'laptop',
          'search_type': 'all',
          'requests': [
            {
              'request_number': 'REQ-00042',
              'title': 'Laptop purchase',
              'status': 'APPROVED',
            },
          ],
          'users': [],
          'departments': [],
          'documents': [],
          'audit_logs': [],
          'counts': {
            'requests': 1,
            'users': 0,
            'departments': 0,
            'documents': 0,
            'audit_logs': 0,
            'total': 1,
          },
        }),
        200,
      );
    });
    final repository = SearchRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SearchPage(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'laptop');
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.text('Search'), findsAtLeastNWidgets(1));
    expect(find.text('Saved filters'), findsOneWidget);
    expect(find.textContaining('REQ-00042'), findsOneWidget);
    expect(find.text('Laptop purchase'), findsOneWidget);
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
