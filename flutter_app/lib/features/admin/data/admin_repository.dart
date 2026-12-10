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

  Future<List<ManagedWorkflow>> fetchManagedWorkflows() async {
    final response = await apiClient.fetchManagedWorkflows(token);
    return response.map(ManagedWorkflow.fromJson).toList(growable: false);
  }

  Future<List<WorkflowRevision>> fetchWorkflowRevisions(int workflowId) async {
    final response = await apiClient.fetchWorkflowRevisions(
      token: token,
      workflowId: workflowId,
    );
    return response.map(WorkflowRevision.fromJson).toList(growable: false);
  }

  Future<Map<String, dynamic>> publishWorkflow(int workflowId) {
    return apiClient.publishWorkflow(token: token, workflowId: workflowId);
  }

  Future<Map<String, dynamic>> rollbackWorkflow({
    required int workflowId,
    required int revisionId,
  }) {
    return apiClient.rollbackWorkflow(
      token: token,
      workflowId: workflowId,
      revisionId: revisionId,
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

  Future<List<ApprovalDelegation>> fetchDelegations() async {
    final response = await apiClient.fetchDelegations(token);
    return response.map(ApprovalDelegation.fromJson).toList(growable: false);
  }

  Future<List<DelegationCandidate>> fetchDelegationCandidates() async {
    final response = await apiClient.fetchDelegationCandidates(token);
    return response.map(DelegationCandidate.fromJson).toList(growable: false);
  }

  Future<ApprovalDelegation> createDelegation({
    required int delegatorId,
    required int delegateToId,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
  }) async {
    final response = await apiClient.createDelegation(
      token: token,
      payload: {
        'delegator_id': delegatorId,
        'delegate_to_id': delegateToId,
        'start_date': _apiDate(startDate),
        'end_date': _apiDate(endDate),
        'reason': reason.trim(),
      },
    );
    return ApprovalDelegation.fromJson(response);
  }

  Future<ApprovalDelegation> deactivateDelegation(int delegationId) async {
    final response = await apiClient.deactivateDelegation(
      token: token,
      delegationId: delegationId,
    );
    return ApprovalDelegation.fromJson(response);
  }
}

String _apiDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}
