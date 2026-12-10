import '../../../core/network/api_client.dart';
import 'search_models.dart';

class SearchRepository {
  const SearchRepository({required this.apiClient, required this.token});

  final ApiClient apiClient;
  final String token;

  Future<GlobalSearchResults> search({
    String query = '',
    String searchType = 'all',
    String? status,
    String? riskLevel,
    String? category,
    String? priority,
    String? dateFrom,
    String? dateTo,
    int? savedFilterId,
  }) async {
    final filters = <String, String>{
      'q': query.trim(),
      'search_type': searchType,
    };
    _add(filters, 'status', status);
    _add(filters, 'risk_level', riskLevel);
    _add(filters, 'category', category);
    _add(filters, 'priority', priority);
    _add(filters, 'date_from', dateFrom);
    _add(filters, 'date_to', dateTo);
    if (savedFilterId != null) filters['saved_filter'] = '$savedFilterId';
    filters.removeWhere((key, value) => value.isEmpty && key == 'q');
    final response = await apiClient.search(token: token, filters: filters);
    return GlobalSearchResults.fromJson(response);
  }

  Future<List<Map<String, dynamic>>> suggestions(String query) {
    return apiClient.fetchSearchSuggestions(token: token, query: query.trim());
  }

  Future<SemanticSearchResults> semanticSearch({
    required String query,
    Map<String, String> filters = const {},
  }) async {
    final response = await apiClient.semanticSearch(
      token: token,
      query: query,
      filters: filters,
    );
    return SemanticSearchResults.fromJson(response);
  }

  Future<List<SearchAlert>> fetchAlerts() async {
    final response = await apiClient.fetchSearchAlerts(token);
    return response.map(SearchAlert.fromJson).toList(growable: false);
  }

  Future<SearchAlert> createAlert({
    required String name,
    required String query,
    Map<String, dynamic> filters = const {},
    String frequency = 'DAILY',
  }) async {
    final response = await apiClient.createSearchAlert(
      token: token,
      name: name,
      query: query,
      filters: filters,
      frequency: frequency,
    );
    return SearchAlert.fromJson(response);
  }

  Future<SearchAlert> updateAlert({
    required int alertId,
    String? name,
    String? query,
    Map<String, dynamic>? filters,
    String? frequency,
    bool? isActive,
  }) async {
    final response = await apiClient.updateSearchAlert(
      token: token,
      alertId: alertId,
      name: name,
      query: query,
      filters: filters,
      frequency: frequency,
      isActive: isActive,
    );
    return SearchAlert.fromJson(response);
  }

  Future<void> deleteAlert(int alertId) {
    return apiClient.deleteSearchAlert(token: token, alertId: alertId);
  }

  Future<List<SavedSearchFilter>> fetchSavedFilters() async {
    final response = await apiClient.fetchSavedSearchFilters(token);
    return response.map(SavedSearchFilter.fromJson).toList(growable: false);
  }

  Future<SavedSearchFilter> createSavedFilter({
    required String name,
    required Map<String, dynamic> filters,
    bool isShared = false,
  }) async {
    final response = await apiClient.createSavedSearchFilter(
      token: token,
      payload: {'name': name.trim(), 'filters': filters, 'is_shared': isShared},
    );
    return SavedSearchFilter.fromJson(response);
  }

  Future<void> deleteSavedFilter(int id) {
    return apiClient.deleteSavedSearchFilter(token: token, filterId: id);
  }
}

void _add(Map<String, String> filters, String key, String? value) {
  final normalized = value?.trim();
  if (normalized != null && normalized.isNotEmpty) filters[key] = normalized;
}
