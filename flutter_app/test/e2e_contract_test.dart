import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/requests/data/requests_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('Flutter request repository follows the API create/detail contract', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token e2e-token');
      if (request.method == 'POST') {
        expect(request.url.path, '/api/v1/requests/');
        expect(jsonDecode((request as http.Request).body)['title'], 'Contract request');
        return http.Response(
          jsonEncode(_requestPayload()),
          201,
          headers: {'content-type': 'application/json'},
        );
      }
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/requests/42/');
      return http.Response(jsonEncode(_requestPayload()), 200);
    });
    final repository = RequestsRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'e2e-token',
    );

    final created = await repository.createRequest(
      title: 'Contract request',
      category: 'PURCHASE',
      priority: 'HIGH',
      description: 'E2E contract test',
    );
    final detail = await repository.fetchRequest(created.id);

    expect(created.id, 42);
    expect(detail.requestNumber, 'REQ-00042');
    expect(detail.status, 'DRAFT');
  });
}

Map<String, dynamic> _requestPayload() => {
  'id': 42,
  'request_number': 'REQ-00042',
  'title': 'Contract request',
  'category': 'PURCHASE',
  'priority': 'HIGH',
  'status': 'DRAFT',
  'risk_level': null,
  'department_name': null,
  'created_by_name': 'E2E Admin',
  'workflow_name': null,
  'workflow_version': 0,
  'created_at': '2026-12-09T08:00:00Z',
  'submitted_at': null,
  'approved_at': null,
  'rejected_at': null,
  'description': 'E2E contract test',
  'current_step': 0,
  'ai_summary': '',
  'ai_category': '',
  'ai_extracted_data': {},
  'risk_notes': '',
  'organization_id': 1,
  'department_id': null,
  'workflow_id': null,
  'workflow_snapshot': {},
  'created_by_id': 1,
  'updated_at': '2026-12-09T08:00:00Z',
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
