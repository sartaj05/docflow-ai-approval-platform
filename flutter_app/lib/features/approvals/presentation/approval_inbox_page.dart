import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/approval_models.dart';
import '../data/approvals_repository.dart';

class ApprovalInboxPage extends StatefulWidget {
  const ApprovalInboxPage({super.key, required this.repository});

  final ApprovalsRepository repository;

  @override
  State<ApprovalInboxPage> createState() => _ApprovalInboxPageState();
}

class _ApprovalInboxPageState extends State<ApprovalInboxPage> {
  late Future<List<ApprovalInboxItem>> _inboxFuture;

  @override
  void initState() {
    super.initState();
    _inboxFuture = widget.repository.fetchInbox();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: FutureBuilder<List<ApprovalInboxItem>>(
                future: _inboxFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 320,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _InboxError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final items = snapshot.data ?? const <ApprovalInboxItem>[];
                  if (items.isEmpty) return const _EmptyInbox();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _InboxHeader(count: items.length),
                      const SizedBox(height: 20),
                      for (final item in items) ...[
                        _InboxCard(item: item, onOpen: _openReview),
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
    );
  }

  Future<void> _refresh() async {
    final future = widget.repository.fetchInbox();
    setState(() {
      _inboxFuture = future;
    });
    try {
      await future;
    } catch (_) {
      // FutureBuilder displays the API error after refresh completes.
    }
  }

  void _reload() {
    setState(() {
      _inboxFuture = widget.repository.fetchInbox();
    });
  }

  Future<void> _openReview(ApprovalInboxItem item) async {
    final result = await Navigator.of(context).push<ApprovalActionResult>(
      MaterialPageRoute<ApprovalActionResult>(
        builder: (_) =>
            ApprovalReviewPage(repository: widget.repository, item: item),
      ),
    );
    if (result != null && mounted) _reload();
  }
}

class _InboxHeader extends StatelessWidget {
  const _InboxHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Approval inbox',
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Review approval steps assigned to you in the active workspace.',
          style: Theme.of(
            context,
          ).textTheme.bodyLarge?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Chip(
          avatar: const Icon(Icons.pending_actions_outlined, size: 18),
          label: Text('$count pending ${count == 1 ? 'step' : 'steps'}'),
        ),
      ],
    );
  }
}

class _InboxCard extends StatelessWidget {
  const _InboxCard({required this.item, required this.onOpen});

  final ApprovalInboxItem item;
  final ValueChanged<ApprovalInboxItem> onOpen;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dueColor = item.isOverdue ? colorScheme.error : colorScheme.primary;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(item),
        child: Padding(
          padding: const EdgeInsets.all(18),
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
                          item.requestNumber,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.requestTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(
                    label: Text(_humanize(item.requestStatus)),
                    backgroundColor: colorScheme.primaryContainer,
                  ),
                  Chip(label: Text('Step ${item.stepOrder}')),
                  Chip(label: Text(_humanize(item.roleRequired))),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _InboxMeta(
                    icon: item.isOverdue
                        ? Icons.warning_amber_outlined
                        : Icons.schedule_outlined,
                    label: item.isOverdue
                        ? 'Overdue'
                        : 'Due ${_formatDateTime(context, item.dueAt)}',
                    color: dueColor,
                  ),
                  _InboxMeta(
                    icon: Icons.verified_outlined,
                    label: _humanize(item.status),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ApprovalReviewPage extends StatefulWidget {
  const ApprovalReviewPage({
    super.key,
    required this.repository,
    required this.item,
  });

  final ApprovalsRepository repository;
  final ApprovalInboxItem item;

  @override
  State<ApprovalReviewPage> createState() => _ApprovalReviewPageState();
}

class _ApprovalReviewPageState extends State<ApprovalReviewPage> {
  final _commentController = TextEditingController();
  String? _error;
  bool _submitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return Scaffold(
      appBar: AppBar(title: Text(item.requestNumber)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.requestNumber,
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.requestTitle,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 18,
                            runSpacing: 8,
                            children: [
                              _InboxMeta(
                                icon: Icons.format_list_numbered,
                                label: 'Approval step ${item.stepOrder}',
                              ),
                              _InboxMeta(
                                icon: Icons.badge_outlined,
                                label: _humanize(item.roleRequired),
                              ),
                              _InboxMeta(
                                icon: Icons.schedule_outlined,
                                label: item.isOverdue
                                    ? 'Overdue'
                                    : 'Due ${_formatDateTime(context, item.dueAt)}',
                                color: item.isOverdue
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null) ...[
                    _InlineError(message: _error!),
                    const SizedBox(height: 16),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: TextField(
                        controller: _commentController,
                        minLines: 5,
                        maxLines: 10,
                        enabled: !_submitting,
                        decoration: const InputDecoration(
                          labelText: 'Comment or decision note',
                          hintText:
                              'Add context for the requester and audit trail',
                          alignLabelWithHint: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _submitting
                            ? null
                            : () => _submit('comment'),
                        icon: const Icon(Icons.comment_outlined),
                        label: const Text('Comment'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _submitting ? null : () => _submit('reject'),
                        icon: const Icon(Icons.close),
                        label: const Text('Reject'),
                      ),
                      FilledButton.icon(
                        onPressed: _submitting
                            ? null
                            : () => _submit('approve'),
                        icon: _submitting
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: const Text('Approve'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submit(String action) async {
    final comment = _commentController.text.trim();
    if ((action == 'reject' || action == 'comment') && comment.isEmpty) {
      setState(
        () => _error = action == 'reject'
            ? 'A rejection reason is required.'
            : 'A comment is required.',
      );
      return;
    }

    if (action != 'comment') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            action == 'approve' ? 'Approve request?' : 'Reject request?',
          ),
          content: Text(
            action == 'approve'
                ? 'This records your approval for the current step.'
                : 'This rejects the request and closes its pending steps.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(action == 'approve' ? 'Approve' : 'Reject'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    setState(() {
      _error = null;
      _submitting = true;
    });
    try {
      final result = switch (action) {
        'approve' => await widget.repository.approveStep(
          stepId: widget.item.id,
          comment: comment,
        ),
        'reject' => await widget.repository.rejectStep(
          stepId: widget.item.id,
          comment: comment,
        ),
        _ => await widget.repository.commentOnStep(
          stepId: widget.item.id,
          comment: comment,
        ),
      };
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = _errorMessage(error);
      });
    }
  }
}

class _InboxMeta extends StatelessWidget {
  const _InboxMeta({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final effectiveColor =
        color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: effectiveColor),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}

class _EmptyInbox extends StatelessWidget {
  const _EmptyInbox();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _InboxHeader(count: 0),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.task_alt_outlined,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Inbox is clear',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text('New assigned approval steps will appear here.'),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InboxError extends StatelessWidget {
  const _InboxError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 44,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Could not load approval inbox',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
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

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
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

String _formatDateTime(BuildContext context, DateTime? value) {
  if (value == null) return 'Not scheduled';
  final local = value.toLocal();
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatMediumDate(local)}, ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
