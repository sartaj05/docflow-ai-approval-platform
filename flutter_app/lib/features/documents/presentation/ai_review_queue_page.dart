import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/document_models.dart';
import '../data/documents_repository.dart';

class AIReviewQueuePage extends StatefulWidget {
  const AIReviewQueuePage({super.key, required this.repository});

  final DocumentsRepository repository;

  @override
  State<AIReviewQueuePage> createState() => _AIReviewQueuePageState();
}

class _AIReviewQueuePageState extends State<AIReviewQueuePage> {
  late Future<List<AIReviewQueueItem>> _queueFuture;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _queueFuture = _loadQueue();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI review queue'),
        actions: [
          IconButton(
            onPressed: _saving ? null : _reload,
            tooltip: 'Refresh review queue',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: FutureBuilder<List<AIReviewQueueItem>>(
                  future: _queueFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const SizedBox(
                        height: 320,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError && !snapshot.hasData) {
                      return _QueueError(
                        message: _errorMessage(snapshot.error),
                        onRetry: _reload,
                      );
                    }
                    final items = snapshot.data ?? const <AIReviewQueueItem>[];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Human review queue',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Review low-confidence AI results before they influence approval decisions.',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 18),
                        Chip(
                          avatar: const Icon(
                            Icons.fact_check_outlined,
                            size: 18,
                          ),
                          label: Text(
                            '${items.length} pending ${items.length == 1 ? 'review' : 'reviews'}',
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (items.isEmpty)
                          const _QueueEmpty()
                        else
                          for (final item in items) ...[
                            _QueueItemCard(
                              item: item,
                              saving: _saving,
                              onReview: () => _review(item),
                            ),
                            const SizedBox(height: 12),
                          ],
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<List<AIReviewQueueItem>> _loadQueue() {
    return widget.repository.fetchAiReviewQueue();
  }

  Future<void> _refresh() async {
    final future = _loadQueue();
    setState(() => _queueFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder displays the API error.
    }
  }

  void _reload() {
    setState(() => _queueFuture = _loadQueue());
  }

  Future<void> _review(AIReviewQueueItem item) async {
    final decision = await showDialog<_ReviewDecision>(
      context: context,
      builder: (_) => const _ReviewDialog(),
    );
    if (decision == null || !mounted) return;

    setState(() => _saving = true);
    try {
      await widget.repository.decideAiReview(
        attachmentId: item.id,
        decision: decision.value,
        note: decision.note,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _queueFuture = _loadQueue();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('AI result ${decision.value}d.')));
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
}

class _QueueItemCard extends StatelessWidget {
  const _QueueItemCard({
    required this.item,
    required this.saving,
    required this.onReview,
  });

  final AIReviewQueueItem item;
  final bool saving;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final confidence = item.aiConfidence;
    return Card(
      child: ExpansionTile(
        leading: CircleAvatar(child: Icon(_riskIcon(item.riskLevel))),
        title: Text(
          item.filename,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${item.requestNumber} · ${_humanize(item.aiCategory)} · Confidence ${confidence == null ? 'unknown' : '${(confidence * 100).toStringAsFixed(0)}%'}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (item.aiSummary.isNotEmpty)
            Align(alignment: Alignment.centerLeft, child: Text(item.aiSummary)),
          if (item.riskNotes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                item.riskNotes,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
          if (item.aiExtractedData.isNotEmpty) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Extracted fields: ${item.aiExtractedData.keys.join(', ')}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: saving ? null : onReview,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Review result'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewDecision {
  const _ReviewDecision({required this.value, required this.note});

  final String value;
  final String note;
}

class _ReviewDialog extends StatefulWidget {
  const _ReviewDialog();

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Review AI result'),
      content: TextField(
        controller: _noteController,
        minLines: 3,
        maxLines: 6,
        decoration: const InputDecoration(
          labelText: 'Review note (optional)',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.pop(
            context,
            _ReviewDecision(value: 'reject', note: _noteController.text.trim()),
          ),
          child: const Text('Reject'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _ReviewDecision(
              value: 'approve',
              note: _noteController.text.trim(),
            ),
          ),
          child: const Text('Approve'),
        ),
      ],
    );
  }
}

class _QueueError extends StatelessWidget {
  const _QueueError({required this.message, required this.onRetry});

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
            const SizedBox(height: 14),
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

class _QueueEmpty extends StatelessWidget {
  const _QueueEmpty();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: Text('No AI results are waiting for review.')),
      ),
    );
  }
}

IconData _riskIcon(String? riskLevel) {
  return switch (riskLevel) {
    'HIGH' => Icons.warning_amber_rounded,
    'MEDIUM' => Icons.error_outline,
    _ => Icons.auto_awesome_outlined,
  };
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
