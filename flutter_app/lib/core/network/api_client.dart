import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../storage/offline_sync_queue.dart';

class ApiException implements Exception {
  const ApiException({required this.statusCode, required this.message});

  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = baseUrl ?? AppConfig.apiBaseUrl;

  final http.Client _client;
  final String _baseUrl;

  Future<Map<String, dynamic>> issueToken({
    required String username,
    required String password,
  }) async {
    final basicCredentials = base64Encode(utf8.encode('$username:$password'));
    final response = await _client.post(
      _endpoint('auth/token/'),
      headers: {
        'Accept': 'application/json',
        'Authorization': 'Basic $basicCredentials',
      },
    );

    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> refreshAccessToken(String refreshToken) async {
    final response = await _client.post(
      _endpoint('auth/token/refresh/'),
      headers: _jsonHeaders,
      body: jsonEncode({'refresh_token': refreshToken}),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> logoutAll(String token) async {
    final response = await _client.post(
      _endpoint('auth/logout-all/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> startOidcLogin({
    required int providerId,
    String? redirectUri,
  }) async {
    final response = await _client.get(
      _endpoint(
        'auth/sso/$providerId/start/',
        queryParameters: {
          if (redirectUri != null && redirectUri.isNotEmpty)
            'redirect_uri': redirectUri,
        },
      ),
      headers: const {'Accept': 'application/json'},
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchProfile(String token) async {
    final response = await _client.get(
      _endpoint('profile/'),
      headers: _tokenHeaders(token),
    );

    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchRequests({
    required String token,
    int page = 1,
    String? status,
    String? category,
    String? priority,
    String? query,
  }) async {
    final queryParameters = <String, String>{'page': '$page'};
    _addQueryParameter(queryParameters, 'status', status);
    _addQueryParameter(queryParameters, 'category', category);
    _addQueryParameter(queryParameters, 'priority', priority);
    _addQueryParameter(queryParameters, 'q', query);

    final response = await _client.get(
      _endpoint('requests/', queryParameters: queryParameters),
      headers: _tokenHeaders(token),
    );

    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchRequest({
    required String token,
    required int id,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$id/'),
      headers: _tokenHeaders(token),
    );

    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchRequestShareLinks({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/share-links/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createRequestShareLink({
    required String token,
    required int requestId,
    String title = '',
    int expiresInDays = 7,
    bool allowSummaryView = true,
    bool allowArchiveDownload = false,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$requestId/share-links/create/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'title': title,
        'expires_in_days': expiresInDays,
        'allow_summary_view': allowSummaryView,
        'allow_archive_download': allowArchiveDownload,
      }),
    );
    return _decodeMap(response);
  }

  Future<void> revokeRequestShareLink({
    required String token,
    required int requestId,
    required int linkId,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$requestId/share-links/$linkId/revoke/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchWorkflows(String token) async {
    final response = await _client.get(
      _endpoint('workflows/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> fetchManagedWorkflows(String token) async {
    final response = await _client.get(
      _endpoint('workflows/manage/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> fetchWorkflowRevisions({
    required String token,
    required int workflowId,
  }) async {
    final response = await _client.get(
      _endpoint('workflows/manage/$workflowId/revisions/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> publishWorkflow({
    required String token,
    required int workflowId,
  }) async {
    final response = await _client.post(
      _endpoint('workflows/manage/$workflowId/publish/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> rollbackWorkflow({
    required String token,
    required int workflowId,
    required int revisionId,
  }) async {
    final response = await _client.post(
      _endpoint('workflows/manage/$workflowId/rollback/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'revision_id': revisionId}),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchDepartments(String token) async {
    final response = await _client.get(
      _endpoint('departments/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createRequest({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('requests/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateRequest({
    required String token,
    required int id,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('requests/$id/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> replayOfflineMutation({
    required String token,
    required OfflineMutation mutation,
  }) async {
    final uri = _endpoint(mutation.endpoint);
    final headers = _jsonTokenHeaders(token);
    final body = jsonEncode(mutation.payload);
    final response = switch (mutation.method.toUpperCase()) {
      'POST' => await _client.post(uri, headers: headers, body: body),
      'PUT' => await _client.put(uri, headers: headers, body: body),
      _ => await _client.patch(uri, headers: headers, body: body),
    };
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> submitRequest({
    required String token,
    required int id,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$id/submit/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> cancelRequest({
    required String token,
    required int id,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$id/cancel/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchCertificateMetadata({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/certificate/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<http.Response> downloadCertificatePdf({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/certificate.pdf/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
    return response;
  }

  Future<Map<String, dynamic>> fetchSignature({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/signature/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> requestSignature({
    required String token,
    required int requestId,
    int? signerId,
    String? expiresAt,
  }) async {
    final payload = <String, dynamic>{};
    if (signerId != null) payload['signer_id'] = signerId;
    if (expiresAt != null && expiresAt.isNotEmpty) {
      payload['expires_at'] = expiresAt;
    }
    final response = await _client.post(
      _endpoint('requests/$requestId/signature/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> signRequest({
    required String token,
    required int requestId,
    String consentText = 'I agree to sign this approval electronically.',
  }) {
    return _signatureAction(
      token: token,
      requestId: requestId,
      action: 'sign',
      payload: {'consent': true, 'consent_text': consentText},
    );
  }

  Future<Map<String, dynamic>> declineSignature({
    required String token,
    required int requestId,
    required String reason,
  }) {
    return _signatureAction(
      token: token,
      requestId: requestId,
      action: 'decline',
      payload: {'reason': reason},
    );
  }

  Future<List<Map<String, dynamic>>> fetchSignatureProviders(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('signatures/providers/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createSignatureProvider({
    required String token,
    required String provider,
    required String name,
    required String apiBaseUrl,
    required String accessToken,
    String? accountId,
  }) async {
    final response = await _client.post(
      _endpoint('signatures/providers/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'provider': provider,
        'name': name,
        'api_base_url': apiBaseUrl,
        'access_token': accessToken,
        if (accountId != null && accountId.isNotEmpty) 'account_id': accountId,
      }),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchSignatureEnvelope({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/signature/provider/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> sendSignatureEnvelope({
    required String token,
    required int requestId,
    required int providerConfigId,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$requestId/signature/provider/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'provider_config_id': providerConfigId}),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> _signatureAction({
    required String token,
    required int requestId,
    required String action,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$requestId/signature/$action/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchApprovalInbox(String token) async {
    final response = await _client.get(
      _endpoint('inbox/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> fetchApprovalReminders({
    required String token,
    int? requestId,
  }) async {
    final response = await _client.get(
      _endpoint(
        'reminders/',
        queryParameters: {
          if (requestId != null) 'request_id': '$requestId',
        },
      ),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> sendApprovalReminder({
    required String token,
    required int stepId,
    String message = '',
  }) async {
    final response = await _client.post(
      _endpoint('approval-steps/$stepId/reminders/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'message': message}),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> performApprovalAction({
    required String token,
    required int stepId,
    required String action,
    required String comment,
  }) async {
    final response = await _client.post(
      _endpoint('approval-steps/$stepId/$action/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'comment': comment}),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> performBulkApprovalAction({
    required String token,
    required List<int> stepIds,
    required String action,
    String comment = '',
  }) async {
    final response = await _client.post(
      _endpoint('inbox/bulk-action/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'step_ids': stepIds,
        'action': action,
        'comment': comment,
        'confirm': action == 'approve' || action == 'reject',
      }),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchNotifications({
    required String token,
    String status = 'all',
    String? notificationType,
    int page = 1,
  }) async {
    final queryParameters = <String, String>{'status': status, 'page': '$page'};
    _addQueryParameter(queryParameters, 'notification_type', notificationType);

    final response = await _client.get(
      _endpoint('notifications/', queryParameters: queryParameters),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchNotificationUpdates({
    required String token,
    DateTime? since,
  }) async {
    final queryParameters = <String, String>{};
    if (since != null) {
      queryParameters['since'] = since.toUtc().toIso8601String();
    }

    final response = await _client.get(
      _endpoint('notifications/updates/', queryParameters: queryParameters),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchNotificationDeliveries({
    required String token,
    String? status,
    int page = 1,
  }) async {
    final queryParameters = <String, String>{'page': '$page'};
    _addQueryParameter(queryParameters, 'status', status);
    final response = await _client.get(
      _endpoint('notifications/deliveries/', queryParameters: queryParameters),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> retryNotificationDelivery({
    required String token,
    required int deliveryId,
  }) async {
    final response = await _client.post(
      _endpoint('notifications/deliveries/$deliveryId/retry/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> markNotificationRead({
    required String token,
    required int notificationId,
  }) async {
    final response = await _client.post(
      _endpoint('notifications/$notificationId/read/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> markAllNotificationsRead(String token) async {
    final response = await _client.post(
      _endpoint('notifications/read-all/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchNotificationPreferences(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('notifications/preferences/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateNotificationPreferences({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('notifications/preferences/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> registerPushDevice({
    required String token,
    required String pushToken,
    required String platform,
  }) async {
    final response = await _client.post(
      _endpoint('notifications/push-devices/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'token': pushToken, 'platform': platform}),
    );
    return _decodeMap(response);
  }

  Future<void> unregisterPushDevice({
    required String token,
    required String pushToken,
  }) async {
    final response = await _client.delete(
      _endpoint('notifications/push-devices/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'token': pushToken}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Future<Map<String, dynamic>> fetchReportSummary({
    required String token,
    Map<String, String> filters = const {},
  }) async {
    final response = await _client.get(
      _endpoint('reports/summary/', queryParameters: filters),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchScheduledReports(String token) async {
    final response = await _client.get(
      _endpoint('reports/schedules/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createScheduledReport({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('reports/schedules/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateScheduledReport({
    required String token,
    required int scheduleId,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('reports/schedules/$scheduleId/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<void> deleteScheduledReport({
    required String token,
    required int scheduleId,
  }) async {
    final response = await _client.delete(
      _endpoint('reports/schedules/$scheduleId/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Future<List<Map<String, dynamic>>> fetchScheduledReportExecutions({
    required String token,
    required int scheduleId,
  }) async {
    final response = await _client.get(
      _endpoint('reports/schedules/$scheduleId/executions/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> fetchReportDownloadHistory(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('reports/download-history/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> fetchStorageIntegrations(String token) async {
    final response = await _client.get(
      _endpoint('integrations/storage/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createStorageIntegration({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('integrations/storage/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> syncStorageIntegration({
    required String token,
    required int integrationId,
  }) async {
    final response = await _client.post(
      _endpoint('integrations/storage/$integrationId/sync/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchAccountingIntegrations(String token) async {
    final response = await _client.get(
      _endpoint('integrations/accounting/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createAccountingIntegration({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('integrations/accounting/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> syncAccountingIntegration({
    required String token,
    required int integrationId,
    required int requestId,
  }) async {
    final response = await _client.post(
      _endpoint('integrations/accounting/$integrationId/sync/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'request_id': requestId}),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchChatIntegrations(String token) async {
    final response = await _client.get(
      _endpoint('integrations/chat/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createChatIntegration({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('integrations/chat/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> testChatIntegration({
    required String token,
    required int integrationId,
  }) async {
    final response = await _client.post(
      _endpoint('integrations/chat/$integrationId/test/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchDataMigrationJobs(String token) async {
    final response = await _client.get(
      _endpoint('data/migrations/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createDataMigration({
    required String token,
    required String kind,
    required Map<String, dynamic> payload,
    bool dryRun = false,
  }) async {
    final response = await _client.post(
      _endpoint('data/migrations/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'kind': kind, 'payload': payload, 'dry_run': dryRun}),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchDataMigration({
    required String token,
    required int jobId,
  }) async {
    final response = await _client.get(
      _endpoint('data/migrations/$jobId/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> restoreDataMigration({
    required String token,
    required int jobId,
  }) async {
    final response = await _client.post(
      _endpoint('data/migrations/$jobId/restore/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<http.Response> downloadReportCsv({
    required String token,
    required String reportPath,
    Map<String, String> filters = const {},
  }) async {
    final response = await _client.get(
      _endpoint(reportPath, queryParameters: filters),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
    return response;
  }

  Future<Map<String, dynamic>> fetchAuditLogs({
    required String token,
    int page = 1,
    String? action,
    String? dateFrom,
    String? dateTo,
  }) async {
    final queryParameters = <String, String>{'page': '$page'};
    _addQueryParameter(queryParameters, 'action', action);
    _addQueryParameter(queryParameters, 'date_from', dateFrom);
    _addQueryParameter(queryParameters, 'date_to', dateTo);
    final response = await _client.get(
      _endpoint('audit-logs/', queryParameters: queryParameters),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchComplianceSummary(String token) async {
    final response = await _client.get(
      _endpoint('compliance/summary/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchRetentionPolicy(String token) async {
    final response = await _client.get(
      _endpoint('compliance/retention/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateRetentionPolicy({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('compliance/retention/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchAIPromptTemplates(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('ai-governance/prompts/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createAIPromptTemplate({
    required String token,
    required String name,
    required String systemPrompt,
    required bool isActive,
  }) async {
    final response = await _client.post(
      _endpoint('ai-governance/prompts/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'name': name,
        'system_prompt': systemPrompt,
        'is_active': isActive,
      }),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchAIModelConfigs(String token) async {
    final response = await _client.get(
      _endpoint('ai-governance/models/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createAIModelConfig({
    required String token,
    required String provider,
    required String modelName,
    required int? promptId,
    required double temperature,
    required bool isActive,
  }) async {
    final payload = <String, dynamic>{
      'provider': provider,
      'model_name': modelName,
      'temperature': temperature,
      'is_active': isActive,
    };
    if (promptId != null) payload['prompt_id'] = promptId;
    final response = await _client.post(
      _endpoint('ai-governance/models/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchAIEvaluations(String token) async {
    final response = await _client.get(
      _endpoint('ai-governance/evaluations/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> submitAIEvaluationFeedback({
    required String token,
    required int evaluationId,
    required double? score,
    required String feedback,
    required String feedbackLabel,
    required String expectedCategory,
    required String expectedRiskLevel,
  }) async {
    final payload = <String, dynamic>{
      'feedback': feedback,
      'feedback_label': feedbackLabel,
      'expected_category': expectedCategory,
      'expected_risk_level': expectedRiskLevel,
    };
    if (score != null) payload['score'] = score;
    final response = await _client.post(
      _endpoint('ai-governance/evaluations/$evaluationId/feedback/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchAIModelDrift(
    String token, {
    String? modelVersion,
  }) async {
    final queryParameters = <String, String>{};
    _addQueryParameter(queryParameters, 'model_version', modelVersion);
    final response = await _client.get(
      _endpoint('ai-governance/drift/', queryParameters: queryParameters),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchFeatureFlags(String token) async {
    final response = await _client.get(
      _endpoint('platform/feature-flags/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> saveFeatureFlag({
    required String token,
    required String key,
    required bool enabled,
    required Map<String, dynamic> config,
  }) async {
    final response = await _client.post(
      _endpoint('platform/feature-flags/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'key': key, 'enabled': enabled, 'config': config}),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchPlatformSettings(String token) async {
    final response = await _client.get(
      _endpoint('platform/settings/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updatePlatformSettings({
    required String token,
    required bool maintenanceEnabled,
    required String maintenanceMessage,
    required int apiRateLimitPerMinute,
  }) async {
    final response = await _client.patch(
      _endpoint('platform/settings/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'maintenance_enabled': maintenanceEnabled,
        'maintenance_message': maintenanceMessage,
        'api_rate_limit_per_minute': apiRateLimitPerMinute,
      }),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchEncryptionKeys(String token) async {
    final response = await _client.get(
      _endpoint('security/encryption-keys/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> rotateEncryptionKey(String token) async {
    final response = await _client.post(
      _endpoint('security/encryption-keys/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchDocumentSecurityPolicy(String token) async {
    final response = await _client.get(
      _endpoint('documents/security-policy/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateDocumentSecurityPolicy({
    required String token,
    required bool watermarkEnabled,
    required String watermarkText,
    required bool requireDlpScan,
    required bool blockDownloadOnDlp,
    required List<String> allowedDownloadRoles,
  }) async {
    final response = await _client.post(
      _endpoint('documents/security-policy/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'watermark_enabled': watermarkEnabled,
        'watermark_text': watermarkText,
        'require_dlp_scan': requireDlpScan,
        'block_download_on_dlp': blockDownloadOnDlp,
        'allowed_download_roles': allowedDownloadRoles,
      }),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchDlpScan({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.get(
      _endpoint('documents/$attachmentId/dlp-scan/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> runDlpScan({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.post(
      _endpoint('documents/$attachmentId/dlp-scan/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchLegalHolds(String token) async {
    final response = await _client.get(
      _endpoint('compliance/legal-holds/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createLegalHold({
    required String token,
    required String name,
    required String reason,
    required String scope,
    int? documentRequestId,
  }) async {
    final payload = <String, dynamic>{
      'name': name,
      'reason': reason,
      'scope': scope,
    };
    if (documentRequestId != null) {
      payload['document_request_id'] = documentRequestId;
    }
    final response = await _client.post(
      _endpoint('compliance/legal-holds/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> releaseLegalHold({
    required String token,
    required int holdId,
  }) async {
    final response = await _client.post(
      _endpoint('compliance/legal-holds/$holdId/release/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchDsarExports(String token) async {
    final response = await _client.get(
      _endpoint('compliance/dsar/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createDsarExport({
    required String token,
    required String email,
  }) async {
    final response = await _client.post(
      _endpoint('compliance/dsar/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'email': email}),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchEvidencePacks(String token) async {
    final response = await _client.get(
      _endpoint('compliance/evidence-packs/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createEvidencePack({
    required String token,
    required String name,
    required String periodStart,
    required String periodEnd,
  }) async {
    final payload = <String, dynamic>{
      'name': name,
      'period_start': periodStart,
      'period_end': periodEnd,
    };
    final response = await _client.post(
      _endpoint('compliance/evidence-packs/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchAttestationSchedules(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('compliance/attestations/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createAttestationSchedule({
    required String token,
    required String name,
    required String cadence,
    required List<String> recipientEmails,
  }) async {
    final response = await _client.post(
      _endpoint('compliance/attestations/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'name': name,
        'cadence': cadence,
        'recipient_emails': recipientEmails,
      }),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> verifyAuditChain(String token) async {
    final response = await _client.get(
      _endpoint('audit-logs/verify/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode == 409) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    }
    return _decodeMap(response);
  }

  Future<http.Response> downloadAuditCsv(String token) async {
    final response = await _client.get(
      _endpoint('audit-logs/export/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
    return response;
  }

  Future<List<Map<String, dynamic>>> fetchPolicies(String token) async {
    final response = await _client.get(
      _endpoint('policies/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> simulatePolicy({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('policies/simulate/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateProfile({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('profile/contact/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchAdminUsers(String token) async {
    final response = await _client.get(
      _endpoint('users/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createAdminUser({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('users/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> createOrganizationInvitation({
    required String token,
    required String email,
    required String role,
  }) async {
    final response = await _client.post(
      _endpoint('invitations/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'email': email.trim(), 'role': role.trim().toUpperCase()}),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateAdminUser({
    required String token,
    required int userId,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('users/$userId/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> resetAdminUserPassword({
    required String token,
    required int userId,
  }) async {
    final response = await _client.post(
      _endpoint('users/$userId/reset-password/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchIdentityProviders(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('identity/providers/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createIdentityProvider({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('identity/providers/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchScimTokens(String token) async {
    final response = await _client.get(
      _endpoint('identity/scim-tokens/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createScimToken({
    required String token,
    required String name,
  }) async {
    final response = await _client.post(
      _endpoint('identity/scim-tokens/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'name': name}),
    );
    return _decodeMap(response);
  }

  Future<void> revokeScimToken({
    required String token,
    required int tokenId,
  }) async {
    final response = await _client.delete(
      _endpoint('identity/scim-tokens/'),
      headers: {..._jsonTokenHeaders(token)},
      body: jsonEncode({'id': tokenId}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Future<List<Map<String, dynamic>>> fetchWebhookEndpoints(String token) async {
    final response = await _client.get(
      _endpoint('webhooks/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createWebhookEndpoint({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('webhooks/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateWebhookEndpoint({
    required String token,
    required int endpointId,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('webhooks/$endpointId/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<void> deleteWebhookEndpoint({
    required String token,
    required int endpointId,
  }) async {
    final response = await _client.delete(
      _endpoint('webhooks/$endpointId/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Future<List<Map<String, dynamic>>> fetchWebhookDeliveries(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('webhooks/deliveries/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> replayWebhookDelivery({
    required String token,
    required int deliveryId,
  }) async {
    final response = await _client.post(
      _endpoint('webhooks/deliveries/$deliveryId/replay/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchRequestTemplates(String token) async {
    final response = await _client.get(
      _endpoint('templates/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> useRequestTemplate({
    required String token,
    required int templateId,
  }) async {
    final response = await _client.post(
      _endpoint('templates/$templateId/use/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchDelegations(String token) async {
    final response = await _client.get(
      _endpoint('delegations/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> fetchDelegationCandidates(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('delegation-candidates/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createDelegation({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('delegations/create/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> deactivateDelegation({
    required String token,
    required int delegationId,
  }) async {
    final response = await _client.post(
      _endpoint('delegations/$delegationId/deactivate/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> setRequestWatching({
    required String token,
    required int requestId,
    required bool watching,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$requestId/watch/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'watching': watching}),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchRequestWatchers({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/watchers/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> fetchWatchPreferences({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/watch/preferences/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateWatchPreferences({
    required String token,
    required int requestId,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('requests/$requestId/watch/preferences/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchRequestTimeline({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/timeline/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> fetchRequestDiscussion({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/discussion/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createRequestDiscussionComment({
    required String token,
    required int requestId,
    required String message,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$requestId/discussion/comments/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'message': message}),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchRequestAudit({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/audit/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> search({
    required String token,
    Map<String, String> filters = const {},
  }) async {
    final response = await _client.get(
      _endpoint('search/', queryParameters: filters),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> semanticSearch({
    required String token,
    required String query,
    Map<String, String> filters = const {},
  }) async {
    final queryParameters = <String, String>{'q': query.trim(), ...filters};
    final response = await _client.get(
      _endpoint('search/semantic/', queryParameters: queryParameters),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchSearchAlerts(String token) async {
    final response = await _client.get(
      _endpoint('search/alerts/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createSearchAlert({
    required String token,
    required String name,
    required String query,
    required Map<String, dynamic> filters,
    required String frequency,
  }) async {
    final response = await _client.post(
      _endpoint('search/alerts/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'name': name,
        'query': query,
        'filters': filters,
        'frequency': frequency,
      }),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateSearchAlert({
    required String token,
    required int alertId,
    String? name,
    String? query,
    Map<String, dynamic>? filters,
    String? frequency,
    bool? isActive,
  }) async {
    final payload = <String, dynamic>{};
    if (name != null) payload['name'] = name;
    if (query != null) payload['query'] = query;
    if (filters != null) payload['filters'] = filters;
    if (frequency != null) payload['frequency'] = frequency;
    if (isActive != null) payload['is_active'] = isActive;
    final response = await _client.patch(
      _endpoint('search/alerts/$alertId/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<void> deleteSearchAlert({
    required String token,
    required int alertId,
  }) async {
    final response = await _client.delete(
      _endpoint('search/alerts/$alertId/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Future<List<Map<String, dynamic>>> fetchServiceAccounts(String token) async {
    final response = await _client.get(
      _endpoint('service-accounts/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createServiceAccount({
    required String token,
    required String name,
    required String description,
    required List<String> scopes,
  }) async {
    final response = await _client.post(
      _endpoint('service-accounts/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'name': name,
        'description': description,
        'scopes': scopes,
      }),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> issueServiceAccountKey({
    required String token,
    required int accountId,
    required List<String> scopes,
  }) async {
    final response = await _client.post(
      _endpoint('service-accounts/$accountId/keys/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'scopes': scopes}),
    );
    return _decodeMap(response);
  }

  Future<void> revokeServiceAccountKey({
    required String token,
    required int accountId,
    required int keyId,
  }) async {
    final response = await _client.delete(
      _endpoint('service-accounts/$accountId/keys/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'key_id': keyId}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Future<List<Map<String, dynamic>>> fetchAutomationRules(String token) async {
    final response = await _client.get(
      _endpoint('automation/rules/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createAutomationRule({
    required String token,
    required String name,
    required String eventType,
    required Map<String, dynamic> conditions,
    required List<dynamic> actions,
    required bool isActive,
  }) async {
    final response = await _client.post(
      _endpoint('automation/rules/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({
        'name': name,
        'event_type': eventType,
        'conditions': conditions,
        'actions': actions,
        'is_active': isActive,
      }),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchAutomationExecutions(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('automation/executions/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<List<Map<String, dynamic>>> fetchBillingPlans(String token) async {
    final response = await _client.get(
      _endpoint('billing/plans/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> fetchBillingSubscription(String token) async {
    final response = await _client.get(
      _endpoint('billing/subscription/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateBillingSubscription({
    required String token,
    required String planCode,
    String? status,
    String? externalCustomerId,
  }) async {
    final payload = <String, dynamic>{'plan_code': planCode};
    if (status != null && status.isNotEmpty) payload['status'] = status;
    if (externalCustomerId != null && externalCustomerId.isNotEmpty) {
      payload['external_customer_id'] = externalCustomerId;
    }
    final response = await _client.post(
      _endpoint('billing/subscription/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchBillingUsage(String token) async {
    final response = await _client.get(
      _endpoint('billing/usage/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchSearchSuggestions({
    required String token,
    required String query,
  }) async {
    final response = await _client.get(
      _endpoint('search/suggestions/', queryParameters: {'q': query}),
      headers: _tokenHeaders(token),
    );
    final decoded = _decodeMap(response)['suggestions'];
    return decoded is List
        ? decoded.whereType<Map<String, dynamic>>().toList(growable: false)
        : const <Map<String, dynamic>>[];
  }

  Future<List<Map<String, dynamic>>> fetchSavedSearchFilters(
    String token,
  ) async {
    final response = await _client.get(
      _endpoint('search/saved-filters/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> createSavedSearchFilter({
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(
      _endpoint('search/saved-filters/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> updateSavedSearchFilter({
    required String token,
    required int filterId,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.patch(
      _endpoint('search/saved-filters/$filterId/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode(payload),
    );
    return _decodeMap(response);
  }

  Future<void> deleteSavedSearchFilter({
    required String token,
    required int filterId,
  }) async {
    final response = await _client.delete(
      _endpoint('search/saved-filters/$filterId/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Future<List<Map<String, dynamic>>> fetchAttachments({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/attachments/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> uploadAttachment({
    required String token,
    required int requestId,
    required String fileName,
    Uint8List? bytes,
    String? filePath,
    String ocrLanguage = '',
    String translationLanguage = '',
  }) async {
    final request = http.MultipartRequest(
      'POST',
      _endpoint('requests/$requestId/attachments/'),
    );
    request.headers.addAll(_tokenHeaders(token));
    if (ocrLanguage.trim().isNotEmpty) {
      request.fields['ocr_language'] = ocrLanguage.trim();
    }
    if (translationLanguage.trim().isNotEmpty) {
      request.fields['translation_language'] = translationLanguage.trim();
    }

    if (bytes != null) {
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: fileName),
      );
    } else if (filePath != null && filePath.isNotEmpty) {
      request.files.add(await http.MultipartFile.fromPath('file', filePath));
    } else {
      throw const ApiException(
        statusCode: 400,
        message: 'The selected file could not be read.',
      );
    }

    final streamedResponse = await _client.send(request);
    final response = await http.Response.fromStream(streamedResponse);
    return _decodeMap(response);
  }

  Future<http.Response> downloadAttachment({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.get(
      _endpoint('attachments/$attachmentId/download/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
    return response;
  }

  Future<Map<String, dynamic>> fetchAttachmentVersions({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.get(
      _endpoint('attachments/$attachmentId/versions/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchAttachmentMetadata({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.get(
      _endpoint('attachments/$attachmentId/metadata/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> refreshAttachmentMetadata({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.post(
      _endpoint('attachments/$attachmentId/metadata/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchPrivacyScan({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.get(
      _endpoint('attachments/$attachmentId/privacy-scan/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> runPrivacyScan({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.post(
      _endpoint('attachments/$attachmentId/privacy-scan/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> compareAttachmentVersion({
    required String token,
    required int attachmentId,
    required int versionId,
  }) async {
    final response = await _client.get(
      _endpoint('attachments/$attachmentId/versions/$versionId/compare/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchRequestRiskAssessment({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.get(
      _endpoint('requests/$requestId/risk-assessment/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> recalculateRequestRiskAssessment({
    required String token,
    required int requestId,
  }) async {
    final response = await _client.post(
      _endpoint('requests/$requestId/risk-assessment/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<http.Response> downloadAttachmentVersion({
    required String token,
    required int attachmentId,
    required int versionId,
  }) async {
    final response = await _client.get(
      _endpoint('attachments/$attachmentId/versions/$versionId/download/'),
      headers: _tokenHeaders(token),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
    return response;
  }

  Future<Map<String, dynamic>> restoreAttachmentVersion({
    required String token,
    required int attachmentId,
    required int versionId,
  }) async {
    final response = await _client.post(
      _endpoint('attachments/$attachmentId/versions/$versionId/restore/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> correctAttachmentText({
    required String token,
    required int attachmentId,
    required String correctedText,
  }) async {
    final response = await _client.patch(
      _endpoint('attachments/$attachmentId/manual-correction/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'corrected_text': correctedText}),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> reprocessAttachmentAi({
    required String token,
    required int attachmentId,
  }) async {
    final response = await _client.post(
      _endpoint('attachments/$attachmentId/reprocess-ai/'),
      headers: _jsonTokenHeaders(token),
      body: '{}',
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchAttachmentAiHistory({
    required String token,
    required int attachmentId,
    int page = 1,
  }) async {
    final response = await _client.get(
      _endpoint(
        'attachments/$attachmentId/ai-history/',
        queryParameters: {'page': '$page'},
      ),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<Map<String, dynamic>> fetchAttachmentAiHistoryDetail({
    required String token,
    required int attachmentId,
    required int historyId,
  }) async {
    final response = await _client.get(
      _endpoint('attachments/$attachmentId/ai-history/$historyId/'),
      headers: _tokenHeaders(token),
    );
    return _decodeMap(response);
  }

  Future<List<Map<String, dynamic>>> fetchAiReviewQueue(String token) async {
    final response = await _client.get(
      _endpoint('ai-review/queue/'),
      headers: _tokenHeaders(token),
    );
    return _decodeList(response);
  }

  Future<Map<String, dynamic>> submitAiReviewDecision({
    required String token,
    required int attachmentId,
    required String decision,
    String note = '',
  }) async {
    final response = await _client.post(
      _endpoint('ai-review/$attachmentId/decision/'),
      headers: _jsonTokenHeaders(token),
      body: jsonEncode({'decision': decision, 'note': note}),
    );
    return _decodeMap(response);
  }

  Future<void> revokeToken(String token) async {
    final response = await _client.delete(
      _endpoint('auth/token/'),
      headers: _tokenHeaders(token),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }
  }

  Uri _endpoint(String path, {Map<String, String>? queryParameters}) {
    final base = _baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/';
    final relativePath = path.startsWith('/') ? path.substring(1) : path;
    return Uri.parse(
      '$base$relativePath',
    ).replace(queryParameters: queryParameters);
  }

  void _addQueryParameter(
    Map<String, String> parameters,
    String name,
    String? value,
  ) {
    final normalized = value?.trim();
    if (normalized != null && normalized.isNotEmpty) {
      parameters[name] = normalized;
    }
  }

  Map<String, String> _tokenHeaders(String token) => {
    'Accept': 'application/json',
    'Authorization': 'Token $token',
  };

  Map<String, String> get _jsonHeaders => const {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };

  Map<String, String> _jsonTokenHeaders(String token) => {
    ..._tokenHeaders(token),
    'Content-Type': 'application/json',
  };

  Map<String, dynamic> _decodeMap(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'The server returned an unexpected response.',
      );
    }

    return decoded;
  }

  List<Map<String, dynamic>> _decodeList(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _exceptionFrom(response);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'The server returned an unexpected list response.',
      );
    }

    return decoded.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  ApiException _exceptionFrom(http.Response response) {
    var message = 'Request failed with status ${response.statusCode}.';

    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.trim().isNotEmpty) {
          message = detail;
        }
      }
    } on FormatException {
      // Keep the status-based fallback for non-JSON responses.
    }

    return ApiException(statusCode: response.statusCode, message: message);
  }
}
