import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/compliance/data/compliance_repository.dart';
import 'package:docflow_flutter/features/compliance/presentation/compliance_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test('loads evidence packs and schedules and creates both records', () async {
    final client = _FakeHttpClient((request) {
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/summary/') {
        return http.Response(jsonEncode(_summary), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/legal-holds/') {
        return http.Response('[]', 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/dsar/') {
        return http.Response('[]', 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/evidence-packs/') {
        return http.Response(jsonEncode([_pack]), 200);
      }
      if (request.method == 'GET' &&
          request.url.path == '/api/v1/compliance/attestations/') {
        return http.Response(jsonEncode([_schedule]), 200);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/compliance/evidence-packs/') {
        expect(jsonDecode((request as http.Request).body), {
          'name': 'December evidence',
          'period_start': '2026-12-01',
          'period_end': '2026-12-10',
        });
        return http.Response(jsonEncode(_pack), 201);
      }
      if (request.method == 'POST' &&
          request.url.path == '/api/v1/compliance/attestations/') {
        expect(jsonDecode((request as http.Request).body), {
          'name': 'Monthly attestation',
          'cadence': 'MONTHLY',
          'recipient_emails': ['security@example.com'],
        });
        return http.Response(jsonEncode(_schedule), 201);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = ComplianceRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
      canManage: true,
    );

    final workspace = await repository.fetchWorkspace();
    final pack = await repository.createEvidencePack(
      name: 'December evidence',
      periodStart: '2026-12-01',
      periodEnd: '2026-12-10',
    );
    final schedule = await repository.createAttestationSchedule(
      name: 'Monthly attestation',
      cadence: 'MONTHLY',
      recipientEmails: const ['security@example.com'],
    );

    expect(workspace.evidencePacks.single.evidenceCount('requests'), 12);
    expect(workspace.evidencePacks.single.checksum, startsWith('abc123'));
    expect(
      workspace.attestationSchedules.single.recipientEmails.single,
      'security@example.com',
    );
    expect(pack.status, 'GENERATED');
    expect(schedule.cadence, 'MONTHLY');
  });

  testWidgets('renders evidence and attestation cards', (tester) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path == '/api/v1/compliance/summary/') {
        return http.Response(jsonEncode(_summary), 200);
      }
      if (request.url.path == '/api/v1/compliance/legal-holds/' ||
          request.url.path == '/api/v1/compliance/dsar/') {
        return http.Response('[]', 200);
      }
      if (request.url.path == '/api/v1/compliance/evidence-packs/') {
        return http.Response(jsonEncode([_pack]), 200);
      }
      if (request.url.path == '/api/v1/compliance/attestations/') {
        return http.Response(jsonEncode([_schedule]), 200);
      }
      fail('Unexpected ${request.method} ${request.url}');
    });
    final repository = ComplianceRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
      canManage: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CompliancePage(repository: repository, canManage: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Evidence packs'), findsOneWidget);
    expect(find.text('December evidence'), findsOneWidget);
    expect(find.text('Attestation schedules'), findsOneWidget);
    expect(find.text('Monthly attestation'), findsOneWidget);
    expect(find.text('Generate'), findsOneWidget);
  });
}

const _summary = <String, dynamic>{
  'active_legal_holds': 0,
  'held_requests': 0,
  'dsar_exports': {'pending': 0, 'completed': 0, 'failed': 0},
  'privacy_findings': 0,
  'pending_virus_scans': 0,
  'requests_by_status': [],
};

const _pack = <String, dynamic>{
  'id': 21,
  'name': 'December evidence',
  'period_start': '2026-12-01',
  'period_end': '2026-12-10',
  'status': 'GENERATED',
  'evidence': {
    'requests': {'total': 12},
    'audit': {'event_count': 45},
  },
  'checksum': 'abc123456789abcdef',
  'generated_at': '2026-12-10T10:00:00Z',
  'error_message': '',
};

const _schedule = <String, dynamic>{
  'id': 7,
  'name': 'Monthly attestation',
  'cadence': 'MONTHLY',
  'recipient_emails': ['security@example.com'],
  'next_run_at': '2027-01-10T10:00:00Z',
  'last_run_at': null,
  'last_status': '',
  'is_active': true,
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
