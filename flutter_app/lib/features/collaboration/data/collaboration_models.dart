class TimelineItem {
  const TimelineItem({
    required this.timestamp,
    required this.activityType,
    required this.title,
    required this.description,
    required this.actor,
    required this.badge,
    required this.meta,
  });

  final DateTime? timestamp;
  final String activityType;
  final String title;
  final String description;
  final String? actor;
  final String badge;
  final Map<String, dynamic> meta;

  factory TimelineItem.fromJson(Map<String, dynamic> json) {
    return TimelineItem(
      timestamp: _asDateTime(json['timestamp']),
      activityType: _asString(json['activity_type']),
      title: _asString(json['title']),
      description: _asString(json['description']),
      actor: _asNullableString(json['actor']),
      badge: _asString(json['badge']),
      meta: json['meta'] is Map<String, dynamic>
          ? json['meta'] as Map<String, dynamic>
          : const <String, dynamic>{},
    );
  }
}

class DiscussionComment {
  const DiscussionComment({
    required this.id,
    required this.parentId,
    required this.message,
    required this.isDeleted,
    required this.author,
    required this.mentionedUsers,
    required this.createdAt,
  });

  final int id;
  final int? parentId;
  final String message;
  final bool isDeleted;
  final String? author;
  final List<String> mentionedUsers;
  final DateTime? createdAt;

  factory DiscussionComment.fromJson(Map<String, dynamic> json) {
    final rawMentions = json['mentioned_users'];
    return DiscussionComment(
      id: _asInt(json['id']),
      parentId: _asNullableInt(json['parent_id']),
      message: _asString(json['message']),
      isDeleted: json['is_deleted'] == true,
      author: _asNullableString(json['author']),
      mentionedUsers: rawMentions is List
          ? rawMentions.whereType<String>().toList(growable: false)
          : const <String>[],
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.message,
    required this.actor,
    required this.createdAt,
  });

  final int id;
  final String action;
  final String message;
  final String? actor;
  final DateTime? createdAt;

  factory AuditEntry.fromJson(Map<String, dynamic> json) {
    return AuditEntry(
      id: _asInt(json['id']),
      action: _asString(json['action']),
      message: _asString(json['message']),
      actor: _asNullableString(json['actor']),
      createdAt: _asDateTime(json['created_at']),
    );
  }
}

String _asString(Object? value) => value is String ? value : '';

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
