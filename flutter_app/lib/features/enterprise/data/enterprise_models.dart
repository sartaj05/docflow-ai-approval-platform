class EnterpriseUser {
  const EnterpriseUser({
    required this.id,
    required this.username,
    required this.email,
    required this.name,
    required this.role,
    required this.department,
    required this.isActive,
  });

  final int id;
  final String username;
  final String email;
  final String name;
  final String role;
  final String? department;
  final bool isActive;

  factory EnterpriseUser.fromJson(Map<String, dynamic> json) {
    return EnterpriseUser(
      id: _asInt(json['id']),
      username: _asString(json['username']),
      email: _asString(json['email']),
      name: _asString(json['name']),
      role: _asString(json['role']),
      department: _asNullableString(json['department']),
      isActive: json['is_active'] != false,
    );
  }
}

class IdentityProviderConfig {
  const IdentityProviderConfig({
    required this.id,
    required this.name,
    required this.issuerUrl,
    required this.clientId,
    required this.scopes,
    required this.defaultRole,
    required this.autoProvisionUsers,
  });

  final int id;
  final String name;
  final String issuerUrl;
  final String clientId;
  final String scopes;
  final String defaultRole;
  final bool autoProvisionUsers;

  factory IdentityProviderConfig.fromJson(Map<String, dynamic> json) {
    return IdentityProviderConfig(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      issuerUrl: _asString(json['issuer_url']),
      clientId: _asString(json['client_id']),
      scopes: _asString(json['scopes']),
      defaultRole: _asString(json['default_role']),
      autoProvisionUsers: json['auto_provision_users'] == true,
    );
  }
}

class SignatureProviderConfig {
  const SignatureProviderConfig({
    required this.id,
    required this.provider,
    required this.name,
    required this.apiBaseUrl,
    required this.accountId,
    required this.isActive,
    required this.accessTokenConfigured,
  });

  final int id;
  final String provider;
  final String name;
  final String apiBaseUrl;
  final String accountId;
  final bool isActive;
  final bool accessTokenConfigured;

  factory SignatureProviderConfig.fromJson(Map<String, dynamic> json) {
    return SignatureProviderConfig(
      id: _asInt(json['id']),
      provider: _asString(json['provider']),
      name: _asString(json['name']),
      apiBaseUrl: _asString(json['api_base_url']),
      accountId: _asString(json['account_id']),
      isActive: json['is_active'] == true,
      accessTokenConfigured: json['access_token_configured'] == true,
    );
  }
}

class ScimTokenSummary {
  const ScimTokenSummary({
    required this.id,
    required this.name,
    required this.tokenPrefix,
    required this.isActive,
    required this.lastUsedAt,
    required this.createdAt,
  });

  final int id;
  final String name;
  final String tokenPrefix;
  final bool isActive;
  final DateTime? lastUsedAt;
  final DateTime? createdAt;

  factory ScimTokenSummary.fromJson(Map<String, dynamic> json) {
    return ScimTokenSummary(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      tokenPrefix: _asString(json['token_prefix']),
      isActive: json['is_active'] == true,
      lastUsedAt: _asDate(json['last_used_at']),
      createdAt: _asDate(json['created_at']),
    );
  }
}

class EnterpriseWebhook {
  const EnterpriseWebhook({
    required this.id,
    required this.name,
    required this.url,
    required this.events,
    required this.isActive,
    required this.secretConfigured,
    required this.lastDeliveryAt,
  });

  final int id;
  final String name;
  final String url;
  final List<String> events;
  final bool isActive;
  final bool secretConfigured;
  final DateTime? lastDeliveryAt;

  factory EnterpriseWebhook.fromJson(Map<String, dynamic> json) {
    final rawEvents = json['events'];
    return EnterpriseWebhook(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      url: _asString(json['url']),
      events: rawEvents is List
          ? rawEvents.whereType<String>().toList(growable: false)
          : const <String>[],
      isActive: json['is_active'] == true,
      secretConfigured: json['secret_configured'] == true,
      lastDeliveryAt: _asDate(json['last_delivery_at']),
    );
  }
}

class WebhookDeliverySummary {
  const WebhookDeliverySummary({
    required this.id,
    required this.eventId,
    required this.eventType,
    required this.endpoint,
    required this.status,
    required this.attemptCount,
    required this.responseStatus,
    required this.errorMessage,
    required this.createdAt,
    required this.deliveredAt,
  });

  final int id;
  final String eventId;
  final String eventType;
  final String? endpoint;
  final String status;
  final int attemptCount;
  final int? responseStatus;
  final String errorMessage;
  final DateTime? createdAt;
  final DateTime? deliveredAt;

  factory WebhookDeliverySummary.fromJson(Map<String, dynamic> json) {
    return WebhookDeliverySummary(
      id: _asInt(json['id']),
      eventId: _asString(json['event_id']),
      eventType: _asString(json['event_type']),
      endpoint: _asNullableString(json['endpoint']),
      status: _asString(json['status']),
      attemptCount: _asInt(json['attempt_count']),
      responseStatus: _asNullableInt(json['response_status']),
      errorMessage: _asString(json['error_message']),
      createdAt: _asDate(json['created_at']),
      deliveredAt: _asDate(json['delivered_at']),
    );
  }
}

class RequestTemplateSummary {
  const RequestTemplateSummary({
    required this.id,
    required this.name,
    required this.title,
    required this.category,
    required this.priority,
    required this.description,
    required this.departmentId,
    required this.workflowId,
    required this.isActive,
  });

  final int id;
  final String name;
  final String title;
  final String category;
  final String priority;
  final String description;
  final int? departmentId;
  final int? workflowId;
  final bool isActive;

  factory RequestTemplateSummary.fromJson(Map<String, dynamic> json) {
    return RequestTemplateSummary(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      title: _asString(json['title']),
      category: _asString(json['category']),
      priority: _asString(json['priority']),
      description: _asString(json['description']),
      departmentId: _asNullableInt(json['department']),
      workflowId: _asNullableInt(json['workflow']),
      isActive: json['is_active'] != false,
    );
  }
}

class EnterpriseWorkspace {
  const EnterpriseWorkspace({
    required this.users,
    required this.providers,
    required this.signatureProviders,
    required this.scimTokens,
    required this.webhooks,
    required this.deliveries,
    required this.templates,
  });

  final List<EnterpriseUser> users;
  final List<IdentityProviderConfig> providers;
  final List<SignatureProviderConfig> signatureProviders;
  final List<ScimTokenSummary> scimTokens;
  final List<EnterpriseWebhook> webhooks;
  final List<WebhookDeliverySummary> deliveries;
  final List<RequestTemplateSummary> templates;
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

String _asString(Object? value) => value is String ? value : '';

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}

DateTime? _asDate(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
