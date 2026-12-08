class ApprovalInboxItem {
  const ApprovalInboxItem({
    required this.id,
    required this.requestId,
    required this.requestNumber,
    required this.requestTitle,
    required this.requestStatus,
    required this.stepOrder,
    required this.roleRequired,
    required this.status,
    required this.dueAt,
    required this.isOverdue,
    required this.createdAt,
  });

  final int id;
  final int requestId;
  final String requestNumber;
  final String requestTitle;
  final String requestStatus;
  final int stepOrder;
  final String roleRequired;
  final String status;
  final DateTime? dueAt;
  final bool isOverdue;
  final DateTime? createdAt;

  factory ApprovalInboxItem.fromJson(Map<String, dynamic> json) {
    return ApprovalInboxItem(
      id: _asInt(json['id']),
      requestId: _asInt(json['request_id']),
      requestNumber: _asString(json['request_number']),
      requestTitle: _asString(json['request_title']),
      requestStatus: _asString(json['request_status']),
      stepOrder: _asInt(json['step_order']),
      roleRequired: _asString(json['role_required']),
      status: _asString(json['status']),
      dueAt: _asDateTime(json['due_at']),
      isOverdue: json['is_overdue'] == true,
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class ApprovalActionResult {
  const ApprovalActionResult({
    required this.stepId,
    required this.requestId,
    required this.stepStatus,
    required this.requestStatus,
    required this.comment,
    required this.isFinal,
  });

  final int stepId;
  final int requestId;
  final String stepStatus;
  final String requestStatus;
  final String comment;
  final bool? isFinal;

  factory ApprovalActionResult.fromJson(Map<String, dynamic> json) {
    return ApprovalActionResult(
      stepId: _asInt(json['step_id']),
      requestId: _asInt(json['request_id']),
      stepStatus: _asString(json['step_status']),
      requestStatus: _asString(json['request_status']),
      comment: _asString(json['comment']),
      isFinal: json['is_final'] is bool ? json['is_final'] as bool : null,
    );
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
