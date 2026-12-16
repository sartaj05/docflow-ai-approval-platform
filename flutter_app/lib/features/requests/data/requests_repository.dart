import 'package:http/http.dart' as http;

import '../../../core/network/api_client.dart';
import '../../../core/storage/offline_json_cache.dart';
import '../../../core/storage/offline_sync_queue.dart';
import 'request_models.dart';
import 'watch_models.dart';

class RequestsRepository {
  const RequestsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;
  static final OfflineJsonCache _cache = OfflineJsonCache();
  static final OfflineSyncQueue _syncQueue = OfflineSyncQueue();

  String get _draftCacheKey => 'docflow.offline.request-drafts.$token';

  Future<List<OfflineRequestDraft>> fetchOfflineDrafts() async {
    final value = await _cache.read(_draftCacheKey);
    final rawDrafts = value?['drafts'];
    return rawDrafts is List
        ? rawDrafts
              .whereType<Map<String, dynamic>>()
              .map(OfflineRequestDraft.fromJson)
              .toList(growable: false)
        : const <OfflineRequestDraft>[];
  }

  Future<OfflineRequestDraft> saveOfflineDraft({
    required String title,
    required String category,
    required String priority,
    required String description,
    int? departmentId,
    int? workflowId,
  }) async {
    final drafts = (await fetchOfflineDrafts()).toList();
    final draft = OfflineRequestDraft(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      title: title.trim(),
      category: category,
      priority: priority,
      description: description,
      departmentId: departmentId,
      workflowId: workflowId,
      savedAt: DateTime.now(),
    );
    drafts.removeWhere((item) => item.title == draft.title);
    drafts.insert(0, draft);
    await _cache.write(_draftCacheKey, {
      'drafts': drafts.map((item) => item.toJson()).toList(growable: false),
    });
    return draft;
  }

  Future<void> deleteOfflineDraft(String id) async {
    final drafts = await fetchOfflineDrafts();
    await _cache.write(_draftCacheKey, {
      'drafts': drafts
          .where((item) => item.id != id)
          .map((item) => item.toJson())
          .toList(growable: false),
    });
  }

  Future<List<OfflineMutation>> pendingSyncMutations() => _syncQueue.pending();

  Future<OfflineSyncSummary> syncPendingMutations() {
    return _syncQueue.flush(
      (mutation) =>
          apiClient.replayOfflineMutation(token: token, mutation: mutation),
    );
  }

  Future<OfflineMutation?> resolveSyncConflict(
    String id, {
    required String strategy,
    Map<String, dynamic>? manualPayload,
  }) {
    return _syncQueue.resolveConflict(
      id,
      strategy: strategy,
      manualPayload: manualPayload,
    );
  }

  Future<RequestPage> fetchRequests({
    int page = 1,
    String? status,
    String? category,
    String? priority,
    String? query,
  }) async {
    final cacheKey = _cacheKey(
      page: page,
      status: status,
      category: category,
      priority: priority,
      query: query,
    );
    try {
      final response = await apiClient.fetchRequests(
        token: token,
        page: page,
        status: status,
        category: category,
        priority: priority,
        query: query,
      );
      await _cache.write(cacheKey, response);
      return RequestPage.fromJson(response);
    } catch (_) {
      final cached = await _cache.read(cacheKey);
      if (cached != null) return RequestPage.fromJson(cached);
      rethrow;
    }
  }

  Future<ApprovalRequestDetail> fetchRequest(int id) async {
    final response = await apiClient.fetchRequest(token: token, id: id);
    return ApprovalRequestDetail.fromJson(response);
  }

  Future<List<RequestShareLink>> fetchShareLinks(int requestId) async {
    final response = await apiClient.fetchRequestShareLinks(
      token: token,
      requestId: requestId,
    );
    return response.map(RequestShareLink.fromJson).toList(growable: false);
  }

  Future<RequestShareLink> createShareLink({
    required int requestId,
    String title = '',
    int expiresInDays = 7,
    bool allowSummaryView = true,
    bool allowArchiveDownload = false,
  }) async {
    final response = await apiClient.createRequestShareLink(
      token: token,
      requestId: requestId,
      title: title,
      expiresInDays: expiresInDays,
      allowSummaryView: allowSummaryView,
      allowArchiveDownload: allowArchiveDownload,
    );
    return RequestShareLink.fromJson(response);
  }

  Future<void> revokeShareLink({
    required int requestId,
    required int linkId,
  }) {
    return apiClient.revokeRequestShareLink(
      token: token,
      requestId: requestId,
      linkId: linkId,
    );
  }

  Future<RequestFormOptions> fetchFormOptions() async {
    final results = await Future.wait([
      apiClient.fetchWorkflows(token),
      apiClient.fetchDepartments(token),
    ]);
    return RequestFormOptions(
      workflows: results[0]
          .map(WorkflowOption.fromJson)
          .toList(growable: false),
      departments: results[1]
          .map(DepartmentOption.fromJson)
          .toList(growable: false),
    );
  }

  Future<ApprovalRequestDetail> createRequest({
    required String title,
    required String category,
    required String priority,
    required String description,
    int? departmentId,
    int? workflowId,
  }) async {
    final payload = _writePayload(
      title: title,
      category: category,
      priority: priority,
      description: description,
      departmentId: departmentId,
      workflowId: workflowId,
    );
    try {
      final response = await apiClient.createRequest(
        token: token,
        payload: payload,
      );
      return ApprovalRequestDetail.fromJson(response);
    } catch (error) {
      await _queueIfRetryable(
        error,
        method: 'POST',
        endpoint: 'requests/',
        payload: payload,
      );
      rethrow;
    }
  }

  Future<ApprovalRequestDetail> updateRequest({
    required int id,
    required String title,
    required String category,
    required String priority,
    required String description,
    int? departmentId,
    int? workflowId,
  }) async {
    final payload = _writePayload(
      title: title,
      category: category,
      priority: priority,
      description: description,
      departmentId: departmentId,
      workflowId: workflowId,
    );
    try {
      final response = await apiClient.updateRequest(
        token: token,
        id: id,
        payload: payload,
      );
      return ApprovalRequestDetail.fromJson(response);
    } catch (error) {
      await _queueIfRetryable(
        error,
        method: 'PATCH',
        endpoint: 'requests/$id/',
        payload: payload,
      );
      rethrow;
    }
  }

  Future<ApprovalRequestDetail> submitRequest(int id) async {
    try {
      final response = await apiClient.submitRequest(token: token, id: id);
      return ApprovalRequestDetail.fromJson(response);
    } catch (error) {
      await _queueIfRetryable(
        error,
        method: 'POST',
        endpoint: 'requests/$id/submit/',
        payload: const {},
      );
      rethrow;
    }
  }

  Future<ApprovalRequestDetail> cancelRequest(int id) async {
    try {
      final response = await apiClient.cancelRequest(token: token, id: id);
      return ApprovalRequestDetail.fromJson(response);
    } catch (error) {
      await _queueIfRetryable(
        error,
        method: 'POST',
        endpoint: 'requests/$id/cancel/',
        payload: const {},
      );
      rethrow;
    }
  }

  Future<ApprovalCertificate> fetchCertificate(int requestId) async {
    final response = await apiClient.fetchCertificateMetadata(
      token: token,
      requestId: requestId,
    );
    return ApprovalCertificate.fromJson(response);
  }

  Future<http.Response> downloadCertificate(int requestId) {
    return apiClient.downloadCertificatePdf(token: token, requestId: requestId);
  }

  Future<ElectronicSignature> fetchSignature(int requestId) async {
    final response = await apiClient.fetchSignature(
      token: token,
      requestId: requestId,
    );
    return ElectronicSignature.fromJson(response);
  }

  Future<ElectronicSignature> requestSignature(
    int requestId, {
    int? signerId,
    String? expiresAt,
  }) async {
    final response = await apiClient.requestSignature(
      token: token,
      requestId: requestId,
      signerId: signerId,
      expiresAt: expiresAt,
    );
    return ElectronicSignature.fromJson(response);
  }

  Future<ElectronicSignature> signRequest(
    int requestId, {
    String consentText = 'I agree to sign this approval electronically.',
  }) async {
    final response = await apiClient.signRequest(
      token: token,
      requestId: requestId,
      consentText: consentText,
    );
    return ElectronicSignature.fromJson(response);
  }

  Future<ElectronicSignature> declineSignature(
    int requestId, {
    required String reason,
  }) async {
    final response = await apiClient.declineSignature(
      token: token,
      requestId: requestId,
      reason: reason,
    );
    return ElectronicSignature.fromJson(response);
  }

  Future<ExternalSignatureEnvelope?> fetchSignatureEnvelope(
    int requestId,
  ) async {
    try {
      final response = await apiClient.fetchSignatureEnvelope(
        token: token,
        requestId: requestId,
      );
      return ExternalSignatureEnvelope.fromJson(response);
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  Future<ExternalSignatureEnvelope> sendSignatureEnvelope({
    required int requestId,
    required int providerConfigId,
  }) async {
    final response = await apiClient.sendSignatureEnvelope(
      token: token,
      requestId: requestId,
      providerConfigId: providerConfigId,
    );
    return ExternalSignatureEnvelope.fromJson(response);
  }

  Future<WatchState> setWatching({
    required int requestId,
    required bool watching,
  }) async {
    final response = await apiClient.setRequestWatching(
      token: token,
      requestId: requestId,
      watching: watching,
    );
    return WatchState.fromJson(response);
  }

  Future<List<RequestWatcher>> fetchWatchers(int requestId) async {
    final response = await apiClient.fetchRequestWatchers(
      token: token,
      requestId: requestId,
    );
    return response.map(RequestWatcher.fromJson).toList(growable: false);
  }

  Future<WatchPreferences> fetchWatchPreferences(int requestId) async {
    final response = await apiClient.fetchWatchPreferences(
      token: token,
      requestId: requestId,
    );
    return WatchPreferences.fromJson(response);
  }

  Future<WatchPreferences> updateWatchPreferences({
    required int requestId,
    required Map<String, dynamic> payload,
  }) async {
    final response = await apiClient.updateWatchPreferences(
      token: token,
      requestId: requestId,
      payload: payload,
    );
    return WatchPreferences.fromJson(response);
  }

  Map<String, dynamic> _writePayload({
    required String title,
    required String category,
    required String priority,
    required String description,
    required int? departmentId,
    required int? workflowId,
  }) {
    return {
      'title': title.trim(),
      'category': category,
      'priority': priority,
      'description': description.trim(),
      'department': departmentId,
      'workflow': workflowId,
    };
  }

  String _cacheKey({
    required int page,
    required String? status,
    required String? category,
    required String? priority,
    required String? query,
  }) {
    return [
      'docflow.requests',
      token,
      page,
      status ?? '',
      category ?? '',
      priority ?? '',
      query ?? '',
    ].join(':');
  }

  Future<void> _queueIfRetryable(
    Object error, {
    required String method,
    required String endpoint,
    required Map<String, dynamic> payload,
  }) async {
    if (error is ApiException &&
        error.statusCode >= 200 &&
        error.statusCode < 500 &&
        error.statusCode != 408 &&
        error.statusCode != 429) {
      return;
    }
    await _syncQueue.enqueue(
      method: method,
      endpoint: endpoint,
      payload: payload,
    );
  }
}
