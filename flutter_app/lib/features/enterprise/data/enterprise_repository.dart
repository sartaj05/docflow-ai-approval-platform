import '../../../core/network/api_client.dart';
import '../data/enterprise_models.dart';

class EnterpriseRepository {
  const EnterpriseRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<EnterpriseWorkspace> fetchWorkspace() async {
    final results = await Future.wait<Object?>([
      _safeUsers(),
      _safeProviders(),
      _safeSignatureProviders(),
      _safeScimTokens(),
      _safeWebhooks(),
      _safeWebhookDeliveries(),
      _safeTemplates(),
    ]);
    return EnterpriseWorkspace(
      users: (results[0] as List<Map<String, dynamic>>)
          .map(EnterpriseUser.fromJson)
          .toList(growable: false),
      providers: (results[1] as List<Map<String, dynamic>>)
          .map(IdentityProviderConfig.fromJson)
          .toList(growable: false),
      signatureProviders: (results[2] as List<Map<String, dynamic>>)
          .map(SignatureProviderConfig.fromJson)
          .toList(growable: false),
      scimTokens: (results[3] as List<Map<String, dynamic>>)
          .map(ScimTokenSummary.fromJson)
          .toList(growable: false),
      webhooks: (results[4] as List<Map<String, dynamic>>)
          .map(EnterpriseWebhook.fromJson)
          .toList(growable: false),
      deliveries: (results[5] as List<Map<String, dynamic>>)
          .map(WebhookDeliverySummary.fromJson)
          .toList(growable: false),
      templates: (results[6] as List<Map<String, dynamic>>)
          .map(RequestTemplateSummary.fromJson)
          .toList(growable: false),
    );
  }

  Future<List<Map<String, dynamic>>> _safeWebhookDeliveries() async {
    try {
      return await apiClient.fetchWebhookDeliveries(token);
    } on ApiException catch (error) {
      if (error.statusCode == 403) return const [];
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _safeUsers() async {
    try {
      return await apiClient.fetchAdminUsers(token);
    } on ApiException catch (error) {
      if (error.statusCode == 403) return const [];
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createUser({
    required String username,
    required String email,
    required String fullName,
    required String role,
    String? password,
  }) {
    return apiClient.createAdminUser(
      token: token,
      payload: {
        'username': username.trim(),
        'email': email.trim(),
        'full_name': fullName.trim(),
        'role': role.trim().toUpperCase(),
        if (password != null && password.trim().isNotEmpty)
          'password': password.trim(),
      },
    );
  }

  Future<Map<String, dynamic>> updateUserStatus({
    required int userId,
    required bool isActive,
  }) {
    return apiClient.updateAdminUser(
      token: token,
      userId: userId,
      payload: {'is_active': isActive},
    );
  }

  Future<Map<String, dynamic>> updateUserRole({
    required int userId,
    required String role,
  }) {
    return apiClient.updateAdminUser(
      token: token,
      userId: userId,
      payload: {'role': role.trim().toUpperCase()},
    );
  }

  Future<Map<String, dynamic>> createInvitation({
    required String email,
    required String role,
  }) {
    return apiClient.createOrganizationInvitation(
      token: token,
      email: email,
      role: role,
    );
  }

  Future<Map<String, dynamic>> resetUserPassword(int userId) {
    return apiClient.resetAdminUserPassword(token: token, userId: userId);
  }

  Future<List<Map<String, dynamic>>> _safeProviders() async {
    try {
      return await apiClient.fetchIdentityProviders(token);
    } on ApiException catch (error) {
      if (error.statusCode == 403) return const [];
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _safeScimTokens() async {
    try {
      return await apiClient.fetchScimTokens(token);
    } on ApiException catch (error) {
      if (error.statusCode == 403) return const [];
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _safeSignatureProviders() async {
    try {
      return await apiClient.fetchSignatureProviders(token);
    } on ApiException catch (error) {
      if (error.statusCode == 403) return const [];
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _safeWebhooks() async {
    try {
      return await apiClient.fetchWebhookEndpoints(token);
    } on ApiException catch (error) {
      if (error.statusCode == 403) return const [];
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _safeTemplates() async {
    try {
      return await apiClient.fetchRequestTemplates(token);
    } on ApiException catch (error) {
      if (error.statusCode == 403) return const [];
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createProvider({
    required String name,
    required String issuerUrl,
    required String clientId,
    required String clientSecret,
  }) {
    return apiClient.createIdentityProvider(
      token: token,
      payload: {
        'name': name.trim(),
        'issuer_url': issuerUrl.trim(),
        'client_id': clientId.trim(),
        'client_secret': clientSecret,
      },
    );
  }

  Future<Map<String, dynamic>> createSignatureProvider({
    required String provider,
    required String name,
    required String apiBaseUrl,
    required String accessToken,
    String? accountId,
  }) {
    return apiClient.createSignatureProvider(
      token: token,
      provider: provider,
      name: name.trim(),
      apiBaseUrl: apiBaseUrl.trim(),
      accessToken: accessToken,
      accountId: accountId?.trim(),
    );
  }

  Future<Map<String, dynamic>> issueScimToken(String name) {
    return apiClient.createScimToken(token: token, name: name.trim());
  }

  Future<void> revokeScimToken(int tokenId) {
    return apiClient.revokeScimToken(token: token, tokenId: tokenId);
  }

  Future<Map<String, dynamic>> createWebhook({
    required String name,
    required String url,
    required String secret,
    required List<String> events,
  }) {
    return apiClient.createWebhookEndpoint(
      token: token,
      payload: {
        'name': name.trim(),
        'url': url.trim(),
        'secret': secret,
        'events': events,
      },
    );
  }

  Future<Map<String, dynamic>> replayWebhookDelivery(int deliveryId) {
    return apiClient.replayWebhookDelivery(
      token: token,
      deliveryId: deliveryId,
    );
  }

  Future<Map<String, dynamic>> useTemplate(int templateId) {
    return apiClient.useRequestTemplate(token: token, templateId: templateId);
  }
}
