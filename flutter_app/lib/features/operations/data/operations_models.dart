class OperationsWorkspace {
  const OperationsWorkspace({
    required this.serviceAccounts,
    required this.automationRules,
    required this.executions,
  });

  final List<ServiceAccountSummary> serviceAccounts;
  final List<AutomationRuleSummary> automationRules;
  final List<AutomationExecutionSummary> executions;
}

class ServiceAccountSummary {
  const ServiceAccountSummary({
    required this.id,
    required this.name,
    required this.description,
    required this.isActive,
    required this.keys,
  });

  final int id;
  final String name;
  final String description;
  final bool isActive;
  final List<ServiceAccountKey> keys;

  factory ServiceAccountSummary.fromJson(Map<String, dynamic> json) {
    final rawKeys = json['keys'];
    return ServiceAccountSummary(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      description: _asString(json['description']),
      isActive: json['is_active'] == true,
      keys: rawKeys is List
          ? rawKeys
                .whereType<Map<String, dynamic>>()
                .map(ServiceAccountKey.fromJson)
                .toList(growable: false)
          : const <ServiceAccountKey>[],
    );
  }
}

class ServiceAccountKey {
  const ServiceAccountKey({
    required this.id,
    required this.prefix,
    required this.scopes,
    required this.isActive,
    required this.expiresAt,
    required this.lastUsedAt,
  });

  final int id;
  final String prefix;
  final List<String> scopes;
  final bool isActive;
  final DateTime? expiresAt;
  final DateTime? lastUsedAt;

  factory ServiceAccountKey.fromJson(Map<String, dynamic> json) {
    final scopes = json['scopes'];
    return ServiceAccountKey(
      id: _asInt(json['id']),
      prefix: _asString(json['prefix']),
      scopes: scopes is List
          ? scopes.whereType<String>().toList(growable: false)
          : const <String>[],
      isActive: json['is_active'] == true,
      expiresAt: _asDate(json['expires_at']),
      lastUsedAt: _asDate(json['last_used_at']),
    );
  }
}

class ServiceAccountSecret {
  const ServiceAccountSecret({
    required this.accountId,
    required this.name,
    required this.apiKey,
    required this.keyId,
    required this.scopes,
  });

  final int accountId;
  final String name;
  final String apiKey;
  final int keyId;
  final List<String> scopes;

  factory ServiceAccountSecret.fromJson(Map<String, dynamic> json) {
    final scopes = json['scopes'];
    return ServiceAccountSecret(
      accountId: _asInt(json['id']),
      name: _asString(json['name']),
      apiKey: _asString(json['api_key']),
      keyId: _asInt(json['key_id']),
      scopes: scopes is List
          ? scopes.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }
}

class AutomationRuleSummary {
  const AutomationRuleSummary({
    required this.id,
    required this.name,
    required this.eventType,
    required this.conditions,
    required this.actions,
    required this.isActive,
    required this.createdAt,
  });

  final int id;
  final String name;
  final String eventType;
  final Map<String, dynamic> conditions;
  final List<dynamic> actions;
  final bool isActive;
  final DateTime? createdAt;

  factory AutomationRuleSummary.fromJson(Map<String, dynamic> json) {
    final actions = json['actions'];
    return AutomationRuleSummary(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      eventType: _asString(json['event_type']),
      conditions: _asMap(json['conditions']),
      actions: actions is List ? List<dynamic>.from(actions) : const [],
      isActive: json['is_active'] == true,
      createdAt: _asDate(json['created_at']),
    );
  }
}

class AutomationExecutionSummary {
  const AutomationExecutionSummary({
    required this.id,
    required this.ruleId,
    required this.eventKey,
    required this.status,
    required this.result,
    required this.errorMessage,
    required this.executedAt,
  });

  final int id;
  final int ruleId;
  final String eventKey;
  final String status;
  final Map<String, dynamic> result;
  final String errorMessage;
  final DateTime? executedAt;

  factory AutomationExecutionSummary.fromJson(Map<String, dynamic> json) {
    return AutomationExecutionSummary(
      id: _asInt(json['id']),
      ruleId: _asInt(json['rule_id']),
      eventKey: _asString(json['event_key']),
      status: _asString(json['status']),
      result: _asMap(json['result']),
      errorMessage: _asString(json['error_message']),
      executedAt: _asDate(json['executed_at']),
    );
  }
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic> ? value : const <String, dynamic>{};
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDate(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
