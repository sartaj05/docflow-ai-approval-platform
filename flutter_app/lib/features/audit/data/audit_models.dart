class AuditLogPage {
  const AuditLogPage({
    required this.count,
    required this.next,
    required this.previous,
    required this.results,
  });

  final int count;
  final String? next;
  final String? previous;
  final List<AuditLogEntry> results;

  bool get hasNext => next != null;

  int get nextPage => _pageFromUrl(next) ?? 2;

  AuditLogPage append(AuditLogPage page) {
    return AuditLogPage(
      count: page.count,
      next: page.next,
      previous: previous,
      results: [...results, ...page.results],
    );
  }

  factory AuditLogPage.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return AuditLogPage(
      count: _asInt(json['count']),
      next: _asNullableString(json['next']),
      previous: _asNullableString(json['previous']),
      results: rawResults is List
          ? rawResults
                .whereType<Map<String, dynamic>>()
                .map(AuditLogEntry.fromJson)
                .toList(growable: false)
          : const <AuditLogEntry>[],
    );
  }
}

class AuditLogEntry {
  const AuditLogEntry({
    required this.id,
    required this.action,
    required this.modelName,
    required this.objectId,
    required this.message,
    required this.actor,
    required this.createdAt,
    required this.previousHash,
    required this.eventHash,
  });

  final int id;
  final String action;
  final String modelName;
  final String objectId;
  final String message;
  final String? actor;
  final DateTime? createdAt;
  final String previousHash;
  final String eventHash;

  factory AuditLogEntry.fromJson(Map<String, dynamic> json) {
    return AuditLogEntry(
      id: _asInt(json['id']),
      action: _asString(json['action']),
      modelName: _asString(json['model_name']),
      objectId: _asString(json['object_id']),
      message: _asString(json['message']),
      actor: _asNullableString(json['actor']),
      createdAt: _asDateTime(json['created_at']),
      previousHash: _asString(json['previous_hash']),
      eventHash: _asString(json['event_hash']),
    );
  }
}

class AuditChainStatus {
  const AuditChainStatus({
    required this.valid,
    required this.algorithm,
    required this.checked,
    required this.brokenAuditLogId,
  });

  final bool valid;
  final String algorithm;
  final int checked;
  final int? brokenAuditLogId;

  factory AuditChainStatus.fromJson(Map<String, dynamic> json) {
    return AuditChainStatus(
      valid: json['valid'] == true,
      algorithm: _asString(json['algorithm']),
      checked: _asInt(json['checked']),
      brokenAuditLogId: _asNullableInt(json['broken_audit_log_id']),
    );
  }
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

int? _asNullableInt(Object? value) {
  if (value == null) return null;
  return int.tryParse('$value');
}

int? _pageFromUrl(String? value) {
  if (value == null) return null;
  return int.tryParse(Uri.parse(value).queryParameters['page'] ?? '');
}

String _asString(Object? value) => value is String ? value : '';

String? _asNullableString(Object? value) {
  return value is String && value.trim().isNotEmpty ? value : null;
}

DateTime? _asDateTime(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
