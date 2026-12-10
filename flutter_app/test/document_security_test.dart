import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/documents/data/documents_repository.dart';
import 'package:docflow_flutter/features/documents/data/document_security_repository.dart';
import 'package:docflow_flutter/features/documents/presentation/document_security_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test(
    'loads and updates the document security policy and DLP scans',
    () async {
      final client = _FakeHttpClient((request) {
        expect(request.headers['authorization'], 'Token session-token');
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/documents/security-policy/') {
          return http.Response(jsonEncode(_policy), 200);
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/documents/security-policy/') {
          expect(jsonDecode((request as http.Request).body), {
            'watermark_enabled': true,
            'watermark_text': '{organization} / {user}',
            'require_dlp_scan': true,
            'block_download_on_dlp': true,
            'allowed_download_roles': ['ORG_ADMIN', 'AUDITOR'],
          });
          return http.Response(
            jsonEncode({
              ..._policy,
              'watermark_text': '{organization} / {user}',
              'require_dlp_scan': true,
              'allowed_download_roles': ['ORG_ADMIN', 'AUDITOR'],
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/api/v1/documents/7/dlp-scan/') {
          return http.Response(jsonEncode(_scan), 200);
        }
        if (request.method == 'POST' &&
            request.url.path == '/api/v1/documents/7/dlp-scan/') {
          expect((request as http.Request).body, '{}');
          return http.Response(jsonEncode({..._scan, 'finding_count': 1}), 200);
        }
        fail('Unexpected ${request.method} ${request.url}');
      });
      final apiClient = ApiClient(
        client: client,
        baseUrl: 'http://localhost/api/v1',
      );
      final securityRepository = DocumentSecurityRepository(
        apiClient: apiClient,
        token: 'session-token',
      );
      final policy = await securityRepository.fetchPolicy();
      final updated = await securityRepository.updatePolicy(
        watermarkEnabled: true,
        watermarkText: '{organization} / {user}',
        requireDlpScan: true,
        blockDownloadOnDlp: true,
        allowedDownloadRoles: const ['ORG_ADMIN', 'AUDITOR'],
      );
      final documentsRepository = DocumentsRepository(
        apiClient: apiClient,
        token: 'session-token',
      );
      final pending = await documentsRepository.fetchDlpScan(7);
      final completed = await documentsRepository.runDlpScan(7);

      expect(policy.watermarkEnabled, isTrue);
      expect(policy.allowedDownloadRoles, ['ORG_ADMIN']);
      expect(updated.requireDlpScan, isTrue);
      expect(pending.status, 'PENDING');
      expect(completed.findingCount, 1);
    },
  );

  testWidgets('renders responsive document-security controls', (tester) async {
    final client = _FakeHttpClient((request) {
      expect(request.url.path, '/api/v1/documents/security-policy/');
      return http.Response(jsonEncode(_policy), 200);
    });
    final repository = DocumentSecurityRepository(
      apiClient: ApiClient(client: client, baseUrl: 'http://localhost/api/v1'),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DocumentSecurityPage(repository: repository, canManage: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Document security'), findsOneWidget);
    expect(find.text('Download policy'), findsOneWidget);
    expect(find.text('Require DLP scan before download'), findsOneWidget);
    expect(find.text('Block downloads with DLP findings'), findsOneWidget);
    expect(find.text('Org Admin'), findsOneWidget);
    expect(find.text('Save policy'), findsOneWidget);
  });
}

const _policy = <String, dynamic>{
  'id': 4,
  'organization_id': 9,
  'watermark_enabled': true,
  'watermark_text': '{organization} | {user} | {filename}',
  'require_dlp_scan': false,
  'block_download_on_dlp': true,
  'allowed_download_roles': ['ORG_ADMIN'],
  'updated_at': '2026-12-10T09:30:00Z',
};

const _scan = <String, dynamic>{
  'attachment_id': 7,
  'status': 'PENDING',
  'finding_count': 0,
  'findings': [],
  'scanned_at': null,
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
