import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/admin_models.dart';
import '../data/admin_repository.dart';

class WorkflowManagementPage extends StatefulWidget {
  const WorkflowManagementPage({super.key, required this.repository});

  final AdminRepository repository;

  @override
  State<WorkflowManagementPage> createState() => _WorkflowManagementPageState();
}

class _WorkflowManagementPageState extends State<WorkflowManagementPage> {
  late Future<List<ManagedWorkflow>> _workflowsFuture;
  Future<List<WorkflowRevision>>? _revisionsFuture;
  int? _selectedWorkflowId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _workflowsFuture = _loadWorkflows();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Workflow versioning'),
        actions: [
          IconButton(
            onPressed: _busy ? null : _reload,
            tooltip: 'Refresh workflows',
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
                child: FutureBuilder<List<ManagedWorkflow>>(
                  future: _workflowsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const SizedBox(
                        height: 320,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError && !snapshot.hasData) {
                      return _WorkflowError(
                        message: _errorMessage(snapshot.error),
                        onRetry: _reload,
                      );
                    }
                    final workflows =
                        snapshot.data ?? const <ManagedWorkflow>[];
                    if (workflows.isEmpty) {
                      return const _WorkflowEmpty();
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Workflow versions',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Publish a controlled revision or restore an earlier workflow definition without losing request history.',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 20),
                        for (final workflow in workflows) ...[
                          _WorkflowCard(
                            workflow: workflow,
                            selected: workflow.id == _selectedWorkflowId,
                            busy: _busy,
                            onSelect: () => _selectWorkflow(workflow),
                            onPublish: () => _publish(workflow),
                          ),
                          if (workflow.id == _selectedWorkflowId)
                            _RevisionPanel(
                              future: _revisionsFuture,
                              busy: _busy,
                              onRollback: (revision) =>
                                  _rollback(workflow, revision),
                            ),
                          const SizedBox(height: 14),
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

  Future<List<ManagedWorkflow>> _loadWorkflows() {
    return widget.repository.fetchManagedWorkflows();
  }

  Future<void> _refresh() async {
    final future = _loadWorkflows();
    setState(() => _workflowsFuture = future);
    try {
      await future;
    } catch (_) {
      // The FutureBuilder displays the API error.
    }
  }

  void _reload() {
    setState(() {
      _workflowsFuture = _loadWorkflows();
      _revisionsFuture = null;
      _selectedWorkflowId = null;
    });
  }

  void _selectWorkflow(ManagedWorkflow workflow) {
    setState(() {
      if (_selectedWorkflowId == workflow.id) {
        _selectedWorkflowId = null;
        _revisionsFuture = null;
      } else {
        _selectedWorkflowId = workflow.id;
        _revisionsFuture = widget.repository.fetchWorkflowRevisions(
          workflow.id,
        );
      }
    });
  }

  Future<void> _publish(ManagedWorkflow workflow) async {
    final confirmed = await _confirm(
      title: 'Publish workflow?',
      message:
          'Publish the current definition of “${workflow.name}” as a new revision?',
      confirmLabel: 'Publish',
    );
    if (!confirmed || !mounted) return;
    await _runAction(() => widget.repository.publishWorkflow(workflow.id));
  }

  Future<void> _rollback(
    ManagedWorkflow workflow,
    WorkflowRevision revision,
  ) async {
    final confirmed = await _confirm(
      title: 'Restore revision ${revision.revisionNumber}?',
      message:
          'This creates a new draft from the selected historical revision.',
      confirmLabel: 'Restore',
    );
    if (!confirmed || !mounted) return;
    await _runAction(
      () => widget.repository.rollbackWorkflow(
        workflowId: workflow.id,
        revisionId: revision.id,
      ),
    );
  }

  Future<void> _runAction(
    Future<Map<String, dynamic>> Function() action,
  ) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _workflowsFuture = _loadWorkflows();
        if (_selectedWorkflowId != null) {
          _revisionsFuture = widget.repository.fetchWorkflowRevisions(
            _selectedWorkflowId!,
          );
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Workflow version updated.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ) ??
        false;
  }
}

class _WorkflowCard extends StatelessWidget {
  const _WorkflowCard({
    required this.workflow,
    required this.selected,
    required this.busy,
    required this.onSelect,
    required this.onPublish,
  });

  final ManagedWorkflow workflow;
  final bool selected;
  final bool busy;
  final VoidCallback onSelect;
  final VoidCallback onPublish;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        workflow.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${_humanize(workflow.category)} · v${workflow.version} · ${workflow.steps.length} steps',
                      ),
                    ],
                  ),
                ),
                Chip(label: Text(_humanize(workflow.lifecycleStatus))),
              ],
            ),
            if (workflow.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(workflow.description),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: busy ? null : onSelect,
                  icon: Icon(selected ? Icons.expand_less : Icons.history),
                  label: Text(selected ? 'Hide versions' : 'View versions'),
                ),
                FilledButton.tonalIcon(
                  onPressed: busy ? null : onPublish,
                  icon: const Icon(Icons.publish_outlined),
                  label: const Text('Publish current'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RevisionPanel extends StatelessWidget {
  const _RevisionPanel({
    required this.future,
    required this.busy,
    required this.onRollback,
  });

  final Future<List<WorkflowRevision>>? future;
  final bool busy;
  final ValueChanged<WorkflowRevision> onRollback;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(left: 20, right: 20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<List<WorkflowRevision>>(
          future: future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return Text(_errorMessage(snapshot.error));
            }
            final revisions = snapshot.data ?? const <WorkflowRevision>[];
            if (revisions.isEmpty) return const Text('No revisions recorded.');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Revision history',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                for (final revision in revisions)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      child: Text('${revision.revisionNumber}'),
                    ),
                    title: Text(_humanize(revision.status)),
                    subtitle: Text(_formatDate(context, revision.createdAt)),
                    trailing: revision.status == 'PUBLISHED'
                        ? const Chip(label: Text('Active'))
                        : OutlinedButton(
                            onPressed: busy ? null : () => onRollback(revision),
                            child: const Text('Restore'),
                          ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WorkflowError extends StatelessWidget {
  const _WorkflowError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Card(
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
      ),
    );
  }
}

class _WorkflowEmpty extends StatelessWidget {
  const _WorkflowEmpty();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Text('No workflows are available for administration.'),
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

String _formatDate(BuildContext context, DateTime? value) {
  if (value == null) return 'Unknown date';
  final local = value.toLocal();
  return '${MaterialLocalizations.of(context).formatMediumDate(local)}, '
      '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
