import 'dart:async';
import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('issues a token with the backend Basic auth contract', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'POST');
      expect(request.url.toString(), 'http://localhost/api/v1/auth/token/');
      expect(
        request.headers['authorization'],
        'Basic ${base64Encode(utf8.encode('staff:secret'))}',
      );

      return http.Response(
        jsonEncode({
          'token': 'token-123',
          'authorization_header': 'Token token-123',
        }),
        201,
        headers: {'content-type': 'application/json'},
      );
    });

    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1/',
    );

    final result = await apiClient.issueToken(
      username: 'staff',
      password: 'secret',
    );

    expect(result['token'], 'token-123');
  });

  test('surfaces Django detail errors as ApiException', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.headers['authorization'], 'Token expired');

      return http.Response(jsonEncode({'detail': 'Invalid token.'}), 401);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    await expectLater(
      apiClient.fetchProfile('expired'),
      throwsA(
        isA<ApiException>()
            .having((error) => error.statusCode, 'status code', 401)
            .having((error) => error.message, 'message', 'Invalid token.'),
      ),
    );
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
