import 'dart:async';
import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/approvals/data/approvals_repository.dart';
import 'package:docflow_flutter/features/approvals/presentation/approval_inbox_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  testWidgets('opens an assigned step and approves it', (tester) async {
    var approved = false;
    final repository = ApprovalsRepository(
      apiClient: ApiClient(
        client: _FakeHttpClient((request) {
          if (request.url.path.endsWith('/inbox/')) {
            return http.Response(
              jsonEncode(approved ? [] : [_inboxJson()]),
              200,
            );
          }
          if (request.url.path.endsWith('/approve/')) {
            approved = true;
            expect(jsonDecode((request as http.Request).body), {'comment': ''});
            return http.Response(
              jsonEncode({
                'step_id': 12,
                'request_id': 42,
                'step_status': 'APPROVED',
                'request_status': 'APPROVED',
                'comment': '',
                'is_final': true,
              }),
              200,
            );
          }
          throw StateError('Unexpected endpoint: ${request.url}');
        }),
        baseUrl: 'http://localhost/api/v1',
      ),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ApprovalInboxPage(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Approval inbox'), findsOneWidget);
    expect(find.text('REQ-00042'), findsOneWidget);
    expect(find.text('Laptop purchase'), findsOneWidget);

    await tester.tap(find.text('Laptop purchase'));
    await tester.pumpAndSettle();
    expect(find.text('Approve'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(find.text('Approve request?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Approve').last);
    await tester.pumpAndSettle();

    expect(approved, isTrue);
    expect(find.text('Inbox is clear'), findsOneWidget);
  });
}

Map<String, dynamic> _inboxJson() {
  return {
    'id': 12,
    'request_id': 42,
    'request_number': 'REQ-00042',
    'request_title': 'Laptop purchase',
    'request_status': 'IN_REVIEW',
    'step_order': 1,
    'role_required': 'APPROVER',
    'status': 'PENDING',
    'due_at': '2026-12-10T09:00:00Z',
    'is_overdue': false,
    'created_at': '2026-12-08T09:00:00Z',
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
