import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/search_models.dart';
import '../data/search_repository.dart';

class SearchEnhancementsPage extends StatefulWidget {
  const SearchEnhancementsPage({super.key, required this.repository});

  final SearchRepository repository;

  @override
  State<SearchEnhancementsPage> createState() => _SearchEnhancementsPageState();
}

class _SearchEnhancementsPageState extends State<SearchEnhancementsPage> {
  late final TextEditingController _queryController;
  late Future<List<SearchAlert>> _alertsFuture;
  Future<SemanticSearchResults>? _resultsFuture;
  final String _frequency = 'DAILY';
  String? _busyAction;

  @override
  void initState() {
    super.initState();
    _queryController = TextEditingController();
    _alertsFuture = widget.repository.fetchAlerts();
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Semantic search & alerts')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1050),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Semantic search & alerts',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Find authorized documents by meaning and receive scheduled notifications when new matches appear.',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _SemanticSearchCard(
                      controller: _queryController,
                      future: _resultsFuture,
                      onSearch: _runSearch,
                    ),
                    const SizedBox(height: 20),
                    _AlertsCard(
                      future: _alertsFuture,
                      busyAction: _busyAction,
                      onCreate: _createAlert,
                      onToggle: _toggleAlert,
                      onDelete: _deleteAlert,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    final alerts = widget.repository.fetchAlerts();
    setState(() {
      _alertsFuture = alerts;
      if (_queryController.text.trim().isNotEmpty) {
        _resultsFuture = widget.repository.semanticSearch(
          query: _queryController.text,
        );
      }
    });
    try {
      await alerts;
    } catch (_) {
      // The card renders the error state.
    }
  }

  void _runSearch() {
    final query = _queryController.text.trim();
    if (query.isEmpty) {
      _showError(const FormatException('Enter a semantic search query.'));
      return;
    }
    setState(() {
      _resultsFuture = widget.repository.semanticSearch(query: query);
    });
  }

  Future<void> _createAlert() async {
    final draft = await _showAlertDialog();
    if (draft == null) return;
    setState(() => _busyAction = 'create');
    try {
      await widget.repository.createAlert(
        name: draft.name,
        query: draft.query,
        frequency: draft.frequency,
      );
      _finishMutation('Search alert created.');
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _toggleAlert(SearchAlert alert, bool value) async {
    setState(() => _busyAction = 'toggle-${alert.id}');
    try {
      await widget.repository.updateAlert(alertId: alert.id, isActive: value);
      _finishMutation(
        value ? 'Search alert activated.' : 'Search alert paused.',
      );
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _deleteAlert(SearchAlert alert) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete search alert?'),
        content: Text('Remove “${alert.name}” from your scheduled alerts?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busyAction = 'delete-${alert.id}');
    try {
      await widget.repository.deleteAlert(alert.id);
      _finishMutation('Search alert deleted.');
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<_AlertDraft?> _showAlertDialog() {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final queryController = TextEditingController(
      text: _queryController.text.trim(),
    );
    var frequency = _frequency;
    return showDialog<_AlertDraft>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create search alert'),
          content: SizedBox(
            width: 500,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameController,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Alert name'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter an alert name.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: queryController,
                    decoration: const InputDecoration(
                      labelText: 'Search query',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a search query.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: frequency,
                    decoration: const InputDecoration(labelText: 'Frequency'),
                    items: const [
                      DropdownMenuItem(value: 'HOURLY', child: Text('Hourly')),
                      DropdownMenuItem(value: 'DAILY', child: Text('Daily')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => frequency = value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                Navigator.pop(
                  context,
                  _AlertDraft(
                    name: nameController.text.trim(),
                    query: queryController.text.trim(),
                    frequency: frequency,
                  ),
                );
              },
              child: const Text('Create alert'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nameController.dispose();
      queryController.dispose();
    });
  }

  void _finishMutation(String message) {
    if (!mounted) return;
    setState(() {
      _busyAction = null;
      _alertsFuture = widget.repository.fetchAlerts();
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _failMutation(Object error) {
    if (!mounted) return;
    setState(() => _busyAction = null);
    _showError(error);
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_errorMessage(error)),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

class _AlertDraft {
  const _AlertDraft({
    required this.name,
    required this.query,
    required this.frequency,
  });

  final String name;
  final String query;
  final String frequency;
}

class _SemanticSearchCard extends StatelessWidget {
  const _SemanticSearchCard({
    required this.controller,
    required this.future,
    required this.onSearch,
  });

  final TextEditingController controller;
  final Future<SemanticSearchResults>? future;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return _SearchEnhancementCard(
      title: 'Semantic document search',
      icon: Icons.auto_awesome_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: controller,
            onSubmitted: (_) => onSearch(),
            decoration: const InputDecoration(
              labelText: 'Describe what you need',
              hintText: 'Example: supplier invoice for finance payment',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onSearch,
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Search documents'),
          ),
          if (future != null) ...[
            const SizedBox(height: 16),
            FutureBuilder<SemanticSearchResults>(
              future: future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError && !snapshot.hasData) {
                  return Text(_errorMessage(snapshot.error));
                }
                final results = snapshot.data?.results ?? const [];
                if (results.isEmpty) {
                  return const Text('No semantic matches found.');
                }
                return Column(
                  children: [
                    for (final result in results)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          child: Text('${(result.score * 100).round()}%'),
                        ),
                        title: Text(result.filename),
                        subtitle: Text(
                          '${result.requestNumber} · ${result.matchedTerms.join(', ')}',
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _AlertsCard extends StatelessWidget {
  const _AlertsCard({
    required this.future,
    required this.busyAction,
    required this.onCreate,
    required this.onToggle,
    required this.onDelete,
  });

  final Future<List<SearchAlert>> future;
  final String? busyAction;
  final VoidCallback onCreate;
  final Future<void> Function(SearchAlert, bool) onToggle;
  final Future<void> Function(SearchAlert) onDelete;

  @override
  Widget build(BuildContext context) {
    return _SearchEnhancementCard(
      title: 'Scheduled search alerts',
      icon: Icons.notifications_active_outlined,
      action: FilledButton.tonalIcon(
        onPressed: busyAction == 'create' ? null : onCreate,
        icon: const Icon(Icons.add_alert_outlined),
        label: const Text('New alert'),
      ),
      child: FutureBuilder<List<SearchAlert>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return Text(_errorMessage(snapshot.error));
          }
          final alerts = snapshot.data ?? const <SearchAlert>[];
          if (alerts.isEmpty) {
            return const Text('No scheduled search alerts yet.');
          }
          return Column(
            children: [
              for (final alert in alerts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    alert.isActive
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                  ),
                  title: Text(alert.name),
                  subtitle: Text(
                    '${alert.query} · ${_humanize(alert.frequency)}',
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Switch.adaptive(
                        value: alert.isActive,
                        onChanged: busyAction == 'toggle-${alert.id}'
                            ? null
                            : (value) => onToggle(alert, value),
                      ),
                      IconButton(
                        tooltip: 'Delete alert',
                        onPressed: busyAction == 'delete-${alert.id}'
                            ? null
                            : () => onDelete(alert),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SearchEnhancementCard extends StatelessWidget {
  const _SearchEnhancementCard({
    required this.title,
    required this.icon,
    required this.child,
    this.action,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (action case final Widget value) value,
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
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
  if (error is FormatException) return error.message;
  return 'Check that the Django API is running and try again.';
}
