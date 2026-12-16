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
    required this.reminderSentAt,
    required this.escalatedAt,
    required this.escalationCount,
    required this.reminderBeforeHours,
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
  final DateTime? reminderSentAt;
  final DateTime? escalatedAt;
  final int escalationCount;
  final int? reminderBeforeHours;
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
      reminderSentAt: _asDateTime(json['reminder_sent_at']),
      escalatedAt: _asDateTime(json['escalated_at']),
      escalationCount: _asInt(json['escalation_count']),
      reminderBeforeHours: _asNullableInt(json['reminder_before_hours']),
      isOverdue: json['is_overdue'] == true,
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class ApprovalReminder {
  const ApprovalReminder({
    required this.id,
    required this.requestId,
    required this.requestNumber,
    required this.stepId,
    required this.stepOrder,
    required this.sentTo,
    required this.sentBy,
    required this.message,
    required this.createdAt,
  });

  final int id;
  final int requestId;
  final String requestNumber;
  final int stepId;
  final int stepOrder;
  final String? sentTo;
  final String? sentBy;
  final String message;
  final DateTime? createdAt;

  factory ApprovalReminder.fromJson(Map<String, dynamic> json) {
    return ApprovalReminder(
      id: _asInt(json['id']),
      requestId: _asInt(json['request_id']),
      requestNumber: _asString(json['request_number']),
      stepId: _asInt(json['step_id']),
      stepOrder: _asInt(json['step_order']),
      sentTo: _asNullableString(json['sent_to']),
      sentBy: _asNullableString(json['sent_by']),
      message: _asString(json['message']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class ApprovalReminderPage {
  const ApprovalReminderPage({required this.count, required this.results});

  final int count;
  final List<ApprovalReminder> results;

  factory ApprovalReminderPage.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return ApprovalReminderPage(
      count: _asInt(json['count']),
      results: rawResults is List
          ? rawResults
                .whereType<Map<String, dynamic>>()
                .map(ApprovalReminder.fromJson)
                .toList(growable: false)
          : const <ApprovalReminder>[],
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

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
