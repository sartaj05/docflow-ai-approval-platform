import '../../../core/network/api_client.dart';
import 'operations_models.dart';

class OperationsRepository {
  const OperationsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<OperationsWorkspace> fetchWorkspace() async {
    final responses = await Future.wait([
      apiClient.fetchServiceAccounts(token),
      apiClient.fetchAutomationRules(token),
      apiClient.fetchAutomationExecutions(token),
    ]);
    return OperationsWorkspace(
      serviceAccounts: (responses[0] as List)
          .whereType<Map<String, dynamic>>()
          .map(ServiceAccountSummary.fromJson)
          .toList(growable: false),
      automationRules: (responses[1] as List)
          .whereType<Map<String, dynamic>>()
          .map(AutomationRuleSummary.fromJson)
          .toList(growable: false),
      executions: (responses[2] as List)
          .whereType<Map<String, dynamic>>()
          .map(AutomationExecutionSummary.fromJson)
          .toList(growable: false),
    );
  }

  Future<ServiceAccountSecret> createServiceAccount({
    required String name,
    required String description,
    required List<String> scopes,
  }) async {
    final response = await apiClient.createServiceAccount(
      token: token,
      name: name,
      description: description,
      scopes: scopes,
    );
    return ServiceAccountSecret.fromJson(response);
  }

  Future<ServiceAccountSecret> issueKey({
    required int accountId,
    required List<String> scopes,
  }) async {
    final response = await apiClient.issueServiceAccountKey(
      token: token,
      accountId: accountId,
      scopes: scopes,
    );
    return ServiceAccountSecret.fromJson({
      'id': accountId,
      'name': '',
      ...response,
    });
  }

  Future<void> revokeKey({required int accountId, required int keyId}) {
    return apiClient.revokeServiceAccountKey(
      token: token,
      accountId: accountId,
      keyId: keyId,
    );
  }

  Future<AutomationRuleSummary> createRule({
    required String name,
    required String eventType,
    required Map<String, dynamic> conditions,
    required List<dynamic> actions,
    required bool isActive,
  }) async {
    final response = await apiClient.createAutomationRule(
      token: token,
      name: name,
      eventType: eventType,
      conditions: conditions,
      actions: actions,
      isActive: isActive,
    );
    return AutomationRuleSummary.fromJson(response);
  }
}
