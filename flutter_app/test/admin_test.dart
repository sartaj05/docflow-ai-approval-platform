import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/admin/data/admin_repository.dart';
import 'package:docflow_flutter/features/admin/presentation/admin_page.dart';
import 'package:docflow_flutter/features/auth/data/auth_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads the policy catalog with token authentication', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/policies/');
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response(
        jsonEncode([
          {
            'id': 3,
            'name': 'High risk review',
            'description': 'Routes high risk purchases.',
            'category': 'PURCHASE',
            'min_amount': '1000.00',
            'max_amount': null,
            'risk_level': 'HIGH',
            'priority': null,
            'workflow': 'Finance workflow',
            'is_active': true,
            'priority_order': 1,
          },
        ]),
        200,
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.fetchPolicies('session-token');

    expect(result.single['name'], 'High risk review');
  });

  test('posts policy simulation and profile settings payloads', () async {
    final calls = <String>[];
    final client = _FakeHttpClient((request) {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['authorization'], 'Token session-token');
      expect(request.headers['content-type'], 'application/json');
      final body = jsonDecode((request as http.Request).body);
      if (request.url.path.endsWith('/simulate/')) {
        expect(body, {
          'policy_id': 3,
          'amount': '1250',
          'category': 'PURCHASE',
          'priority': 'HIGH',
          'risk_level': 'HIGH',
        });
        return http.Response(
          jsonEncode({
            'inputs': body,
            'matched_policy': {'policy_name': 'High risk review'},
            'evaluations': [],
          }),
          200,
        );
      }
      expect(request.url.path, '/api/v1/profile/contact/');
      expect(body, {
        'full_name': 'Asha Singh',
        'phone': '555-0100',
        'designation': 'Manager',
      });
      return http.Response(jsonEncode({'full_name': 'Asha Singh'}), 200);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final simulation = await apiClient.simulatePolicy(
      token: 'session-token',
      payload: {
        'policy_id': 3,
        'amount': '1250',
        'category': 'PURCHASE',
        'priority': 'HIGH',
        'risk_level': 'HIGH',
      },
    );
    final profile = await apiClient.updateProfile(
      token: 'session-token',
      payload: {
        'full_name': 'Asha Singh',
        'phone': '555-0100',
        'designation': 'Manager',
      },
    );

    expect(simulation['matched_policy']['policy_name'], 'High risk review');
    expect(profile['full_name'], 'Asha Singh');
    expect(calls, [
      'POST /api/v1/policies/simulate/',
      'PATCH /api/v1/profile/contact/',
    ]);
  });

  testWidgets('renders responsive administration sections', (tester) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/workflows/') {
        return http.Response(
          jsonEncode([
            {
              'id': 1,
              'name': 'Finance workflow',
              'category': 'PURCHASE',
              'description': 'Finance approvals',
              'version': 2,
              'step_count': 2,
              'steps': [],
            },
          ]),
          200,
        );
      }
      if (request.url.path == '/api/v1/departments/') {
        return http.Response(
          jsonEncode([
            {
              'id': 4,
              'name': 'Finance',
              'description': '',
              'head_name': 'Asha Singh',
            },
          ]),
          200,
        );
      }
      expect(request.url.path, '/api/v1/policies/');
      return http.Response(jsonEncode([]), 200);
    });
    final repository = AdminRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
      profile: const UserProfile(
        id: 1,
        username: 'asha',
        email: 'asha@example.com',
        fullName: 'Asha Singh',
        organization: 'Acme',
        department: 'Finance',
        role: 'ORG_ADMIN',
        phone: '555-0100',
        designation: 'Manager',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminPage(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Workspace administration'), findsOneWidget);
    expect(find.text('Profile settings'), findsOneWidget);
    expect(find.text('Finance workflow'), findsOneWidget);
    expect(find.text('Policy simulation'), findsOneWidget);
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
