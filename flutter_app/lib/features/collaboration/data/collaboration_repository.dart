import '../../../core/network/api_client.dart';
import 'collaboration_models.dart';

class CollaborationRepository {
  const CollaborationRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<List<TimelineItem>> fetchTimeline(int requestId) async {
    final response = await apiClient.fetchRequestTimeline(
      token: token,
      requestId: requestId,
    );
    return response.map(TimelineItem.fromJson).toList(growable: false);
  }

  Future<List<DiscussionComment>> fetchDiscussion(int requestId) async {
    final response = await apiClient.fetchRequestDiscussion(
      token: token,
      requestId: requestId,
    );
    return response.map(DiscussionComment.fromJson).toList(growable: false);
  }

  Future<DiscussionComment> addComment({
    required int requestId,
    required String message,
  }) async {
    final response = await apiClient.createRequestDiscussionComment(
      token: token,
      requestId: requestId,
      message: message,
    );
    return DiscussionComment.fromJson(response);
  }

  Future<List<AuditEntry>> fetchAudit(int requestId) async {
    final response = await apiClient.fetchRequestAudit(
      token: token,
      requestId: requestId,
    );
    return response.map(AuditEntry.fromJson).toList(growable: false);
  }
}
