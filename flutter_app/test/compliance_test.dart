import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/compliance/data/compliance_repository.dart';
import 'package:docflow_flutter/features/compliance/presentation/compliance_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('maps compliance workspace and sends management actions', () async {
    final client = _FakeHttpClient((request) {
      expect(request.headers['authorization'], 'Token session-token');
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/summary/') {
        return http.Response(jsonEncode(_summary), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/legal-holds/') {
        return http.Response(jsonEncode([_legalHold]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/dsar/') {
        return http.Response(jsonEncode([_dsar]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/evidence-packs/') {
        return http.Response('[]', 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/attestations/') {
        return http.Response('[]', 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/compliance/legal-holds/') {
        expect(jsonDecode((request as http.Request).body), {
          'name': 'Litigation',
          'reason': 'Preserve evidence',
          'scope': 'REQUEST',
          'document_request_id': 42,
        });
        return http.Response(jsonEncode(_legalHold), 201);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/compliance/legal-holds/7/release/') {
        expect((request as http.Request).body, '{}');
        return http.Response(
          jsonEncode({..._legalHold, 'is_active': false}),
          200,
        );
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/compliance/dsar/') {
        expect(jsonDecode((request as http.Request).body), {
          'email': 'person@example.com',
        });
        return http.Response(jsonEncode(_dsar), 201);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = ComplianceRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    final workspace = await repository.fetchWorkspace();
    final createdHold = await repository.createLegalHold(
      name: 'Litigation',
      reason: 'Preserve evidence',
      scope: 'REQUEST',
      documentRequestId: 42,
    );
    final releasedHold = await repository.releaseLegalHold(7);
    final export = await repository.createDsarExport(
      email: 'person@example.com',
    );

    expect(workspace.summary.activeLegalHolds, 1);
    expect(workspace.summary.pendingDsarExports, 2);
    expect(workspace.summary.requestsByStatus.single.total, 4);
    expect(workspace.legalHolds.single.documentRequestId, 42);
    expect(workspace.dsarExports.single.subjectEmail, 'person@example.com');
    expect(createdHold.name, 'Litigation');
    expect(releasedHold.isActive, isFalse);
    expect(export.status, 'COMPLETED');
  });

  testWidgets('renders responsive compliance metrics and records', (
    tester,
  ) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/compliance/summary/') {
        return http.Response(jsonEncode(_summary), 200);
      }
      if (request.url.path == '/api/v1/compliance/legal-holds/') {
        return http.Response(jsonEncode([_legalHold]), 200);
      }
      if (request.url.path == '/api/v1/compliance/dsar/') {
        return http.Response(jsonEncode([_dsar]), 200);
      }
      if (request.url.path == '/api/v1/compliance/evidence-packs/' ||
          request.url.path == '/api/v1/compliance/attestations/') {
        return http.Response('[]', 200);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = ComplianceRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CompliancePage(repository: repository, canManage: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Compliance & privacy'), findsOneWidget);
    expect(find.text('Active legal holds'), findsOneWidget);
    expect(find.text('Litigation'), findsOneWidget);
    expect(find.text('person@example.com'), findsOneWidget);
    expect(find.text('Create legal hold'), findsOneWidget);
    expect(find.text('Request data export'), findsOneWidget);
  });
}

const _summary = <String, dynamic>{
  'active_legal_holds': 1,
  'held_requests': 2,
  'dsar_exports': {'pending': 2, 'completed': 4, 'failed': 1},
  'privacy_findings': 3,
  'pending_virus_scans': 1,
  'requests_by_status': [
    {'status': 'PENDING', 'total': 4},
  ],
};

const _legalHold = <String, dynamic>{
  'id': 7,
  'name': 'Litigation',
  'reason': 'Preserve evidence',
  'scope': 'REQUEST',
  'document_request_id': 42,
  'is_active': true,
  'created_at': '2026-12-10T09:30:00Z',
  'released_at': null,
};

const _dsar = <String, dynamic>{
  'id': 12,
  'subject_user_id': 8,
  'subject_email': 'person@example.com',
  'status': 'COMPLETED',
  'export_data': {
    'profile': {'email': 'person@example.com'},
  },
  'error_message': '',
  'completed_at': '2026-12-10T09:30:00Z',
  'created_at': '2026-12-10T09:25:00Z',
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
