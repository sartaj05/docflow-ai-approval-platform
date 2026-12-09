class GlobalSearchResults {
  const GlobalSearchResults({
    required this.query,
    required this.searchType,
    required this.requests,
    required this.users,
    required this.departments,
    required this.documents,
    required this.auditLogs,
    required this.counts,
  });

  final String query;
  final String searchType;
  final List<Map<String, dynamic>> requests;
  final List<Map<String, dynamic>> users;
  final List<Map<String, dynamic>> departments;
  final List<Map<String, dynamic>> documents;
  final List<Map<String, dynamic>> auditLogs;
  final Map<String, dynamic> counts;

  factory GlobalSearchResults.fromJson(Map<String, dynamic> json) {
    return GlobalSearchResults(
      query: _asString(json['query']),
      searchType: _asString(json['search_type']),
      requests: _asList(json['requests']),
      users: _asList(json['users']),
      departments: _asList(json['departments']),
      documents: _asList(json['documents']),
      auditLogs: _asList(json['audit_logs']),
      counts: _asMap(json['counts']),
    );
  }

  int count(String key) => _asInt(counts[key]);
}

class SavedSearchFilter {
  const SavedSearchFilter({
    required this.id,
    required this.name,
    required this.filters,
    required this.isShared,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final Map<String, dynamic> filters;
  final bool isShared;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory SavedSearchFilter.fromJson(Map<String, dynamic> json) {
    return SavedSearchFilter(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      filters: _asMap(json['filters']),
      isShared: json['is_shared'] == true,
      createdAt: _asDate(json['created_at']),
      updatedAt: _asDate(json['updated_at']),
    );
  }
}

Map<String, dynamic> _asMap(Object? value) {
  return value is Map<String, dynamic> ? value : const <String, dynamic>{};
}

List<Map<String, dynamic>> _asList(Object? value) {
  return value is List
      ? value.whereType<Map<String, dynamic>>().toList(growable: false)
      : const <Map<String, dynamic>>[];
}

int _asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;

String _asString(Object? value) => value is String ? value : '';

DateTime? _asDate(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}
