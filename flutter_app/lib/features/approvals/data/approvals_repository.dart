import '../../../core/network/api_client.dart';
import 'approval_models.dart';

class ApprovalsRepository {
  const ApprovalsRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<List<ApprovalInboxItem>> fetchInbox() async {
    final response = await apiClient.fetchApprovalInbox(token);
    return response.map(ApprovalInboxItem.fromJson).toList(growable: false);
  }

  Future<ApprovalActionResult> approveStep({
    required int stepId,
    required String comment,
  }) {
    return _performAction(stepId: stepId, action: 'approve', comment: comment);
  }

  Future<ApprovalActionResult> rejectStep({
    required int stepId,
    required String comment,
  }) {
    return _performAction(stepId: stepId, action: 'reject', comment: comment);
  }

  Future<ApprovalActionResult> commentOnStep({
    required int stepId,
    required String comment,
  }) {
    return _performAction(stepId: stepId, action: 'comment', comment: comment);
  }

  Future<ApprovalActionResult> _performAction({
    required int stepId,
    required String action,
    required String comment,
  }) async {
    final response = await apiClient.performApprovalAction(
      token: token,
      stepId: stepId,
      action: action,
      comment: comment.trim(),
    );
    return ApprovalActionResult.fromJson(response);
  }
}
