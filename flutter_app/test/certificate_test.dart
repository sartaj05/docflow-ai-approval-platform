import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/requests/data/requests_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads certificate metadata and downloads the signed PDF', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.url.path.endsWith('/certificate/')) {
        expect(request.method, 'GET');
        return http.Response(
          jsonEncode({
            'id': 81,
            'request_id': 42,
            'request_number': 'REQ-00042',
            'verification_code': 'VERIFY-42',
            'certificate_hash': 'sha256-hash',
            'verification_url': 'https://example.test/verify/VERIFY-42',
            'signed_by': 'Asha Admin',
            'signed_by_role': 'ORG_ADMIN',
            'organization_name': 'Example Org',
            'signed_at': '2026-12-10T10:00:00Z',
            'is_valid': true,
          }),
          200,
        );
      }
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/requests/42/certificate.pdf/');
      return http.Response.bytes(
        [37, 80, 68, 70],
        200,
        headers: {'content-type': 'application/pdf'},
      );
    });
    final repository = RequestsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final certificate = await repository.fetchCertificate(42);
    final pdf = await repository.downloadCertificate(42);

    expect(certificate.requestNumber, 'REQ-00042');
    expect(certificate.verificationCode, 'VERIFY-42');
    expect(certificate.isValid, isTrue);
    expect(pdf.bodyBytes, [37, 80, 68, 70]);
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
