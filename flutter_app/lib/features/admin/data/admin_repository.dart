import '../../../core/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../../requests/data/request_models.dart';
import 'admin_models.dart';

class AdminRepository {
  const AdminRepository({
    required this.apiClient,
    required this.token,
    required this.profile,
  });

  final ApiClient apiClient;
  final String token;
  final UserProfile profile;

  Future<AdminWorkspace> fetchWorkspace() async {
    final optionResults = await Future.wait([
      apiClient.fetchWorkflows(token),
      apiClient.fetchDepartments(token),
    ]);
    List<Map<String, dynamic>> policyRows;
    try {
      policyRows = await apiClient.fetchPolicies(token);
    } on ApiException catch (error) {
      if (error.statusCode != 403) rethrow;
      policyRows = const <Map<String, dynamic>>[];
    }
    return AdminWorkspace(
      workflows: optionResults[0]
          .map(WorkflowOption.fromJson)
          .toList(growable: false),
      departments: optionResults[1]
          .map(DepartmentOption.fromJson)
          .toList(growable: false),
      policies: policyRows.map(PolicySummary.fromJson).toList(growable: false),
    );
  }

  Future<PolicySimulationResult> simulatePolicy({
    int? policyId,
    required String amount,
    required String category,
    required String priority,
    required String riskLevel,
  }) async {
    final payload = <String, dynamic>{
      'amount': amount.trim(),
      'category': category,
      'priority': priority,
      'risk_level': riskLevel,
    };
    if (policyId != null) payload['policy_id'] = policyId;
    final response = await apiClient.simulatePolicy(
      token: token,
      payload: payload,
    );
    return PolicySimulationResult.fromJson(response);
  }

  Future<Map<String, dynamic>> updateProfile({
    required String fullName,
    required String phone,
    required String designation,
  }) {
    return apiClient.updateProfile(
      token: token,
      payload: {
        'full_name': fullName.trim(),
        'phone': phone.trim(),
        'designation': designation.trim(),
      },
    );
  }
}
