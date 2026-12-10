import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/dashboard/presentation/dashboard_page.dart';
import 'package:docflow_flutter/features/notifications/data/notifications_repository.dart';
import 'package:docflow_flutter/features/reports/data/reports_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  testWidgets('renders role-scoped live dashboard metrics', (tester) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/reports/summary/') {
        return http.Response(
          jsonEncode({
            'summary': {
              'total_requests': 12,
              'submitted_count': 2,
              'in_review_count': 3,
              'approved_count': 5,
            },
          }),
          200,
        );
      }
      expect(request.url.path, '/api/v1/notifications/');
      expect(request.url.queryParameters['status'], 'unread');
      return http.Response(jsonEncode({'count': 4, 'unread_count': 4}), 200);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardPage(
            reportsRepository: ReportsRepository(
              apiClient: apiClient,
              token: 'session-token',
            ),
            notificationsRepository: NotificationsRepository(
              apiClient: apiClient,
              token: 'session-token',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Live workspace overview'), findsOneWidget);
    expect(find.text('Live data'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    // Pending approvals (2 submitted + 3 in review) and approved requests
    // both resolve to five in this fixture.
    expect(find.text('5'), findsNWidgets(2));
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Request status mix'), findsOneWidget);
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
