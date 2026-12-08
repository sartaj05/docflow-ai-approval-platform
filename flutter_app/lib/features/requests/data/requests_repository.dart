import '../../../core/network/api_client.dart';
import 'request_models.dart';

class RequestsRepository {
  const RequestsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<RequestPage> fetchRequests({
    int page = 1,
    String? status,
    String? category,
    String? priority,
    String? query,
  }) async {
    final response = await apiClient.fetchRequests(
      token: token,
      page: page,
      status: status,
      category: category,
      priority: priority,
      query: query,
    );
    return RequestPage.fromJson(response);
  }

  Future<ApprovalRequestDetail> fetchRequest(int id) async {
    final response = await apiClient.fetchRequest(token: token, id: id);
    return ApprovalRequestDetail.fromJson(response);
  }

  Future<RequestFormOptions> fetchFormOptions() async {
    final results = await Future.wait([
      apiClient.fetchWorkflows(token),
      apiClient.fetchDepartments(token),
    ]);
    return RequestFormOptions(
      workflows: results[0]
          .map(WorkflowOption.fromJson)
          .toList(growable: false),
      departments: results[1]
          .map(DepartmentOption.fromJson)
          .toList(growable: false),
    );
  }

  Future<ApprovalRequestDetail> createRequest({
    required String title,
    required String category,
    required String priority,
    required String description,
    int? departmentId,
    int? workflowId,
  }) async {
    final response = await apiClient.createRequest(
      token: token,
      payload: _writePayload(
        title: title,
        category: category,
        priority: priority,
        description: description,
        departmentId: departmentId,
        workflowId: workflowId,
      ),
    );
    return ApprovalRequestDetail.fromJson(response);
  }

  Future<ApprovalRequestDetail> updateRequest({
    required int id,
    required String title,
    required String category,
    required String priority,
    required String description,
    int? departmentId,
    int? workflowId,
  }) async {
    final response = await apiClient.updateRequest(
      token: token,
      id: id,
      payload: _writePayload(
        title: title,
        category: category,
        priority: priority,
        description: description,
        departmentId: departmentId,
        workflowId: workflowId,
      ),
    );
    return ApprovalRequestDetail.fromJson(response);
  }

  Future<ApprovalRequestDetail> submitRequest(int id) async {
    final response = await apiClient.submitRequest(token: token, id: id);
    return ApprovalRequestDetail.fromJson(response);
  }

  Future<ApprovalRequestDetail> cancelRequest(int id) async {
    final response = await apiClient.cancelRequest(token: token, id: id);
    return ApprovalRequestDetail.fromJson(response);
  }

  Map<String, dynamic> _writePayload({
    required String title,
    required String category,
    required String priority,
    required String description,
    required int? departmentId,
    required int? workflowId,
  }) {
    return {
      'title': title.trim(),
      'category': category,
      'priority': priority,
      'description': description.trim(),
      'department': departmentId,
      'workflow': workflowId,
    };
  }
}
