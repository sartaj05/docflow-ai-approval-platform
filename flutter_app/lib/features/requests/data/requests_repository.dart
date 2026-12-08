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
}
