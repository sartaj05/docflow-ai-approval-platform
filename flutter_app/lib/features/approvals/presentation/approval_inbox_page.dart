import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/approval_models.dart';
import '../data/approvals_repository.dart';
import 'reminder_history_dialog.dart';

class ApprovalInboxPage extends StatefulWidget {
  const ApprovalInboxPage({super.key, required this.repository});

  final ApprovalsRepository repository;

  @override
  State<ApprovalInboxPage> createState() => _ApprovalInboxPageState();
}

class _ApprovalInboxPageState extends State<ApprovalInboxPage> {
  late Future<List<ApprovalInboxItem>> _inboxFuture;
  final Set<int> _selectedStepIds = <int>{};
  bool _bulkSubmitting = false;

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
                  if (items.isEmpty) {
                    return _EmptyInbox(onReminders: _openReminderHistory);
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _InboxHeader(
                        count: items.length,
                        onReminders: _openReminderHistory,
                      ),
                      if (_selectedStepIds.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        _BulkActionBar(
                          count: _selectedStepIds.length,
                          busy: _bulkSubmitting,
                          onApprove: () => _runBulkAction('approve'),
                          onReject: () => _runBulkAction('reject'),
                          onComment: () => _runBulkAction('comment'),
                          onClear: () => setState(() => _selectedStepIds.clear()),
                        ),
                      ],
                      const SizedBox(height: 20),
                      for (final item in items) ...[
                        _InboxCard(
                          item: item,
                          selected: _selectedStepIds.contains(item.id),
                          onToggle: (selected) => setState(() {
                            if (selected) {
                              _selectedStepIds.add(item.id);
                            } else {
                              _selectedStepIds.remove(item.id);
                            }
                          }),
                          onOpen: _openReview,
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

  Future<void> _runBulkAction(String action) async {
    if (_selectedStepIds.isEmpty || _bulkSubmitting) return;
    final commentController = TextEditingController();
    final comment = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${_humanize(action)} ${_selectedStepIds.length} steps?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              action == 'approve'
                  ? 'This will record an approval for every selected step.'
                  : action == 'reject'
                      ? 'This will reject every selected step and close its request.'
                      : 'Add one comment to every selected step.',
            ),
            if (action != 'approve') ...[
              const SizedBox(height: 16),
              TextField(
                controller: commentController,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: action == 'reject' ? 'Rejection reason' : 'Comment',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(commentController.text.trim()),
            child: Text(_humanize(action)),
          ),
        ],
      ),
    );
    commentController.dispose();
    if (comment == null || !mounted) return;
    if ((action == 'reject' || action == 'comment') && comment.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A comment is required for this action.')),
      );
      return;
    }
    setState(() => _bulkSubmitting = true);
    try {
      final result = await widget.repository.bulkAction(
        stepIds: _selectedStepIds.toList(growable: false),
        action: action,
        comment: comment,
      );
      if (!mounted) return;
      setState(() {
        _bulkSubmitting = false;
        _selectedStepIds.clear();
        _inboxFuture = widget.repository.fetchInbox();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${result['processed'] ?? 0} processed, ${result['failed'] ?? 0} failed.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _bulkSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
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

  Future<void> _openReminderHistory() async {
    await showDialog<void>(
      context: context,
      builder: (_) => ReminderHistoryDialog(repository: widget.repository),
    );
  }
}

class _InboxHeader extends StatelessWidget {
  const _InboxHeader({required this.count, required this.onReminders});

  final int count;
  final VoidCallback onReminders;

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
        Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
              avatar: const Icon(Icons.pending_actions_outlined, size: 18),
              label: Text('$count pending ${count == 1 ? 'step' : 'steps'}'),
            ),
            OutlinedButton.icon(
              onPressed: onReminders,
              icon: const Icon(Icons.history_outlined),
              label: const Text('Reminder history'),
            ),
          ],
        ),
      ],
    );
  }
}

class _InboxCard extends StatelessWidget {
  const _InboxCard({
    required this.item,
    required this.selected,
    required this.onToggle,
    required this.onOpen,
  });

  final ApprovalInboxItem item;
  final bool selected;
  final ValueChanged<bool> onToggle;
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
                  Checkbox(
                    value: selected,
                    onChanged: (value) => onToggle(value == true),
                  ),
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
              if (item.reminderBeforeHours != null ||
                  item.reminderSentAt != null ||
                  item.escalatedAt != null) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  children: [
                    if (item.reminderBeforeHours != null)
                      _InboxMeta(
                        icon: Icons.tune_outlined,
                        label: 'Reminder ${item.reminderBeforeHours}h before due',
                      ),
                    if (item.reminderSentAt != null)
                      _InboxMeta(
                        icon: Icons.notifications_active_outlined,
                        label: 'Reminder sent',
                      ),
                    if (item.escalatedAt != null)
                      _InboxMeta(
                        icon: Icons.trending_up_outlined,
                        label: 'Escalated (${item.escalationCount})',
                        color: colorScheme.error,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BulkActionBar extends StatelessWidget {
  const _BulkActionBar({
    required this.count,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    required this.onComment,
    required this.onClear,
  });

  final int count;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onComment;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$count selected', style: const TextStyle(fontWeight: FontWeight.w700)),
            OutlinedButton.icon(
              onPressed: busy ? null : onComment,
              icon: const Icon(Icons.comment_outlined),
              label: const Text('Comment all'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : onReject,
              icon: const Icon(Icons.close),
              label: const Text('Reject all'),
            ),
            FilledButton.icon(
              onPressed: busy ? null : onApprove,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: const Text('Approve all'),
            ),
            TextButton(onPressed: busy ? null : onClear, child: const Text('Clear')),
          ],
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
                              if (item.reminderBeforeHours != null)
                                _InboxMeta(
                                  icon: Icons.tune_outlined,
                                  label: 'Reminder ${item.reminderBeforeHours}h before due',
                                ),
                              if (item.escalatedAt != null)
                                _InboxMeta(
                                  icon: Icons.trending_up_outlined,
                                  label: 'Escalated (${item.escalationCount})',
                                  color: Theme.of(context).colorScheme.error,
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          OutlinedButton.icon(
                            onPressed: _submitting ? null : _sendReminder,
                            icon: const Icon(Icons.notifications_active_outlined),
                            label: const Text('Send reminder'),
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

  Future<void> _sendReminder() async {
    final controller = TextEditingController();
    final message = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send approval reminder'),
        content: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Message (optional)',
            hintText: 'Please review this approval step when you can.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (message == null || !mounted) return;
    try {
      await widget.repository.sendReminder(
        stepId: widget.item.id,
        message: message,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Approval reminder sent.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _errorMessage(error));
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
  const _EmptyInbox({required this.onReminders});

  final VoidCallback onReminders;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _InboxHeader(count: 0, onReminders: onReminders),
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
