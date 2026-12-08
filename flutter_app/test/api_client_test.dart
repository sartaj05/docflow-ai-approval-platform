import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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

  test('fetches paginated requests with supported filters', () async {
    final client = _FakeHttpClient((request) {
      expect(request.url.path, '/api/v1/requests/');
      expect(request.url.queryParameters, {
        'page': '2',
        'status': 'IN_REVIEW',
        'category': 'PURCHASE',
        'priority': 'HIGH',
        'q': 'laptop',
      });
      expect(request.headers['authorization'], 'Token session-token');

      return http.Response(
        jsonEncode({'count': 0, 'next': null, 'previous': null, 'results': []}),
        200,
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.fetchRequests(
      token: 'session-token',
      page: 2,
      status: 'IN_REVIEW',
      category: 'PURCHASE',
      priority: 'HIGH',
      query: 'laptop',
    );

    expect(result['count'], 0);
  });

  test('fetches a request detail with token authentication', () async {
    final client = _FakeHttpClient((request) {
      expect(request.url.path, '/api/v1/requests/42/');
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response(jsonEncode({'id': 42, 'title': 'Laptop'}), 200);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.fetchRequest(token: 'session-token', id: 42);

    expect(result['id'], 42);
  });

  test('sends the request creation payload as JSON', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/requests/');
      expect(request.headers['authorization'], 'Token session-token');
      expect(request.headers['content-type'], 'application/json');
      expect(jsonDecode((request as http.Request).body), {
        'title': 'Laptop purchase',
        'category': 'PURCHASE',
        'priority': 'HIGH',
        'description': 'For the design team.',
        'department': 4,
        'workflow': 8,
      });
      return http.Response(jsonEncode({'id': 42}), 201);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.createRequest(
      token: 'session-token',
      payload: {
        'title': 'Laptop purchase',
        'category': 'PURCHASE',
        'priority': 'HIGH',
        'description': 'For the design team.',
        'department': 4,
        'workflow': 8,
      },
    );

    expect(result['id'], 42);
  });

  test('uses the backend lifecycle endpoints', () async {
    final calls = <String>[];
    final client = _FakeHttpClient((request) {
      calls.add('${request.method} ${request.url.path}');
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response(jsonEncode({'id': 42}), 200);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    await apiClient.updateRequest(
      token: 'session-token',
      id: 42,
      payload: {'title': 'Updated'},
    );
    await apiClient.submitRequest(token: 'session-token', id: 42);
    await apiClient.cancelRequest(token: 'session-token', id: 42);

    expect(calls, [
      'PATCH /api/v1/requests/42/',
      'POST /api/v1/requests/42/submit/',
      'POST /api/v1/requests/42/cancel/',
    ]);
  });

  test('fetches the assigned approval inbox', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/inbox/');
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response(
        jsonEncode([
          {
            'id': 12,
            'request_id': 42,
            'request_number': 'REQ-00042',
            'request_title': 'Laptop purchase',
            'request_status': 'IN_REVIEW',
            'step_order': 1,
            'role_required': 'APPROVER',
            'status': 'PENDING',
            'due_at': null,
            'is_overdue': false,
            'created_at': '2026-12-08T09:00:00Z',
          },
        ]),
        200,
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.fetchApprovalInbox('session-token');

    expect(result.single['id'], 12);
  });

  test('posts approval action comments to the exact step endpoint', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/approval-steps/12/reject/');
      expect(request.headers['authorization'], 'Token session-token');
      expect(request.headers['content-type'], 'application/json');
      expect(jsonDecode((request as http.Request).body), {
        'comment': 'Budget is not approved.',
      });
      return http.Response(
        jsonEncode({
          'step_id': 12,
          'request_id': 42,
          'step_status': 'REJECTED',
          'request_status': 'REJECTED',
          'comment': 'Budget is not approved.',
          'is_final': true,
        }),
        200,
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.performApprovalAction(
      token: 'session-token',
      stepId: 12,
      action: 'reject',
      comment: 'Budget is not approved.',
    );

    expect(result['step_status'], 'REJECTED');
  });

  test('loads attachment processing status for a request', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/requests/42/attachments/');
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response(
        jsonEncode([
          {
            'id': 7,
            'original_filename': 'invoice.pdf',
            'processing_status': 'PROCESSING',
            'ocr_status': 'PENDING',
            'virus_scan_status': 'SCANNING',
          },
        ]),
        200,
      );
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.fetchAttachments(
      token: 'session-token',
      requestId: 42,
    );

    expect(result.single['processing_status'], 'PROCESSING');
  });

  test('uploads a multipart attachment with authenticated fields', () async {
    final client = _FakeHttpClient((request) {
      expect(request, isA<http.MultipartRequest>());
      final multipart = request as http.MultipartRequest;
      expect(multipart.method, 'POST');
      expect(multipart.url.path, '/api/v1/requests/42/attachments/');
      expect(multipart.headers['authorization'], 'Token session-token');
      expect(multipart.fields['ocr_language'], 'eng');
      expect(multipart.files.single.field, 'file');
      expect(multipart.files.single.filename, 'invoice.pdf');
      return http.Response(jsonEncode({'id': 7}), 201);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final result = await apiClient.uploadAttachment(
      token: 'session-token',
      requestId: 42,
      fileName: 'invoice.pdf',
      bytes: Uint8List.fromList([37, 80, 68, 70]),
      ocrLanguage: 'eng',
    );

    expect(result['id'], 7);
  });

  test('downloads attachments through the protected endpoint', () async {
    final client = _FakeHttpClient((request) {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/v1/attachments/7/download/');
      expect(request.headers['authorization'], 'Token session-token');
      return http.Response.bytes([1, 2, 3], 200);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    final response = await apiClient.downloadAttachment(
      token: 'session-token',
      attachmentId: 7,
    );

    expect(response.bodyBytes, [1, 2, 3]);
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
