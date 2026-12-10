import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/operations/data/operations_repository.dart';
import 'package:docflow_flutter/features/operations/presentation/operations_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads operations data and manages credentials and rules', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/service-accounts/') {
        return http.Response(jsonEncode([_account]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/automation/rules/') {
        return http.Response(jsonEncode([_rule]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/automation/executions/') {
        return http.Response(jsonEncode([_execution]), 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/service-accounts/') {
        expect(jsonDecode((request as http.Request).body), {
          'name': 'Reporting bot',
          'description': 'Nightly reports',
          'scopes': ['requests.read'],
        });
        return http.Response(
          jsonEncode({
            'id': 4,
            'name': 'Reporting bot',
            'api_key': 'df_live_secret',
            'key_id': 12,
            'scopes': ['requests.read'],
          }),
          201,
        );
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/service-accounts/4/keys/') {
        expect(jsonDecode((request as http.Request).body), {
          'scopes': ['documents.read'],
        });
        return http.Response(
          jsonEncode({
            'key_id': 13,
            'api_key': 'df_second_secret',
            'scopes': ['documents.read'],
          }),
          201,
        );
      }
      if (request.method == 'DELETE' &&
          request.url.path == '/api/v1/service-accounts/4/keys/') {
        expect(jsonDecode((request as http.Request).body), {'key_id': 12});
        return http.Response(jsonEncode({'revoked': true}), 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/automation/rules/') {
        expect(jsonDecode((request as http.Request).body), {
          'name': 'Notify approvals',
          'event_type': 'REQUEST_APPROVED',
          'conditions': {},
          'actions': [
            {'type': 'NOTIFY_CREATOR'},
          ],
          'is_active': true,
        });
        return http.Response(jsonEncode(_rule), 201);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = OperationsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final workspace = await repository.fetchWorkspace();
    final account = await repository.createServiceAccount(
      name: 'Reporting bot',
      description: 'Nightly reports',
      scopes: const ['requests.read'],
    );
    final key = await repository.issueKey(
      accountId: 4,
      scopes: const ['documents.read'],
    );
    await repository.revokeKey(accountId: 4, keyId: 12);
    final rule = await repository.createRule(
      name: 'Notify approvals',
      eventType: 'REQUEST_APPROVED',
      conditions: const {},
      actions: const [
        {'type': 'NOTIFY_CREATOR'},
      ],
      isActive: true,
    );

    expect(workspace.serviceAccounts.single.keys.single.prefix, 'df_live');
    expect(workspace.automationRules.single.actions.length, 1);
    expect(workspace.executions.single.status, 'SUCCEEDED');
    expect(account.apiKey, 'df_live_secret');
    expect(key.apiKey, 'df_second_secret');
    expect(rule.name, 'Notify approvals');
  });

  testWidgets('renders operations accounts, rules, and executions', (
    tester,
  ) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/service-accounts/') {
        return http.Response(jsonEncode([_account]), 200);
      }
      if (request.url.path == '/api/v1/automation/rules/') {
        return http.Response(jsonEncode([_rule]), 200);
      }
      if (request.url.path == '/api/v1/automation/executions/') {
        return http.Response(jsonEncode([_execution]), 200);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = OperationsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(home: OperationsPage(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Operations & automation'), findsOneWidget);
    expect(find.text('Reporting bot'), findsOneWidget);
    expect(find.text('Notify approvals'), findsOneWidget);
    expect(find.text('request.approved:1'), findsOneWidget);
    expect(find.text('New account'), findsOneWidget);
    expect(find.text('New rule'), findsOneWidget);
  });
}

const _account = <String, dynamic>{
  'id': 4,
  'name': 'Reporting bot',
  'description': 'Nightly reports',
  'is_active': true,
  'keys': [
    {
      'id': 12,
      'prefix': 'df_live',
      'scopes': ['requests.read'],
      'is_active': true,
      'expires_at': null,
      'last_used_at': null,
    },
  ],
};

const _rule = <String, dynamic>{
  'id': 8,
  'name': 'Notify approvals',
  'event_type': 'REQUEST_APPROVED',
  'conditions': {},
  'actions': [
    {'type': 'NOTIFY_CREATOR'},
  ],
  'is_active': true,
  'created_at': '2026-12-10T09:30:00Z',
};

const _execution = <String, dynamic>{
  'id': 21,
  'rule_id': 8,
  'event_key': 'request.approved:1',
  'status': 'SUCCEEDED',
  'result': {'notified': 1},
  'error_message': '',
  'executed_at': '2026-12-10T09:35:00Z',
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
