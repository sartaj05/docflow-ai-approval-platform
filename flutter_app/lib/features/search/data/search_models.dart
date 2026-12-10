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

class SemanticSearchResults {
  const SemanticSearchResults({required this.query, required this.results});

  final String query;
  final List<SemanticSearchResult> results;

  factory SemanticSearchResults.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];
    return SemanticSearchResults(
      query: _asString(json['query']),
      results: rawResults is List
          ? rawResults
                .whereType<Map<String, dynamic>>()
                .map(SemanticSearchResult.fromJson)
                .toList(growable: false)
          : const <SemanticSearchResult>[],
    );
  }
}

class SemanticSearchResult {
  const SemanticSearchResult({
    required this.id,
    required this.filename,
    required this.requestId,
    required this.requestNumber,
    required this.score,
    required this.matchedTerms,
    required this.createdAt,
  });

  final int id;
  final String filename;
  final int requestId;
  final String requestNumber;
  final double score;
  final List<String> matchedTerms;
  final DateTime? createdAt;

  factory SemanticSearchResult.fromJson(Map<String, dynamic> json) {
    final rawTerms = json['matched_terms'];
    return SemanticSearchResult(
      id: _asInt(json['id']),
      filename: _asString(json['filename']),
      requestId: _asInt(json['request_id']),
      requestNumber: _asString(json['request_number']),
      score: json['score'] is num
          ? (json['score'] as num).toDouble()
          : double.tryParse('${json['score']}') ?? 0,
      matchedTerms: rawTerms is List
          ? rawTerms.whereType<String>().toList(growable: false)
          : const <String>[],
      createdAt: _asDate(json['created_at']),
    );
  }
}

class SearchAlert {
  const SearchAlert({
    required this.id,
    required this.name,
    required this.query,
    required this.filters,
    required this.frequency,
    required this.isActive,
    required this.lastRunAt,
    required this.lastNotifiedAt,
    required this.createdAt,
  });

  final int id;
  final String name;
  final String query;
  final Map<String, dynamic> filters;
  final String frequency;
  final bool isActive;
  final DateTime? lastRunAt;
  final DateTime? lastNotifiedAt;
  final DateTime? createdAt;

  factory SearchAlert.fromJson(Map<String, dynamic> json) {
    return SearchAlert(
      id: _asInt(json['id']),
      name: _asString(json['name']),
      query: _asString(json['query']),
      filters: _asMap(json['filters']),
      frequency: _asString(json['frequency']),
      isActive: json['is_active'] == true,
      lastRunAt: _asDate(json['last_run_at']),
      lastNotifiedAt: _asDate(json['last_notified_at']),
      createdAt: _asDate(json['created_at']),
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
