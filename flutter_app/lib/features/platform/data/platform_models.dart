class PlatformWorkspace {
  const PlatformWorkspace({
    required this.flags,
    required this.settings,
    required this.encryptionKeys,
  });

  final List<FeatureFlag> flags;
  final PlatformSettings settings;
  final List<EncryptionKeyMetadata> encryptionKeys;
}

class FeatureFlag {
  const FeatureFlag({
    required this.id,
    required this.key,
    required this.enabled,
    required this.config,
    required this.updatedAt,
  });

  final int id;
  final String key;
  final bool enabled;
  final Map<String, dynamic> config;
  final DateTime? updatedAt;

  factory FeatureFlag.fromJson(Map<String, dynamic> json) {
    return FeatureFlag(
      id: _asInt(json['id']),
      key: _asString(json['key']),
      enabled: json['enabled'] == true,
      config: _asMap(json['config']),
      updatedAt: _asDateTime(json['updated_at']),
    );
  }
}

class PlatformSettings {
  const PlatformSettings({
    required this.id,
    required this.maintenanceEnabled,
    required this.maintenanceMessage,
    required this.apiRateLimitPerMinute,
    required this.updatedAt,
  });

  final int id;
  final bool maintenanceEnabled;
  final String maintenanceMessage;
  final int apiRateLimitPerMinute;
  final DateTime? updatedAt;

  factory PlatformSettings.fromJson(Map<String, dynamic> json) {
    return PlatformSettings(
      id: _asInt(json['id']),
      maintenanceEnabled: json['maintenance_enabled'] == true,
      maintenanceMessage: _asString(json['maintenance_message']),
      apiRateLimitPerMinute: _asInt(json['api_rate_limit_per_minute']),
      updatedAt: _asDateTime(json['updated_at']),
    );
  }
}

class EncryptionKeyMetadata {
  const EncryptionKeyMetadata({
    required this.id,
    required this.version,
    required this.isActive,
    required this.createdAt,
    required this.retiredAt,
  });

  final int id;
  final int version;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? retiredAt;

  factory EncryptionKeyMetadata.fromJson(Map<String, dynamic> json) {
    return EncryptionKeyMetadata(
      id: _asInt(json['id']),
      version: _asInt(json['version']),
      isActive: json['is_active'] == true,
      createdAt: _asDateTime(json['created_at']),
      retiredAt: _asDateTime(json['retired_at']),
    );
  }
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic> ? value : const <String, dynamic>{};
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
