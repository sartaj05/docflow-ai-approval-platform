import '../../../core/network/api_client.dart';
import 'platform_models.dart';

class PlatformRepository {
  const PlatformRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<PlatformWorkspace> fetchWorkspace() async {
    final responses = await Future.wait([
      apiClient.fetchFeatureFlags(token),
      apiClient.fetchPlatformSettings(token),
      apiClient.fetchEncryptionKeys(token),
    ]);
    return PlatformWorkspace(
      flags: (responses[0] as List<Map<String, dynamic>>)
          .map(FeatureFlag.fromJson)
          .toList(growable: false),
      settings: PlatformSettings.fromJson(responses[1] as Map<String, dynamic>),
      encryptionKeys: (responses[2] as List<Map<String, dynamic>>)
          .map(EncryptionKeyMetadata.fromJson)
          .toList(growable: false),
    );
  }

  Future<FeatureFlag> saveFeatureFlag({
    required String key,
    required bool enabled,
    required Map<String, dynamic> config,
  }) async {
    final response = await apiClient.saveFeatureFlag(
      token: token,
      key: key,
      enabled: enabled,
      config: config,
    );
    return FeatureFlag.fromJson(response);
  }

  Future<PlatformSettings> updateSettings({
    required bool maintenanceEnabled,
    required String maintenanceMessage,
    required int apiRateLimitPerMinute,
  }) async {
    final response = await apiClient.updatePlatformSettings(
      token: token,
      maintenanceEnabled: maintenanceEnabled,
      maintenanceMessage: maintenanceMessage,
      apiRateLimitPerMinute: apiRateLimitPerMinute,
    );
    return PlatformSettings.fromJson(response);
  }

  Future<EncryptionKeyMetadata> rotateEncryptionKey() async {
    final response = await apiClient.rotateEncryptionKey(token);
    return EncryptionKeyMetadata.fromJson(response);
  }
}
