import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import '../../../core/storage/offline_sync_queue.dart';
import 'document_models.dart';
import 'document_security_models.dart';

class DocumentsRepository {
  const DocumentsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;
  static final OfflineUploadQueue _uploadQueue = OfflineUploadQueue();

  Future<List<OfflineUpload>> pendingUploads() => _uploadQueue.pending();

  Future<OfflineUpload> queueUpload({
    required int requestId,
    required String fileName,
    required Uint8List bytes,
  }) {
    return _uploadQueue.enqueue(
      requestId: requestId,
      fileName: fileName,
      bytes: bytes,
    );
  }

  Future<int> retryPendingUploads() async {
    final uploads = await _uploadQueue.pending();
    var processed = 0;
    for (final upload in uploads) {
      try {
        await uploadAttachment(
          requestId: upload.requestId,
          fileName: upload.fileName,
          bytes: upload.bytes,
        );
        await _uploadQueue.remove(upload.id);
        processed++;
      } catch (_) {
        // Keep the upload queued for the next foreground/background sync pass.
      }
    }
    return processed;
  }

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

  Future<DocumentVersionHistory> fetchVersions(int attachmentId) async {
    final response = await apiClient.fetchAttachmentVersions(
      token: token,
      attachmentId: attachmentId,
    );
    return DocumentVersionHistory.fromJson(response);
  }

  Future<DocumentMetadata> fetchMetadata(int attachmentId) async {
    final response = await apiClient.fetchAttachmentMetadata(
      token: token,
      attachmentId: attachmentId,
    );
    return DocumentMetadata.fromJson(response);
  }

  Future<DocumentMetadata> refreshMetadata(int attachmentId) async {
    final response = await apiClient.refreshAttachmentMetadata(
      token: token,
      attachmentId: attachmentId,
    );
    return DocumentMetadata.fromJson(response);
  }

  Future<DocumentPrivacyScan> fetchPrivacyScan(int attachmentId) async {
    final response = await apiClient.fetchPrivacyScan(
      token: token,
      attachmentId: attachmentId,
    );
    return DocumentPrivacyScan.fromJson(response);
  }

  Future<DocumentPrivacyScan> runPrivacyScan(int attachmentId) async {
    final response = await apiClient.runPrivacyScan(
      token: token,
      attachmentId: attachmentId,
    );
    return DocumentPrivacyScan.fromJson(response);
  }

  Future<DocumentVersionComparison> compareVersion({
    required int attachmentId,
    required int versionId,
  }) async {
    final response = await apiClient.compareAttachmentVersion(
      token: token,
      attachmentId: attachmentId,
      versionId: versionId,
    );
    return DocumentVersionComparison.fromJson(response);
  }

  Future<RequestRiskAssessment> fetchRiskAssessment(int requestId) async {
    final response = await apiClient.fetchRequestRiskAssessment(
      token: token,
      requestId: requestId,
    );
    return RequestRiskAssessment.fromJson(response);
  }

  Future<RequestRiskAssessment> recalculateRiskAssessment(int requestId) async {
    final response = await apiClient.recalculateRequestRiskAssessment(
      token: token,
      requestId: requestId,
    );
    return RequestRiskAssessment.fromJson(response);
  }

  Future<http.Response> downloadVersion({
    required int attachmentId,
    required int versionId,
  }) {
    return apiClient.downloadAttachmentVersion(
      token: token,
      attachmentId: attachmentId,
      versionId: versionId,
    );
  }

  Future<Map<String, dynamic>> restoreVersion({
    required int attachmentId,
    required int versionId,
  }) {
    return apiClient.restoreAttachmentVersion(
      token: token,
      attachmentId: attachmentId,
      versionId: versionId,
    );
  }

  Future<void> correctText({
    required int attachmentId,
    required String correctedText,
  }) async {
    await apiClient.correctAttachmentText(
      token: token,
      attachmentId: attachmentId,
      correctedText: correctedText,
    );
  }

  Future<Map<String, dynamic>> reprocessAi(int attachmentId) {
    return apiClient.reprocessAttachmentAi(
      token: token,
      attachmentId: attachmentId,
    );
  }

  Future<DlpScan> fetchDlpScan(int attachmentId) async {
    final response = await apiClient.fetchDlpScan(
      token: token,
      attachmentId: attachmentId,
    );
    return DlpScan.fromJson(response);
  }

  Future<DlpScan> runDlpScan(int attachmentId) async {
    final response = await apiClient.runDlpScan(
      token: token,
      attachmentId: attachmentId,
    );
    return DlpScan.fromJson(response);
  }

  Future<AIProcessingHistoryPage> fetchAiHistory(int attachmentId) async {
    final response = await apiClient.fetchAttachmentAiHistory(
      token: token,
      attachmentId: attachmentId,
    );
    return AIProcessingHistoryPage.fromJson(response);
  }

  Future<AIProcessingRun> fetchAiHistoryDetail({
    required int attachmentId,
    required int historyId,
  }) async {
    final response = await apiClient.fetchAttachmentAiHistoryDetail(
      token: token,
      attachmentId: attachmentId,
      historyId: historyId,
    );
    return AIProcessingRun.fromJson(response);
  }

  Future<List<AIReviewQueueItem>> fetchAiReviewQueue() async {
    final response = await apiClient.fetchAiReviewQueue(token);
    return response.map(AIReviewQueueItem.fromJson).toList(growable: false);
  }

  Future<AIReviewQueueItem> decideAiReview({
    required int attachmentId,
    required String decision,
    String note = '',
  }) async {
    final response = await apiClient.submitAiReviewDecision(
      token: token,
      attachmentId: attachmentId,
      decision: decision,
      note: note,
    );
    return AIReviewQueueItem.fromJson(response);
  }

  Future<DocumentAttachment> reviewAi({
    required int attachmentId,
    required String decision,
    String note = '',
  }) async {
    final response = await apiClient.submitAiReviewDecision(
      token: token,
      attachmentId: attachmentId,
      decision: decision,
      note: note,
    );
    return DocumentAttachment.fromJson(response);
  }
}
