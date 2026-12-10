import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/enterprise/data/enterprise_repository.dart';
import 'package:docflow_flutter/features/requests/data/requests_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('manages signature providers and request envelopes', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/requests/42/signature/provider/') {
        return http.Response(
          jsonEncode({'detail': 'Provider envelope not found.'}),
          404,
        );
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/requests/42/signature/provider/') {
        expect(jsonDecode((request as http.Request).body), {
          'provider_config_id': 9,
        });
        return http.Response(jsonEncode(_envelope), 201);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/signatures/providers/') {
        return http.Response(jsonEncode([_provider]), 200);
      }
      if (request.method == 'GET') {
        return http.Response('[]', 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/signatures/providers/') {
        expect(jsonDecode((request as http.Request).body), {
          'provider': 'DOCUSIGN',
          'name': 'Primary signing',
          'api_base_url': 'https://sign.example.com',
          'access_token': 'secret-token',
          'account_id': 'acct-1',
        });
        return http.Response(
          jsonEncode({
            'id': 9,
            'provider': 'DOCUSIGN',
            'name': 'Primary signing',
          }),
          201,
        );
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );
    final requests = RequestsRepository(
      apiClient: apiClient,
      token: 'session-token',
    );
    final enterprise = EnterpriseRepository(
      apiClient: apiClient,
      token: 'session-token',
    );

    expect(await requests.fetchSignatureEnvelope(42), isNull);
    final envelope = await requests.sendSignatureEnvelope(
      requestId: 42,
      providerConfigId: 9,
    );
    final providers = await enterprise.fetchWorkspace();
    final created = await enterprise.createSignatureProvider(
      provider: 'DOCUSIGN',
      name: 'Primary signing',
      apiBaseUrl: 'https://sign.example.com',
      accessToken: 'secret-token',
      accountId: 'acct-1',
    );

    expect(envelope.signingUrl, 'https://sign.example.com/envelope/abc');
    expect(providers.signatureProviders.single.id, 9);
    expect(providers.signatureProviders.single.accessTokenConfigured, isTrue);
    expect(created['name'], 'Primary signing');
  });
}

const _provider = <String, dynamic>{
  'id': 9,
  'provider': 'DOCUSIGN',
  'name': 'Primary signing',
  'api_base_url': 'https://sign.example.com',
  'account_id': 'acct-1',
  'is_active': true,
  'access_token_configured': true,
};

const _envelope = <String, dynamic>{
  'id': 11,
  'provider': 'DOCUSIGN',
  'external_id': 'env-abc',
  'status': 'SENT',
  'signing_url': 'https://sign.example.com/envelope/abc',
  'last_synced_at': '2026-12-10T11:00:00Z',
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
