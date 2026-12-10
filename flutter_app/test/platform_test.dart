import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/platform/data/platform_repository.dart';
import 'package:docflow_flutter/features/platform/presentation/platform_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads platform controls and sends admin mutations', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/platform/feature-flags/') {
        return http.Response(jsonEncode([_flag]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/platform/settings/') {
        return http.Response(jsonEncode(_settings), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/security/encryption-keys/') {
        return http.Response(jsonEncode([_key]), 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/platform/feature-flags/') {
        expect(jsonDecode((request as http.Request).body), {
          'key': 'semantic-search',
          'enabled': true,
          'config': {'provider': 'local'},
        });
        return http.Response(jsonEncode(_flag), 201);
      }
      if (request.method == 'PATCH' &&
          request.url.path == '/api/v1/platform/settings/') {
        expect(jsonDecode((request as http.Request).body), {
          'maintenance_enabled': true,
          'maintenance_message': 'Upgrade in progress.',
          'api_rate_limit_per_minute': 60,
        });
        return http.Response(jsonEncode(_settings), 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/security/encryption-keys/') {
        expect((request as http.Request).body, '{}');
        return http.Response(jsonEncode({..._key, 'version': 2}), 201);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = PlatformRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final workspace = await repository.fetchWorkspace();
    final flag = await repository.saveFeatureFlag(
      key: 'semantic-search',
      enabled: true,
      config: const {'provider': 'local'},
    );
    final settings = await repository.updateSettings(
      maintenanceEnabled: true,
      maintenanceMessage: 'Upgrade in progress.',
      apiRateLimitPerMinute: 60,
    );
    final key = await repository.rotateEncryptionKey();

    expect(workspace.flags.single.key, 'semantic-search');
    expect(workspace.settings.apiRateLimitPerMinute, 60);
    expect(workspace.encryptionKeys.single.version, 1);
    expect(flag.enabled, isTrue);
    expect(settings.maintenanceEnabled, isTrue);
    expect(key.version, 2);
  });

  testWidgets('renders responsive platform settings and key metadata', (
    tester,
  ) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/platform/feature-flags/') {
        return http.Response(jsonEncode([_flag]), 200);
      }
      if (request.url.path == '/api/v1/platform/settings/') {
        return http.Response(jsonEncode(_settings), 200);
      }
      if (request.url.path == '/api/v1/security/encryption-keys/') {
        return http.Response(jsonEncode([_key]), 200);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = PlatformRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlatformPage(repository: repository)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Platform controls'), findsOneWidget);
    expect(find.text('semantic-search'), findsOneWidget);
    expect(find.text('Maintenance mode'), findsOneWidget);
    expect(find.text('Key version 1'), findsOneWidget);
    expect(find.text('Current'), findsOneWidget);
    expect(find.text('Rotate key'), findsOneWidget);
  });
}

const _flag = <String, dynamic>{
  'id': 4,
  'key': 'semantic-search',
  'enabled': true,
  'config': {'provider': 'local'},
  'updated_at': '2026-12-10T09:30:00Z',
};

const _settings = <String, dynamic>{
  'id': 2,
  'maintenance_enabled': true,
  'maintenance_message': 'Upgrade in progress.',
  'api_rate_limit_per_minute': 60,
  'updated_at': '2026-12-10T09:30:00Z',
};

const _key = <String, dynamic>{
  'id': 8,
  'version': 1,
  'is_active': true,
  'created_at': '2026-12-10T09:30:00Z',
  'retired_at': null,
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
