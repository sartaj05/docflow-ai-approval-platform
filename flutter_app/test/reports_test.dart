import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/reports/data/reports_repository.dart';
import 'package:docflow_flutter/features/reports/presentation/reports_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('fetches report summary with backend filters', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/reports/summary/');
      expect(request.url.queryParameters, {
        'q': 'laptop',
        'status': 'APPROVED',
        'category': 'PURCHASE',
        'priority': 'HIGH',
        'risk_level': 'HIGH',
        'department': '4',
        'date_from': '2026-12-01',
        'date_to': '2026-12-08',
      });
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response(
        jsonEncode({
          'summary': {'total_requests': 2},
          'departments': [],
          'risk_levels': [],
          'turnaround': {},
          'sla': {},
          'risk_trends': {},
        }),
        200,
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.fetchReportSummary(
      token: 'session-token',
      filters: {
        'q': 'laptop',
        'status': 'APPROVED',
        'category': 'PURCHASE',
        'priority': 'HIGH',
        'risk_level': 'HIGH',
        'department': '4',
        'date_from': '2026-12-01',
        'date_to': '2026-12-08',
      },
    );

    expect(result['summary'], isA<Map<String, dynamic>>());
  });

  test('downloads the filtered analytics CSV through token auth', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/reports/analytics.csv');
      expect(request.url.queryParameters, {'status': 'APPROVED'});
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response.bytes(
        utf8.encode('Metric,Value\nCompleted requests,2\n'),
        200,
        headers: {'content-type': 'text/csv'},
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final response = await apiClient.downloadReportCsv(
      token: 'session-token',
      reportPath: 'reports/analytics.csv',
      filters: {'status': 'APPROVED'},
    );

    expect(response.body, contains('Completed requests'));
  });

  testWidgets('renders responsive reports metrics and filter controls', (
    tester,
  ) async {
    final client = _FakeHttpClient((request) {
      expect(request.url.path, '/api/v1/reports/summary/');
      return http.Response(
        jsonEncode({
          'summary': {
            'total_requests': 12,
            'draft_count': 2,
            'submitted_count': 1,
            'in_review_count': 3,
            'approved_count': 5,
            'rejected_count': 1,
            'cancelled_count': 0,
            'high_risk_count': 2,
            'medium_risk_count': 3,
            'low_risk_count': 5,
            'pending_risk_count': 2,
          },
          'departments': [
            {
              'department__id': 4,
              'department__name': 'Finance',
              'total': 7,
              'approved': 4,
              'rejected': 1,
              'in_review': 2,
              'high_risk': 1,
            },
          ],
          'risk_levels': [
            {'risk_level': 'HIGH', 'total': 2},
            {'risk_level': 'LOW', 'total': 5},
          ],
          'turnaround': {
            'completed_count': 6,
            'approved_count': 5,
            'rejected_count': 1,
            'average_hours': 12.5,
            'median_hours': 10,
          },
          'sla': {
            'total_steps': 10,
            'breached_steps': 2,
            'pending_breaches': 1,
            'escalated_steps': 1,
            'breach_rate': 20,
            'department_rows': [],
          },
          'risk_trends': {
            'labels': ['Nov 2026', 'Dec 2026'],
            'high': [1, 2],
            'medium': [2, 3],
            'low': [4, 5],
            'pending': [1, 2],
          },
        }),
        200,
      );
    });
    final repository = ReportsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ReportsPage(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Reports dashboard'), findsOneWidget);
    expect(find.text('Total requests'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Approval turnaround'), findsOneWidget);
    expect(find.text('SLA performance'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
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
