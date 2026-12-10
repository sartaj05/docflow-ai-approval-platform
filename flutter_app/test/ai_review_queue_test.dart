import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/documents/data/documents_repository.dart';
import 'package:docflow_flutter/features/documents/presentation/ai_review_queue_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads the global AI review queue and submits a decision', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.method == 'GET') {
        expect(request.url.path, '/api/v1/ai-review/queue/');
        return http.Response(jsonEncode([_queueItem]), 200);
      }
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/ai-review/7/decision/');
      expect(jsonDecode((request as http.Request).body), {
        'decision': 'approve',
        'note': 'Looks correct',
      });
      return http.Response(
        jsonEncode({..._queueItem, 'ai_review_status': 'APPROVED'}),
        200,
      );
    });
    final repository = DocumentsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final items = await repository.fetchAiReviewQueue();
    final reviewed = await repository.decideAiReview(
      attachmentId: 7,
      decision: 'approve',
      note: 'Looks correct',
    );

    expect(items.single.filename, 'invoice.png');
    expect(items.single.aiConfidence, 0.62);
    expect(reviewed.aiReviewStatus, 'APPROVED');
  });

  testWidgets('renders pending review details and refreshes after approval', (
    tester,
  ) async {
    var queueCalls = 0;
    final client = _FakeHttpClient((request) {
      if (request.method == 'GET') {
        queueCalls += 1;
        return http.Response(
          jsonEncode(queueCalls == 1 ? [_queueItem] : []),
          200,
        );
      }
      expect(request.url.path, '/api/v1/ai-review/7/decision/');
      expect(jsonDecode((request as http.Request).body)['decision'], 'approve');
      return http.Response(
        jsonEncode({..._queueItem, 'ai_review_status': 'APPROVED'}),
        200,
      );
    });
    final repository = DocumentsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(home: AIReviewQueuePage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Human review queue'), findsOneWidget);
    expect(find.text('invoice.png'), findsOneWidget);
    expect(find.text('Review result'), findsNothing);

    await tester.tap(find.text('invoice.png'));
    await tester.pumpAndSettle();
    expect(find.text('Invoice summary'), findsOneWidget);
    expect(find.text('Review result'), findsOneWidget);

    await tester.tap(find.text('Review result'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Reviewed by auditor');
    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();

    expect(find.text('No AI results are waiting for review.'), findsOneWidget);
    expect(find.text('AI result approved.'), findsOneWidget);
  });
}

const _queueItem = <String, dynamic>{
  'id': 7,
  'request_id': 42,
  'request_number': 'REQ-00042',
  'filename': 'invoice.png',
  'ai_confidence': 0.62,
  'ai_review_status': 'PENDING',
  'ai_summary': 'Invoice summary',
  'ai_category': 'PURCHASE',
  'ai_extracted_data': {'total': '1250.00'},
  'risk_level': 'MEDIUM',
  'risk_notes': 'Verify the total amount.',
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
