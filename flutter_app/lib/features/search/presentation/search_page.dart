import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/search_models.dart';
import '../data/search_repository.dart';
import 'search_enhancements_page.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.repository});

  final SearchRepository repository;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  static const _searchTypes = [
    'all',
    'requests',
    'users',
    'departments',
    'documents',
    'audit',
  ];
  static const _statuses = [
    'DRAFT',
    'SUBMITTED',
    'IN_REVIEW',
    'APPROVED',
    'REJECTED',
    'CANCELLED',
  ];
  static const _riskLevels = ['LOW', 'MEDIUM', 'HIGH'];
  static const _categories = [
    'PURCHASE',
    'LEAVE',
    'VENDOR_PAYMENT',
    'CONTRACT',
    'HR_DOCUMENT',
    'STUDENT_INSTITUTE_REQUEST',
    'MEDICAL',
    'TENDER',
    'GENERAL',
  ];
  static const _priorities = ['LOW', 'MEDIUM', 'HIGH', 'URGENT'];

  late final TextEditingController _queryController;
  late Future<List<SavedSearchFilter>> _savedFiltersFuture;
  Future<GlobalSearchResults>? _resultsFuture;
  String _searchType = 'all';
  String? _status;
  String? _riskLevel;
  String? _category;
  String? _priority;
  DateTime? _dateFrom;
  DateTime? _dateTo;
  List<Map<String, dynamic>> _suggestions = const [];
  int _suggestionSequence = 0;

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController();
    _savedFiltersFuture = widget.repository.fetchSavedFilters();
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Search',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Search authorized requests, users, departments, documents, and audit events.',
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _openSearchEnhancements,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Semantic search & alerts'),
                ),
                const SizedBox(height: 18),
                _SearchControls(
                  queryController: _queryController,
                  searchType: _searchType,
                  status: _status,
                  riskLevel: _riskLevel,
                  category: _category,
                  priority: _priority,
                  dateFrom: _dateFrom,
                  dateTo: _dateTo,
                  searchTypes: _searchTypes,
                  statuses: _statuses,
                  riskLevels: _riskLevels,
                  categories: _categories,
                  priorities: _priorities,
                  suggestions: _suggestions,
                  onQueryChanged: _onQueryChanged,
                  onSuggestionSelected: _selectSuggestion,
                  onSearchTypeChanged: (value) =>
                      setState(() => _searchType = value ?? 'all'),
                  onStatusChanged: (value) => setState(() => _status = value),
                  onRiskChanged: (value) => setState(() => _riskLevel = value),
                  onCategoryChanged: (value) =>
                      setState(() => _category = value),
                  onPriorityChanged: (value) =>
                      setState(() => _priority = value),
                  onDateFromChanged: (value) =>
                      setState(() => _dateFrom = value),
                  onDateToChanged: (value) => setState(() => _dateTo = value),
                  onSearch: _runSearch,
                  onSave: _saveCurrentFilter,
                ),
                const SizedBox(height: 16),
                _SavedFiltersCard(
                  future: _savedFiltersFuture,
                  onApply: _applySavedFilter,
                  onDelete: _deleteSavedFilter,
                ),
                const SizedBox(height: 16),
                if (_resultsFuture == null)
                  const _SearchEmpty(message: 'Run a search to see results.')
                else
                  FutureBuilder<GlobalSearchResults>(
                    future: _resultsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const SizedBox(
                          height: 240,
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (snapshot.hasError && !snapshot.hasData) {
                        return _SearchError(
                          message: _errorMessage(snapshot.error),
                          onRetry: _runSearch,
                        );
                      }
                      final results = snapshot.data;
                      if (results == null || results.count('total') == 0) {
                        return const _SearchEmpty(
                          message: 'No matching records were found.',
                        );
                      }
                      return _ResultsView(results: results);
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _onQueryChanged(String value) {
    final sequence = ++_suggestionSequence;
    if (value.trim().length < 2) {
      setState(() => _suggestions = const []);
      return;
    }
    unawaited(_loadSuggestions(value, sequence));
  }

  Future<void> _loadSuggestions(String value, int sequence) async {
    try {
      final suggestions = await widget.repository.suggestions(value);
      if (!mounted || sequence != _suggestionSequence) return;
      setState(() => _suggestions = suggestions);
    } catch (_) {
      if (mounted && sequence == _suggestionSequence) {
        setState(() => _suggestions = const []);
      }
    }
  }

  void _selectSuggestion(Map<String, dynamic> suggestion) {
    final number = suggestion['request_number'];
    _queryController.text = number is String ? number : '';
    setState(() => _suggestions = const []);
    _runSearch();
  }

  void _runSearch() {
    setState(() {
      _suggestions = const [];
      _resultsFuture = widget.repository.search(
        query: _queryController.text,
        searchType: _searchType,
        status: _status,
        riskLevel: _riskLevel,
        category: _category,
        priority: _priority,
        dateFrom: _dateFrom == null ? null : _apiDate(_dateFrom!),
        dateTo: _dateTo == null ? null : _apiDate(_dateTo!),
      );
    });
  }

  Map<String, dynamic> get _currentFilterPayload {
    final payload = <String, dynamic>{'search_type': _searchType};
    final query = _queryController.text.trim();
    if (query.isNotEmpty) payload['q'] = query;
    if (_status != null) payload['status'] = _status;
    if (_riskLevel != null) payload['risk_level'] = _riskLevel;
    if (_category != null) payload['category'] = _category;
    if (_priority != null) payload['priority'] = _priority;
    if (_dateFrom != null) payload['date_from'] = _apiDate(_dateFrom!);
    if (_dateTo != null) payload['date_to'] = _apiDate(_dateTo!);
    return payload;
  }

  Future<void> _saveCurrentFilter() async {
    final nameController = TextEditingController();
    var isShared = false;
    final shouldSave = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Save search filter'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Filter name'),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Share with organization'),
                value: isShared,
                onChanged: (value) => setDialogState(() => isShared = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final name = nameController.text.trim();
    nameController.dispose();
    if (shouldSave != true || name.isEmpty || !mounted) return;
    try {
      await widget.repository.createSavedFilter(
        name: name,
        filters: _currentFilterPayload,
        isShared: isShared,
      );
      if (!mounted) return;
      setState(() {
        _savedFiltersFuture = widget.repository.fetchSavedFilters();
      });
    } catch (error) {
      if (!mounted) return;
      _showError(error);
    }
  }

  void _applySavedFilter(SavedSearchFilter filter) {
    final filters = filter.filters;
    _queryController.text = filters['q'] is String
        ? filters['q'] as String
        : '';
    _searchType = filters['search_type'] is String
        ? filters['search_type'] as String
        : 'all';
    _status = filters['status'] is String ? filters['status'] as String : null;
    _riskLevel = filters['risk_level'] is String
        ? filters['risk_level'] as String
        : null;
    _category = filters['category'] is String
        ? filters['category'] as String
        : null;
    _priority = filters['priority'] is String
        ? filters['priority'] as String
        : null;
    _dateFrom = _parseDate(filters['date_from']);
    _dateTo = _parseDate(filters['date_to']);
    setState(() {
      _resultsFuture = widget.repository.search(savedFilterId: filter.id);
    });
  }

  Future<void> _deleteSavedFilter(SavedSearchFilter filter) async {
    try {
      await widget.repository.deleteSavedFilter(filter.id);
      if (!mounted) return;
      setState(
        () => _savedFiltersFuture = widget.repository.fetchSavedFilters(),
      );
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_errorMessage(error)),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }

  Future<void> _openSearchEnhancements() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SearchEnhancementsPage(repository: widget.repository),
      ),
    );
  }
}

class _SearchControls extends StatelessWidget {
  const _SearchControls({
    required this.queryController,
    required this.searchType,
    required this.status,
    required this.riskLevel,
    required this.category,
    required this.priority,
    required this.dateFrom,
    required this.dateTo,
    required this.searchTypes,
    required this.statuses,
    required this.riskLevels,
    required this.categories,
    required this.priorities,
    required this.suggestions,
    required this.onQueryChanged,
    required this.onSuggestionSelected,
    required this.onSearchTypeChanged,
    required this.onStatusChanged,
    required this.onRiskChanged,
    required this.onCategoryChanged,
    required this.onPriorityChanged,
    required this.onDateFromChanged,
    required this.onDateToChanged,
    required this.onSearch,
    required this.onSave,
  });

  final TextEditingController queryController;
  final String searchType;
  final String? status;
  final String? riskLevel;
  final String? category;
  final String? priority;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final List<String> searchTypes;
  final List<String> statuses;
  final List<String> riskLevels;
  final List<String> categories;
  final List<String> priorities;
  final List<Map<String, dynamic>> suggestions;
  final ValueChanged<String> onQueryChanged;
  final ValueChanged<Map<String, dynamic>> onSuggestionSelected;
  final ValueChanged<String?> onSearchTypeChanged;
  final ValueChanged<String?> onStatusChanged;
  final ValueChanged<String?> onRiskChanged;
  final ValueChanged<String?> onCategoryChanged;
  final ValueChanged<String?> onPriorityChanged;
  final ValueChanged<DateTime?> onDateFromChanged;
  final ValueChanged<DateTime?> onDateToChanged;
  final VoidCallback onSearch;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: queryController,
              onChanged: onQueryChanged,
              onSubmitted: (_) => onSearch(),
              decoration: const InputDecoration(
                labelText: 'Search query',
                hintText: 'Request number, title, user, document...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            if (suggestions.isNotEmpty)
              Card(
                margin: const EdgeInsets.only(top: 4),
                child: Column(
                  children: [
                    for (final suggestion in suggestions)
                      ListTile(
                        dense: true,
                        title: Text('${suggestion['request_number'] ?? ''}'),
                        subtitle: Text('${suggestion['title'] ?? ''}'),
                        onTap: () => onSuggestionSelected(suggestion),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final fields = [
                  _SearchDropdown(
                    label: 'Search in',
                    value: searchType,
                    values: searchTypes,
                    onChanged: onSearchTypeChanged,
                  ),
                  _SearchDropdown(
                    label: 'Status',
                    value: status,
                    values: statuses,
                    onChanged: onStatusChanged,
                  ),
                  _SearchDropdown(
                    label: 'Risk level',
                    value: riskLevel,
                    values: riskLevels,
                    onChanged: onRiskChanged,
                  ),
                  _SearchDropdown(
                    label: 'Category',
                    value: category,
                    values: categories,
                    onChanged: onCategoryChanged,
                  ),
                  _SearchDropdown(
                    label: 'Priority',
                    value: priority,
                    values: priorities,
                    onChanged: onPriorityChanged,
                  ),
                ];
                return Wrap(spacing: 12, runSpacing: 12, children: fields);
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _DateButton(
                  label: 'From',
                  value: dateFrom,
                  onChanged: onDateFromChanged,
                ),
                _DateButton(
                  label: 'To',
                  value: dateTo,
                  onChanged: onDateToChanged,
                ),
                FilledButton.icon(
                  onPressed: onSearch,
                  icon: const Icon(Icons.search),
                  label: const Text('Search'),
                ),
                OutlinedButton.icon(
                  onPressed: onSave,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save filter'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchDropdown extends StatelessWidget {
  const _SearchDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> values;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      child: DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final item in values)
            DropdownMenuItem<String?>(
              value: item,
              child: Text(_humanize(item)),
            ),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () async {
        final date = await showDatePicker(
          context: context,
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
          initialDate: value ?? DateTime.now(),
        );
        if (date != null) onChanged(date);
      },
      icon: const Icon(Icons.calendar_today_outlined),
      label: Text(value == null ? '$label date' : '$label ${_apiDate(value!)}'),
    );
  }
}

class _SavedFiltersCard extends StatelessWidget {
  const _SavedFiltersCard({
    required this.future,
    required this.onApply,
    required this.onDelete,
  });

  final Future<List<SavedSearchFilter>> future;
  final ValueChanged<SavedSearchFilter> onApply;
  final ValueChanged<SavedSearchFilter> onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<List<SavedSearchFilter>>(
          future: future,
          builder: (context, snapshot) {
            final filters = snapshot.data ?? const <SavedSearchFilter>[];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saved filters',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData)
                  const LinearProgressIndicator()
                else if (snapshot.hasError)
                  const Text('Saved filters are unavailable right now.')
                else if (filters.isEmpty)
                  const Text('Save a filter to reuse it later.')
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final filter in filters)
                        InputChip(
                          label: Text(
                            filter.isShared
                                ? '${filter.name} · Shared'
                                : filter.name,
                          ),
                          onPressed: () => onApply(filter),
                          onDeleted: () => onDelete(filter),
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ResultsView extends StatelessWidget {
  const _ResultsView({required this.results});

  final GlobalSearchResults results;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${results.count('total')} result${results.count('total') == 1 ? '' : 's'}',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        _ResultSection(
          title: 'Requests',
          icon: Icons.description_outlined,
          items: results.requests,
          subtitle: (item) =>
              '${item['request_number'] ?? ''} · ${_humanize('${item['status'] ?? ''}')}',
          titleOf: (item) => '${item['title'] ?? ''}',
        ),
        _ResultSection(
          title: 'Users',
          icon: Icons.people_outline,
          items: results.users,
          subtitle: (item) =>
              '${item['username'] ?? ''} · ${item['department'] ?? 'No department'}',
          titleOf: (item) => '${item['name'] ?? ''}',
        ),
        _ResultSection(
          title: 'Departments',
          icon: Icons.groups_outlined,
          items: results.departments,
          subtitle: (item) => 'Head: ${item['head'] ?? 'Not assigned'}',
          titleOf: (item) => '${item['name'] ?? ''}',
        ),
        _ResultSection(
          title: 'Documents',
          icon: Icons.folder_open_outlined,
          items: results.documents,
          subtitle: (item) =>
              '${item['request_number'] ?? ''} · ${item['file_type'] ?? ''}',
          titleOf: (item) => '${item['filename'] ?? ''}',
        ),
        _ResultSection(
          title: 'Audit logs',
          icon: Icons.history,
          items: results.auditLogs,
          subtitle: (item) =>
              '${item['action'] ?? ''} · ${item['model_name'] ?? ''}',
          titleOf: (item) => '${item['message'] ?? ''}',
        ),
      ],
    );
  }
}

class _ResultSection extends StatelessWidget {
  const _ResultSection({
    required this.title,
    required this.icon,
    required this.items,
    required this.subtitle,
    required this.titleOf,
  });

  final String title;
  final IconData icon;
  final List<Map<String, dynamic>> items;
  final String Function(Map<String, dynamic>) subtitle;
  final String Function(Map<String, dynamic>) titleOf;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            for (final item in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  titleOf(item),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  subtitle(item),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SearchEmpty extends StatelessWidget {
  const _SearchEmpty({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Center(child: Text(message, textAlign: TextAlign.center)),
      ),
    );
  }
}

class _SearchError extends StatelessWidget {
  const _SearchError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

DateTime? _parseDate(Object? value) {
  return value is String ? DateTime.tryParse(value) : null;
}

String _apiDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

String _humanize(String value) {
  if (value.trim().isEmpty) return 'Unknown';
  return value
      .toLowerCase()
      .split('_')
      .map(
        (part) => part.isEmpty
            ? part
            : '${part[0].toUpperCase()}${part.substring(1)}',
      )
      .join(' ');
}

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
