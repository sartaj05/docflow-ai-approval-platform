import 'dart:async';
import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/documents/data/documents_repository.dart';
import 'package:docflow_flutter/features/documents/presentation/document_manager_page.dart';
import 'package:docflow_flutter/features/documents/presentation/documents_page.dart';
import 'package:docflow_flutter/features/requests/data/requests_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  testWidgets('renders attachment processing and security statuses', (
    tester,
  ) async {
    final repository = DocumentsRepository(
      apiClient: ApiClient(
        client: _FakeHttpClient((request) {
          expect(request.url.path, '/api/v1/requests/42/attachments/');
          return http.Response(jsonEncode([_attachmentJson()]), 200);
        }),
        baseUrl: 'http://localhost/api/v1',
      ),
      token: 'session-token',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DocumentManagerPage(
          repository: repository,
          requestId: 42,
          requestNumber: 'REQ-00042',
          canUpload: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('invoice.pdf'), findsOneWidget);
    expect(find.text('Processing: Processing'), findsOneWidget);
    expect(find.text('OCR: Pending'), findsOneWidget);
    expect(find.text('Scan: Scanning'), findsOneWidget);
    expect(find.byTooltip('Secure download'), findsOneWidget);
  });

  testWidgets('opens document management from the main document selector', (
    tester,
  ) async {
    final client = _FakeHttpClient((request) {
      if (request.url.path.endsWith('/requests/')) {
        return http.Response(
          jsonEncode({
            'count': 1,
            'next': null,
            'previous': null,
            'results': [
              {
                'id': 42,
                'request_number': 'REQ-00042',
                'title': 'Laptop purchase',
                'category': 'PURCHASE',
                'priority': 'HIGH',
                'status': 'DRAFT',
              },
            ],
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/requests/42/')) {
        return http.Response(
          jsonEncode({
            'id': 42,
            'request_number': 'REQ-00042',
            'title': 'Laptop purchase',
            'status': 'DRAFT',
            'created_by_id': 7,
          }),
          200,
        );
      }
      return http.Response('[]', 200);
    });
    final apiClient = ApiClient(
      client: client,
      baseUrl: 'http://localhost/api/v1',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: DocumentsPage(
          requestsRepository: RequestsRepository(
            apiClient: apiClient,
            token: 'session-token',
          ),
          documentsRepository: DocumentsRepository(
            apiClient: apiClient,
            token: 'session-token',
          ),
          currentUserId: 7,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Manage documents'), findsOneWidget);
    await tester.tap(find.text('Manage documents'));
    await tester.pumpAndSettle();

    expect(find.text('REQ-00042 documents'), findsOneWidget);
    expect(find.text('No documents attached'), findsOneWidget);
    expect(find.text('Upload document'), findsOneWidget);
  });
}

Map<String, dynamic> _attachmentJson() {
  return {
    'id': 7,
    'bundle_id': null,
    'original_filename': 'invoice.pdf',
    'file_type': 'pdf',
    'file_size': 2048,
    'file_sha256': 'hash',
    'ai_processed': false,
    'ai_confidence': null,
    'ai_review_status': 'NOT_REQUIRED',
    'ai_reviewed_by_id': null,
    'ai_reviewed_at': null,
    'ai_review_note': '',
    'ai_summary': '',
    'ai_category': '',
    'risk_level': null,
    'risk_notes': '',
    'ocr_used': false,
    'ocr_language': '',
    'ocr_confidence': null,
    'ocr_status': 'PENDING',
    'translation_language': '',
    'translated_text': '',
    'translation_status': 'NOT_REQUESTED',
    'translation_error': '',
    'processing_error': '',
    'processing_status': 'PROCESSING',
    'processing_started_at': null,
    'processing_finished_at': null,
    'processing_attempts': 1,
    'virus_scan_status': 'SCANNING',
    'virus_scan_message': '',
    'virus_scanned_at': null,
    'uploaded_by_name': 'Staff User',
    'created_at': '2026-12-08T09:00:00Z',
    'download_url': 'http://localhost/api/v1/attachments/7/download/',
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
