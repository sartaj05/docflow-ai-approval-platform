import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/requests_repository.dart';
import '../data/watch_models.dart';

class RequestWatchCard extends StatefulWidget {
  const RequestWatchCard({
    super.key,
    required this.repository,
    required this.requestId,
    required this.currentUserId,
  });

  final RequestsRepository repository;
  final int requestId;
  final int? currentUserId;

  @override
  State<RequestWatchCard> createState() => _RequestWatchCardState();
}

class _RequestWatchCardState extends State<RequestWatchCard> {
  late Future<List<RequestWatcher>> _watchersFuture;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _watchersFuture = widget.repository.fetchWatchers(widget.requestId);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: FutureBuilder<List<RequestWatcher>>(
          future: _watchersFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Row(
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text('Loading watchers...'),
                ],
              );
            }
            if (snapshot.hasError && !snapshot.hasData) {
              return _WatchError(
                message: _errorMessage(snapshot.error),
                onRetry: _reload,
              );
            }
            final watchers = snapshot.data ?? const <RequestWatcher>[];
            final isWatching =
                widget.currentUserId != null &&
                watchers.any(
                  (watcher) => watcher.userId == widget.currentUserId,
                );
            return _WatchCardContent(
              watchers: watchers,
              isWatching: isWatching,
              saving: _saving,
              onToggle: () => _toggle(isWatching),
              onPreferences: isWatching ? _openPreferences : null,
            );
          },
        ),
      ),
    );
  }

  void _reload() {
    setState(() {
      _watchersFuture = widget.repository.fetchWatchers(widget.requestId);
    });
  }

  Future<void> _toggle(bool isWatching) async {
    setState(() => _saving = true);
    try {
      await widget.repository.setWatching(
        requestId: widget.requestId,
        watching: !isWatching,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _watchersFuture = widget.repository.fetchWatchers(widget.requestId);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _openPreferences() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WatchPreferencesPage(
          repository: widget.repository,
          requestId: widget.requestId,
        ),
      ),
    );
  }
}

class _WatchCardContent extends StatelessWidget {
  const _WatchCardContent({
    required this.watchers,
    required this.isWatching,
    required this.saving,
    required this.onToggle,
    required this.onPreferences,
  });

  final List<RequestWatcher> watchers;
  final bool isWatching;
  final bool saving;
  final VoidCallback onToggle;
  final VoidCallback? onPreferences;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isWatching
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Request watchers',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              isWatching
                  ? 'You receive updates for this request.'
                  : 'Follow this request for activity notifications.',
            ),
            const SizedBox(height: 8),
            if (watchers.isEmpty)
              const Text('No active watchers yet.')
            else
              Text(
                '${watchers.length} active watcher${watchers.length == 1 ? '' : 's'}: ${watchers.map((watcher) => watcher.name).join(', ')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        );
        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: saving ? null : onToggle,
              icon: saving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(isWatching ? Icons.visibility_off : Icons.visibility),
              label: Text(isWatching ? 'Stop watching' : 'Watch request'),
            ),
            if (onPreferences != null)
              OutlinedButton.icon(
                onPressed: onPreferences,
                icon: const Icon(Icons.tune),
                label: const Text('Notification preferences'),
              ),
          ],
        );
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [details, const SizedBox(height: 14), actions],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: details),
            const SizedBox(width: 12),
            actions,
          ],
        );
      },
    );
  }
}

class WatchPreferencesPage extends StatefulWidget {
  const WatchPreferencesPage({
    super.key,
    required this.repository,
    required this.requestId,
  });

  final RequestsRepository repository;
  final int requestId;

  @override
  State<WatchPreferencesPage> createState() => _WatchPreferencesPageState();
}

class _WatchPreferencesPageState extends State<WatchPreferencesPage> {
  late Future<WatchPreferences> _preferencesFuture;
  final Set<String> _saving = <String>{};

  static const _fields = <String, String>{
    'receive_comment_notifications': 'Comments and discussion',
    'receive_document_notifications': 'Document updates',
    'receive_approval_notifications': 'Approval activity',
    'receive_ai_notifications': 'AI and OCR processing',
    'receive_certificate_notifications': 'Certificates',
    'receive_reminder_notifications': 'Reminders and SLA alerts',
  };

  @override
  void initState() {
    super.initState();
    _preferencesFuture = widget.repository.fetchWatchPreferences(
      widget.requestId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Watcher notification preferences')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: FutureBuilder<WatchPreferences>(
                future: _preferencesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 260,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _WatchError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final preferences =
                      snapshot.data ??
                      const WatchPreferences(values: <String, bool>{});
                  return Card(
                    child: Column(
                      children: [
                        for (final entry in _fields.entries)
                          SwitchListTile.adaptive(
                            title: Text(entry.value),
                            value: preferences.get(entry.key),
                            onChanged: _saving.contains(entry.key)
                                ? null
                                : (value) => _change(entry.key, value),
                            secondary: _saving.contains(entry.key)
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : null,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _reload() {
    setState(() {
      _preferencesFuture = widget.repository.fetchWatchPreferences(
        widget.requestId,
      );
    });
  }

  Future<void> _change(String key, bool value) async {
    setState(() => _saving.add(key));
    try {
      final preferences = await widget.repository.updateWatchPreferences(
        requestId: widget.requestId,
        payload: {key: value},
      );
      if (!mounted) return;
      setState(() {
        _saving.remove(key);
        _preferencesFuture = Future.value(preferences);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving.remove(key));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

class _WatchError extends StatelessWidget {
  const _WatchError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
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

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
