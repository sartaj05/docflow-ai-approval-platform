import '../../../core/network/api_client.dart';

class IntegrationsRepository {
  const IntegrationsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<IntegrationWorkspace> fetchWorkspace() async {
    final values = await Future.wait([
      apiClient.fetchStorageIntegrations(token),
      apiClient.fetchAccountingIntegrations(token),
      apiClient.fetchChatIntegrations(token),
    ]);
    return IntegrationWorkspace(
      storage: values[0].map((item) => IntegrationRecord.fromJson('Storage', item)).toList(growable: false),
      accounting: values[1].map((item) => IntegrationRecord.fromJson('Accounting', item)).toList(growable: false),
      chat: values[2].map((item) => IntegrationRecord.fromJson('Chat', item)).toList(growable: false),
    );
  }

  Future<IntegrationRecord> createStorage({
    required String name,
    required String provider,
    required String accessToken,
  }) async {
    final response = await apiClient.createStorageIntegration(
      token: token,
      payload: {'name': name, 'provider': provider, 'access_token': accessToken},
    );
    return IntegrationRecord.fromJson('Storage', response);
  }

  Future<IntegrationRecord> createAccounting({
    required String name,
    required String provider,
    required String baseUrl,
    required String accessToken,
  }) async {
    final response = await apiClient.createAccountingIntegration(
      token: token,
      payload: {
        'name': name,
        'provider': provider,
        'base_url': baseUrl,
        'access_token': accessToken,
      },
    );
    return IntegrationRecord.fromJson('Accounting', response);
  }

  Future<IntegrationRecord> createChat({
    required String name,
    required String provider,
    required String webhookUrl,
  }) async {
    final response = await apiClient.createChatIntegration(
      token: token,
      payload: {
        'name': name,
        'provider': provider,
        'webhook_url': webhookUrl,
      },
    );
    return IntegrationRecord.fromJson('Chat', response);
  }

  Future<Map<String, dynamic>> syncStorage(int id) {
    return apiClient.syncStorageIntegration(token: token, integrationId: id);
  }

  Future<Map<String, dynamic>> syncAccounting({
    required int id,
    required int requestId,
  }) {
    return apiClient.syncAccountingIntegration(
      token: token,
      integrationId: id,
      requestId: requestId,
    );
  }

  Future<Map<String, dynamic>> testChat(int id) {
    return apiClient.testChatIntegration(token: token, integrationId: id);
  }
}

class IntegrationWorkspace {
  const IntegrationWorkspace({
    required this.storage,
    required this.accounting,
    required this.chat,
  });

  final List<IntegrationRecord> storage;
  final List<IntegrationRecord> accounting;
  final List<IntegrationRecord> chat;
}

class IntegrationRecord {
  const IntegrationRecord({
    required this.kind,
    required this.id,
    required this.name,
    required this.provider,
    required this.isActive,
    required this.lastSyncedAt,
    required this.lastSyncStatus,
    required this.lastSyncError,
  });

  final String kind;
  final int id;
  final String name;
  final String provider;
  final bool isActive;
  final DateTime? lastSyncedAt;
  final String lastSyncStatus;
  final String lastSyncError;

  factory IntegrationRecord.fromJson(String kind, Map<String, dynamic> json) {
    return IntegrationRecord(
      kind: kind,
      id: _asInt(json['id']),
      name: _asString(json['name']),
      provider: _asString(json['provider']),
      isActive: json['is_active'] == true,
      lastSyncedAt: _asDateTime(json['last_synced_at']),
      lastSyncStatus: _asString(json['last_sync_status']),
      lastSyncError: _asString(json['last_sync_error']),
    );
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;
String _asString(Object? value) => value is String ? value : '';
DateTime? _asDateTime(Object? value) => value is String ? DateTime.tryParse(value) : null;
