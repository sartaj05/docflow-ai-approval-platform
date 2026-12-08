import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import 'document_models.dart';

class DocumentsRepository {
  const DocumentsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<List<DocumentAttachment>> fetchAttachments(int requestId) async {
    final response = await apiClient.fetchAttachments(
      token: token,
      requestId: requestId,
    );
    return response.map(DocumentAttachment.fromJson).toList(growable: false);
  }

  Future<DocumentAttachment> uploadAttachment({
    required int requestId,
    required String fileName,
    Uint8List? bytes,
    String? filePath,
    String ocrLanguage = '',
    String translationLanguage = '',
  }) async {
    final response = await apiClient.uploadAttachment(
      token: token,
      requestId: requestId,
      fileName: fileName,
      bytes: bytes,
      filePath: filePath,
      ocrLanguage: ocrLanguage,
      translationLanguage: translationLanguage,
    );
    return DocumentAttachment.fromJson(response);
  }

  Future<http.Response> downloadAttachment(int attachmentId) {
    return apiClient.downloadAttachment(
      token: token,
      attachmentId: attachmentId,
    );
  }
}
