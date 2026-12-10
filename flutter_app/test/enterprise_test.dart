import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/enterprise/data/enterprise_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads enterprise users, SSO, SCIM, webhooks, and templates', () async {
    final client = _FakeHttpClient((request) {
      final path = request.url.path;
      if (path.endsWith('/users/')) {
        return http.Response(
          jsonEncode([
            {
              'id': 1,
              'username': 'alex',
              'email': 'alex@example.com',
              'name': 'Alex Reviewer',
              'full_name': 'Alex Reviewer',
              'role': 'APPROVER',
              'department': 'Finance',
              'is_active': true,
            },
          ]),
          200,
        );
      }
      if (path.endsWith('/identity/providers/')) {
        return http.Response(
          jsonEncode([
            {
              'id': 2,
              'name': 'Corporate SSO',
              'issuer_url': 'https://id.example.com',
              'client_id': 'docflow',
              'scopes': 'openid email profile',
              'default_role': 'STAFF',
              'auto_provision_users': true,
            },
          ]),
          200,
        );
      }
      if (path.endsWith('/signatures/providers/')) {
        return http.Response('[]', 200);
      }
      if (path.endsWith('/identity/scim-tokens/')) {
        return http.Response(
          jsonEncode([
            {
              'id': 3,
              'name': 'Provisioning',
              'token_prefix': 'scim_abc',
              'is_active': true,
              'last_used_at': null,
              'created_at': '2026-12-09T10:00:00Z',
            },
          ]),
          200,
        );
      }
      if (path.endsWith('/webhooks/deliveries/')) {
        return http.Response('[]', 200);
      }
      if (path.endsWith('/webhooks/')) {
        return http.Response(
          jsonEncode([
            {
              'id': 4,
              'name': 'ERP',
              'url': 'https://erp.example.com/hook',
              'events': ['request.approved'],
              'is_active': true,
              'secret_configured': true,
              'last_delivery_at': null,
            },
          ]),
          200,
        );
      }
      expect(path, '/api/v1/templates/');
      return http.Response(
        jsonEncode([
          {
            'id': 5,
            'name': 'Laptop request',
            'title': 'Laptop purchase',
            'category': 'PURCHASE',
            'priority': 'HIGH',
            'description': 'Standard laptop request',
            'department': 6,
            'workflow': 7,
            'is_active': true,
          },
        ]),
        200,
      );
    });
    final repository = EnterpriseRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final workspace = await repository.fetchWorkspace();

    expect(workspace.users.single.username, 'alex');
    expect(workspace.providers.single.name, 'Corporate SSO');
    expect(workspace.scimTokens.single.tokenPrefix, 'scim_abc');
    expect(workspace.webhooks.single.events, ['request.approved']);
    expect(workspace.templates.single.title, 'Laptop purchase');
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
