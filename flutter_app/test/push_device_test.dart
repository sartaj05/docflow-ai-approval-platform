import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('registers an Android push token through the API', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/notifications/push-devices/');
      expect(jsonDecode((request as http.Request).body), {
        'token': 'fcm-token-1',
        'platform': 'ANDROID',
      });
      return http.Response(
        jsonEncode({'id': 1, 'platform': 'ANDROID', 'is_active': true}),
        201,
      );
    });
    final clientApi = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await clientApi.registerPushDevice(
      token: 'session-token',
      pushToken: 'fcm-token-1',
      platform: 'ANDROID',
    );

    expect(result['is_active'], true);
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
