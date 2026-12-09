import 'dart:convert';

import 'package:docflow_flutter/core/network/api_client.dart';
import 'package:docflow_flutter/features/documents/data/documents_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

void main() {
  test(
    'loads document versions, AI history, correction, and review actions',
    () async {
      final client = _FakeHttpClient((request) {
        if (request.method == 'GET' &&
            request.url.path.endsWith('/versions/')) {
          return http.Response(
            jsonEncode({
              'attachment_id': 7,
              'current': {'version_number': 2},
              'versions': [
                {
                  'id': 11,
                  'version_number': 1,
                  'filename': 'invoice.pdf',
                  'file_type': 'pdf',
                  'file_size': 100,
                  'extracted_text_length': 50,
                  'risk_level': 'LOW',
                  'ai_processed': true,
                  'change_note': 'Initial upload',
                  'changed_by': 'Staff User',
                  'created_at': '2026-12-09T10:00:00Z',
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path.endsWith('/ai-history/')) {
          return http.Response(
            jsonEncode({
              'count': 1,
              'results': [
                {
                  'id': 21,
                  'version_id': 11,
                  'success': true,
                  'source_text_type': 'ocr',
                  'source_text_length': 50,
                  'ai_summary': 'Invoice detected',
                  'ai_category': 'PURCHASE',
                  'risk_level': 'LOW',
                  'processing_time_ms': 120,
                  'processed_by': 'AI service',
                  'created_at': '2026-12-09T10:01:00Z',
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'PATCH') {
          expect(request.url.path, '/api/v1/attachments/7/manual-correction/');
          expect(jsonDecode((request as http.Request).body), {
            'corrected_text': 'Corrected OCR',
          });
          return http.Response(jsonEncode({'attachment_id': 7}), 200);
        }
        expect(request.method, 'POST');
        if (request.url.path.endsWith('/reprocess-ai/')) {
          return http.Response(jsonEncode({'queued': true}), 202);
        }
        expect(request.url.path, '/api/v1/ai-review/7/decision/');
        expect(jsonDecode((request as http.Request).body), {
          'decision': 'approve',
          'note': 'Looks good',
        });
        return http.Response(jsonEncode({'id': 7}), 200);
      });
      final repository = DocumentsRepository(
        apiClient: ApiClient(
          client: client,
          baseUrl: 'http://localhost/api/v1',
        ),
        token: 'session-token',
      );

      final versions = await repository.fetchVersions(7);
      final history = await repository.fetchAiHistory(7);
      await repository.correctText(
        attachmentId: 7,
        correctedText: 'Corrected OCR',
      );
      final reprocess = await repository.reprocessAi(7);
      await repository.reviewAi(
        attachmentId: 7,
        decision: 'approve',
        note: 'Looks good',
      );

      expect(versions.currentVersionNumber, 2);
      expect(versions.versions.single.versionNumber, 1);
      expect(history.results.single.aiCategory, 'PURCHASE');
      expect(reprocess['queued'], true);
    },
  );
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
