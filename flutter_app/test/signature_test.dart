import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/requests/data/requests_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test(
    'follows the electronic signature request and action contract',
    () async {
      final calls = <String>[];
      final client = _FakeHttpClient((request) {
        calls.add('${request.method} ${request.url.path}');
        expect(request.headers['authorization'], 'Token session-token');
        if (request.method == 'GET') {
          return http.Response(jsonEncode({'status': 'NOT_REQUESTED'}), 200);
        }
        if (request.url.path.endsWith('/signature/')) {
          expect(jsonDecode((request as http.Request).body), {});
          return http.Response(jsonEncode(_signature(status: 'PENDING')), 201);
        }
        if (request.url.path.endsWith('/sign/')) {
          expect(jsonDecode((request as http.Request).body), {
            'consent': true,
            'consent_text': 'I consent.',
          });
          return http.Response(jsonEncode(_signature(status: 'SIGNED')), 200);
        }
        expect(request.url.path, '/api/v1/requests/42/signature/decline/');
        expect(jsonDecode((request as http.Request).body), {
          'reason': 'Need clarification.',
        });
        return http.Response(jsonEncode(_signature(status: 'DECLINED')), 200);
      });
      final repository = RequestsRepository(
        apiClient: ApiClient(
          client: client,
          baseUrl: 'http://localhost/api/v1',
        ),
        token: 'session-token',
      );

      final initial = await repository.fetchSignature(42);
      final requested = await repository.requestSignature(42);
      final signed = await repository.signRequest(
        42,
        consentText: 'I consent.',
      );
      final declined = await repository.declineSignature(
        42,
        reason: 'Need clarification.',
      );

      expect(initial.status, 'NOT_REQUESTED');
      expect(requested.status, 'PENDING');
      expect(signed.status, 'SIGNED');
      expect(declined.status, 'DECLINED');
      expect(calls, [
        'GET /api/v1/requests/42/signature/',
        'POST /api/v1/requests/42/signature/',
        'POST /api/v1/requests/42/signature/sign/',
        'POST /api/v1/requests/42/signature/decline/',
      ]);
    },
  );
}

Map<String, dynamic> _signature({required String status}) {
  return {
    'id': 12,
    'request_id': 42,
    'signer_id': 7,
    'signer': 'Asha Admin',
    'status': status,
    'consent_text': status == 'SIGNED' ? 'I consent.' : '',
    'decline_reason': status == 'DECLINED' ? 'Need clarification.' : '',
    'signature_hash': status == 'SIGNED' ? 'signed-hash' : '',
    'requested_at': '2026-12-10T10:00:00Z',
    'signed_at': status == 'SIGNED' ? '2026-12-10T10:01:00Z' : null,
    'expires_at': null,
  };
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
