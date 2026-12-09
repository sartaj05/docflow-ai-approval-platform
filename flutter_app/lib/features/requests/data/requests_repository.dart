import '../../../core/network/api_client.dart';
import '../../../core/storage/offline_json_cache.dart';
import 'request_models.dart';
import 'watch_models.dart';

class RequestsRepository {
  const RequestsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;
  static final OfflineJsonCache _cache = OfflineJsonCache();

  Future<RequestPage> fetchRequests({
    int page = 1,
    String? status,
    String? category,
    String? priority,
    String? query,
  }) async {
    final cacheKey = _cacheKey(
      page: page,
      status: status,
      category: category,
      priority: priority,
      query: query,
    );
    try {
      final response = await apiClient.fetchRequests(
        token: token,
        page: page,
        status: status,
        category: category,
        priority: priority,
        query: query,
      );
      await _cache.write(cacheKey, response);
      return RequestPage.fromJson(response);
    } catch (_) {
      final cached = await _cache.read(cacheKey);
      if (cached != null) return RequestPage.fromJson(cached);
      rethrow;
    }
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

  Future<WatchState> setWatching({
    required int requestId,
    required bool watching,
  }) async {
    final response = await apiClient.setRequestWatching(
      token: token,
      requestId: requestId,
      watching: watching,
    );
    return WatchState.fromJson(response);
  }

  Future<List<RequestWatcher>> fetchWatchers(int requestId) async {
    final response = await apiClient.fetchRequestWatchers(
      token: token,
      requestId: requestId,
    );
    return response.map(RequestWatcher.fromJson).toList(growable: false);
  }

  Future<WatchPreferences> fetchWatchPreferences(int requestId) async {
    final response = await apiClient.fetchWatchPreferences(
      token: token,
      requestId: requestId,
    );
    return WatchPreferences.fromJson(response);
  }

  Future<WatchPreferences> updateWatchPreferences({
    required int requestId,
    required Map<String, dynamic> payload,
  }) async {
    final response = await apiClient.updateWatchPreferences(
      token: token,
      requestId: requestId,
      payload: payload,
    );
    return WatchPreferences.fromJson(response);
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

  String _cacheKey({
    required int page,
    required String? status,
    required String? category,
    required String? priority,
    required String? query,
  }) {
    return [
      'docflow.requests',
      token,
      page,
      status ?? '',
      category ?? '',
      priority ?? '',
      query ?? '',
    ].join(':');
  }
}
