import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/ai_governance/data/ai_governance_repository.dart';
import 'package:docflow_flutter/features/ai_governance/presentation/ai_governance_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads AI governance data and sends management actions', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/ai-governance/prompts/') {
        return http.Response(jsonEncode([_prompt]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/ai-governance/models/') {
        return http.Response(jsonEncode([_model]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/ai-governance/evaluations/') {
        return http.Response(jsonEncode([_evaluation]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/ai-governance/drift/') {
        expect(request.url.queryParameters, {'model_version': 'review-v2'});
        return http.Response(jsonEncode(_drift), 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/ai-governance/prompts/') {
        expect(jsonDecode((request as http.Request).body), {
          'name': 'invoice-review',
          'system_prompt': 'Review invoices.',
          'is_active': true,
        });
        return http.Response(jsonEncode(_prompt), 201);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/ai-governance/models/') {
        expect(jsonDecode((request as http.Request).body), {
          'provider': 'openai',
          'model_name': 'review-v2',
          'prompt_id': 3,
          'temperature': 0.2,
          'is_active': true,
        });
        return http.Response(jsonEncode(_model), 201);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/ai-governance/evaluations/9/feedback/') {
        expect(jsonDecode((request as http.Request).body), {
          'score': 0.9,
          'feedback': 'Looks correct.',
          'feedback_label': 'correct',
          'expected_category': 'FINANCE',
          'expected_risk_level': 'LOW',
        });
        return http.Response(
          jsonEncode({'id': 9, 'status': 'REVIEWED', 'is_correct': true}),
          200,
        );
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = AIGovernanceRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final workspace = await repository.fetchWorkspace(
      modelVersion: 'review-v2',
    );
    final prompt = await repository.createPrompt(
      name: 'invoice-review',
      systemPrompt: 'Review invoices.',
      isActive: true,
    );
    final model = await repository.createModel(
      provider: 'openai',
      modelName: 'review-v2',
      promptId: 3,
      temperature: 0.2,
      isActive: true,
    );
    final feedback = await repository.submitFeedback(
      evaluationId: 9,
      score: 0.9,
      feedback: 'Looks correct.',
      feedbackLabel: 'correct',
      expectedCategory: 'FINANCE',
      expectedRiskLevel: 'LOW',
    );

    expect(workspace.prompts.single.name, 'invoice-review');
    expect(workspace.models.single.temperature, 0.2);
    expect(workspace.evaluations.single.status, 'SUCCEEDED');
    expect(workspace.drift.disagreementRate, 0.25);
    expect(prompt.version, 3);
    expect(model.modelName, 'review-v2');
    expect(feedback.status, 'REVIEWED');
  });

  testWidgets('renders governance configuration, drift, and evaluations', (
    tester,
  ) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/ai-governance/prompts/') {
        return http.Response(jsonEncode([_prompt]), 200);
      }
      if (request.url.path == '/api/v1/ai-governance/models/') {
        return http.Response(jsonEncode([_model]), 200);
      }
      if (request.url.path == '/api/v1/ai-governance/evaluations/') {
        return http.Response(jsonEncode([_evaluation]), 200);
      }
      if (request.url.path == '/api/v1/ai-governance/drift/') {
        return http.Response(jsonEncode(_drift), 200);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = AIGovernanceRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AIGovernancePage(repository: repository, canManage: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('AI governance'), findsOneWidget);
    expect(find.text('openai/review-v2'), findsWidgets);
    expect(find.text('invoice-review v3'), findsOneWidget);
    expect(find.text('Model drift'), findsOneWidget);
    expect(find.text('Evaluation #9 · Attachment #21'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('New prompt'), findsOneWidget);
    expect(find.text('Add model'), findsOneWidget);
  });
}

const _prompt = <String, dynamic>{
  'id': 3,
  'name': 'invoice-review',
  'version': 3,
  'system_prompt': 'Review invoices.',
  'is_active': true,
  'created_at': '2026-12-10T09:30:00Z',
};

const _model = <String, dynamic>{
  'id': 5,
  'provider': 'openai',
  'model_name': 'review-v2',
  'prompt_id': 3,
  'temperature': 0.2,
  'is_active': true,
  'created_at': '2026-12-10T09:30:00Z',
};

const _evaluation = <String, dynamic>{
  'id': 9,
  'attachment_id': 21,
  'model_version': 'review-v2',
  'prompt_version': 'invoice-review:v3',
  'status': 'SUCCEEDED',
  'score': 0.8,
  'feedback': '',
  'feedback_label': '',
  'expected_category': '',
  'expected_risk_level': '',
  'is_correct': null,
  'reviewed_at': null,
  'created_at': '2026-12-10T09:30:00Z',
};

const _drift = <String, dynamic>{
  'id': 2,
  'model_version': 'review-v2',
  'evaluation_count': 8,
  'reviewed_count': 4,
  'disagreement_count': 2,
  'disagreement_rate': 0.25,
  'average_score': 0.82,
  'computed_at': '2026-12-10T09:35:00Z',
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
