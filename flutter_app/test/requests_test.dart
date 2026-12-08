import 'dart:async';
import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/requests/data/requests_repository.dart';
import 'package:docflow_flutter/features/requests/presentation/requests_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  testWidgets('renders the request list and opens request detail', (
    tester,
  ) async {
    final repository = RequestsRepository(
      apiClient: ApiClient(
        client: _FakeHttpClient((request) {
          if (request.url.path.endsWith('/requests/')) {
            return http.Response(
              jsonEncode({
                'count': 1,
                'next': null,
                'previous': null,
                'results': [_requestJson()],
              }),
              200,
            );
          }
          return http.Response(
            jsonEncode({
              ..._requestJson(),
              'description': 'Purchase a laptop for the design team.',
              'current_step': 1,
              'updated_at': '2026-12-08T10:30:00Z',
              'ai_summary': 'Laptop purchase request.',
              'ai_category': 'Hardware',
              'ai_extracted_data': {'amount': '1200'},
              'risk_notes': 'Requires manager review.',
              'organization_id': 1,
              'department_id': 2,
              'workflow_id': 3,
              'workflow_snapshot': {},
              'created_by_id': 4,
            }),
            200,
          );
        }),
        baseUrl: 'http://localhost/api/v1',
      ),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: RequestsPage(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('REQ-00042'), findsOneWidget);
    expect(find.text('Laptop purchase'), findsOneWidget);
    expect(find.text('In Review'), findsOneWidget);

    await tester.tap(find.text('Laptop purchase'));
    await tester.pumpAndSettle();

    expect(find.text('REQ-00042'), findsNWidgets(2));
    expect(find.text('Purchase a laptop for the design team.'), findsOneWidget);
    expect(find.text('Laptop purchase request.'), findsOneWidget);
  });

  testWidgets('allows the request creator to submit a draft', (tester) async {
    var submitCalled = false;
    final repository = RequestsRepository(
      apiClient: ApiClient(
        client: _FakeHttpClient((request) {
          if (request.url.path.endsWith('/submit/')) {
            submitCalled = true;
            return http.Response(
              jsonEncode({..._requestDetailJson(), 'status': 'SUBMITTED'}),
              200,
            );
          }
          return http.Response(jsonEncode(_requestDetailJson()), 200);
        }),
        baseUrl: 'http://localhost/api/v1',
      ),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: RequestDetailPage(
          repository: repository,
          requestId: 42,
          requestNumber: 'REQ-00042',
          currentUserId: 7,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Submit for approval'), findsOneWidget);
    await tester.tap(find.text('Submit for approval'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(submitCalled, isTrue);
    expect(find.text('Submitted'), findsNWidgets(2));
  });
}

Map<String, dynamic> _requestJson() {
  return {
    'id': 42,
    'request_number': 'REQ-00042',
    'title': 'Laptop purchase',
    'category': 'PURCHASE',
    'priority': 'HIGH',
    'status': 'IN_REVIEW',
    'risk_level': 'MEDIUM',
    'department_name': 'Design',
    'created_by_name': 'Staff User',
    'workflow_name': 'Standard purchase',
    'workflow_version': 2,
    'created_at': '2026-12-08T09:00:00Z',
    'submitted_at': '2026-12-08T09:15:00Z',
    'approved_at': null,
    'rejected_at': null,
  };
}

Map<String, dynamic> _requestDetailJson() {
  return {
    ..._requestJson(),
    'status': 'DRAFT',
    'description': 'Purchase a laptop for the design team.',
    'current_step': 0,
    'updated_at': '2026-12-08T10:30:00Z',
    'ai_summary': '',
    'ai_category': '',
    'ai_extracted_data': {},
    'risk_notes': '',
    'organization_id': 1,
    'department_id': 2,
    'workflow_id': 3,
    'workflow_snapshot': {},
    'created_by_id': 7,
  };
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
