import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/audit/data/audit_repository.dart';
import 'package:docflow_flutter/features/audit/presentation/audit_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('fetches audit logs with the backend filters', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/audit-logs/');
      expect(request.url.queryParameters, {
        'page': '2',
        'action': 'APPROVED',
        'date_from': '2026-12-01',
        'date_to': '2026-12-10',
      });
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response(
        jsonEncode({'count': 1, 'next': null, 'previous': null, 'results': []}),
        200,
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.fetchAuditLogs(
      token: 'session-token',
      page: 2,
      action: 'APPROVED',
      dateFrom: '2026-12-01',
      dateTo: '2026-12-10',
    );

    expect(result['count'], 1);
  });

  test('preserves an invalid-chain response returned with HTTP 409', () async {
    final client = _FakeHttpClient((request) {
      expect(request.url.path, '/api/v1/audit-logs/verify/');
      return http.Response(
        jsonEncode({
          'valid': false,
          'algorithm': 'sha256',
          'checked': 7,
          'broken_audit_log_id': 42,
        }),
        409,
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.verifyAuditChain('session-token');

    expect(result['valid'], isFalse);
    expect(result['broken_audit_log_id'], 42);
  });

  testWidgets('renders audit events and responsive controls', (tester) async {
    final client = _FakeHttpClient((request) {
      expect(request.url.path, '/api/v1/audit-logs/');
      return http.Response(
        jsonEncode({
          'count': 1,
          'next': null,
          'previous': null,
          'results': [
            {
              'id': 42,
              'action': 'APPROVED',
              'model_name': 'ApprovalRequest',
              'object_id': '18',
              'message': 'Request was approved.',
              'actor': 'Asha Admin',
              'created_at': '2026-12-10T09:30:00Z',
              'previous_hash': '',
              'event_hash': 'abc123',
            },
          ],
        }),
        200,
      );
    });
    final repository = AuditRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AuditPage(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Audit logs'), findsOneWidget);
    expect(find.text('Verify chain'), findsOneWidget);
    expect(find.text('Export CSV'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Request was approved.'), findsNothing);

    await tester.tap(find.text('Approved'));
    await tester.pumpAndSettle();
    expect(find.text('Request was approved.'), findsOneWidget);
    expect(find.text('abc123'), findsOneWidget);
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
