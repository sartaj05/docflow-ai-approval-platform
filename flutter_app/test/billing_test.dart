import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/billing/data/billing_repository.dart';
import 'package:docflow_flutter/features/billing/presentation/billing_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test(
    'loads billing plans, subscription, usage, and updates a plan',
    () async {
      final client = _FakeHttpClient((request) {
        expect(request.headers['authorization'], 'Token session-token');
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/billing/plans/') {
          return http.Response(jsonEncode([_plan]), 200);
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/billing/subscription/') {
          return http.Response(
            jsonEncode({'subscription': _subscription, 'usage': _usage}),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/billing/usage/') {
          return http.Response(jsonEncode(_usage), 200);
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/billing/subscription/') {
          expect(jsonDecode((request as http.Request).body), {
            'plan_code': 'growth',
            'status': 'ACTIVE',
          });
          return http.Response(
            jsonEncode({'id': 4, 'plan': 'growth', 'status': 'ACTIVE'}),
            200,
          );
        }
        fail('Unexpected ${request.method} ${request.url}');
      });
      final repository = BillingRepository(
        apiClient: ApiClient(
          client: client,
          baseUrl: 'http://localhost/api/v1',
        ),
        token: 'session-token',
      );

      final workspace = await repository.fetchWorkspace();
      final subscription = await repository.updateSubscription(
        planCode: 'growth',
        status: 'ACTIVE',
      );

      expect(workspace.plans.single.name, 'Growth');
      expect(workspace.subscription?.planCode, 'growth');
      expect(workspace.usage.metrics.single.remaining, 25);
      expect(subscription.status, 'ACTIVE');
    },
  );

  testWidgets('renders billing usage and plan controls', (tester) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/billing/plans/') {
        return http.Response(jsonEncode([_plan, _starterPlan]), 200);
      }
      if (request.url.path == '/api/v1/billing/subscription/') {
        return http.Response(
          jsonEncode({'subscription': _subscription, 'usage': _usage}),
          200,
        );
      }
      if (request.url.path == '/api/v1/billing/usage/') {
        return http.Response(jsonEncode(_usage), 200);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = BillingRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(home: BillingPage(repository: repository, canManage: true)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Billing & usage'), findsOneWidget);
    expect(find.text('75 used of 100'), findsOneWidget);
    expect(find.text('Growth'), findsNWidgets(2));
    expect(find.text('Activate plan'), findsOneWidget);
  });
}

const _plan = <String, dynamic>{
  'code': 'growth',
  'name': 'Growth',
  'monthly_price': '49.00',
  'quotas': {'approval_requests': 100},
};

const _starterPlan = <String, dynamic>{
  'code': 'starter',
  'name': 'Starter',
  'monthly_price': '19.00',
  'quotas': {'approval_requests': 25},
};

const _subscription = <String, dynamic>{
  'id': 4,
  'plan': 'growth',
  'status': 'ACTIVE',
  'renewal_at': '2027-01-10T00:00:00Z',
  'external_customer_id': '',
};

const _usage = <String, dynamic>{
  'period_start': '2026-12-01',
  'period_end': '2026-12-31',
  'metrics': [
    {'metric': 'approval_requests', 'used': 75, 'quota': 100},
  ],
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
