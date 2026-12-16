import 'package:flutter/material.dart';

import '../data/report_models.dart';
import '../data/reports_repository.dart';

class ScheduledReportsDialog extends StatefulWidget {
  const ScheduledReportsDialog({super.key, required this.repository});

  final ReportsRepository repository;

  @override
  State<ScheduledReportsDialog> createState() => _ScheduledReportsDialogState();
}

class _ScheduledReportsDialogState extends State<ScheduledReportsDialog> {
  late Future<List<ScheduledReport>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.fetchScheduledReports();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Scheduled reports'),
      content: SizedBox(
        width: 820,
        height: 560,
        child: FutureBuilder<List<ScheduledReport>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError && !snapshot.hasData) {
              return Center(child: Text('${snapshot.error}'));
            }
            final schedules = snapshot.data ?? const <ScheduledReport>[];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _showDownloadHistory,
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Download history'),
                      ),
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _openForm(),
                        icon: const Icon(Icons.add),
                        label: const Text('New schedule'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: schedules.isEmpty
                      ? const Center(child: Text('No scheduled reports configured.'))
                      : ListView.separated(
                          itemCount: schedules.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (context, index) => _ScheduleTile(
                            schedule: schedules[index],
                            busy: _busy,
                            onEdit: () => _openForm(schedules[index]),
                            onHistory: () => _showExecutionHistory(schedules[index]),
                            onToggle: () => _toggle(schedules[index]),
                            onDelete: () => _delete(schedules[index]),
                          ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Future<void> _showExecutionHistory(ScheduledReport schedule) {
    return showDialog<void>(
      context: context,
      builder: (_) => _ExecutionHistoryDialog(
        repository: widget.repository,
        schedule: schedule,
      ),
    );
  }

  Future<void> _showDownloadHistory() {
    return showDialog<void>(
      context: context,
      builder: (_) => _DownloadHistoryDialog(repository: widget.repository),
    );
  }

  Future<void> _openForm([ScheduledReport? existing]) async {
    final draft = await showDialog<_ScheduledReportDraft>(
      context: context,
      builder: (_) => _ScheduledReportFormDialog(existing: existing),
    );
    if (draft == null) return;
    setState(() => _busy = true);
    try {
      if (existing == null) {
        await widget.repository.createScheduledReport(
          name: draft.name,
          reportType: draft.reportType,
          frequency: draft.frequency,
          recipientEmails: draft.recipientEmails,
        );
      } else {
        await widget.repository.updateScheduledReport(
          scheduleId: existing.id,
          name: draft.name,
          reportType: draft.reportType,
          frequency: draft.frequency,
          recipientEmails: draft.recipientEmails,
        );
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _future = widget.repository.fetchScheduledReports();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _message('$error', error: true);
    }
  }

  Future<void> _toggle(ScheduledReport schedule) async {
    await _runBusy(() => widget.repository.updateScheduledReport(
          scheduleId: schedule.id,
          isActive: !schedule.isActive,
        ));
  }

  Future<void> _delete(ScheduledReport schedule) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete schedule?'),
        content: Text('Remove “${schedule.name}” and stop future deliveries?'),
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
    await _runBusy(() => widget.repository.deleteScheduledReport(schedule.id));
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _future = widget.repository.fetchScheduledReports();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _message('$error', error: true);
    }
  }

  void _message(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }
}

class _ScheduleTile extends StatelessWidget {
  const _ScheduleTile({
    required this.schedule,
    required this.busy,
    required this.onEdit,
    required this.onHistory,
    required this.onToggle,
    required this.onDelete,
  });

  final ScheduledReport schedule;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onHistory;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final status = schedule.lastStatus.isEmpty ? 'Not run yet' : schedule.lastStatus;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        schedule.isActive ? Icons.schedule_outlined : Icons.pause_circle_outline,
      ),
      title: Text(schedule.name),
      subtitle: Text(
        '${schedule.reportType} · ${schedule.frequency} · ${schedule.isActive ? 'Active' : 'Paused'}\n'
        'Next: ${_formatDate(schedule.nextRunAt)} · Last execution: $status${schedule.lastError.isEmpty ? '' : '\n${schedule.lastError}'}',
      ),
      isThreeLine: true,
      trailing: Wrap(
        spacing: 2,
        children: [
          IconButton(
            tooltip: 'Edit schedule',
            onPressed: busy ? null : onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Execution history',
            onPressed: busy ? null : onHistory,
            icon: const Icon(Icons.history_outlined),
          ),
          IconButton(
            tooltip: schedule.isActive ? 'Pause schedule' : 'Resume schedule',
            onPressed: busy ? null : onToggle,
            icon: Icon(schedule.isActive ? Icons.pause : Icons.play_arrow),
          ),
          IconButton(
            tooltip: 'Delete schedule',
            onPressed: busy ? null : onDelete,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }
}

class _ExecutionHistoryDialog extends StatelessWidget {
  const _ExecutionHistoryDialog({required this.repository, required this.schedule});

  final ReportsRepository repository;
  final ScheduledReport schedule;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${schedule.name} execution history'),
      content: SizedBox(
        width: 720,
        height: 420,
        child: FutureBuilder<List<ScheduledReportExecution>>(
          future: repository.fetchScheduledReportExecutions(schedule.id),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) return Text('${snapshot.error}');
            final rows = snapshot.data ?? const <ScheduledReportExecution>[];
            if (rows.isEmpty) return const Center(child: Text('No executions recorded yet.'));
            return ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (_, index) {
                final row = rows[index];
                final error = row.errorMessage.isEmpty ? '' : '\n${row.errorMessage}';
                return ListTile(
                  leading: Icon(row.status == 'SENT' ? Icons.check_circle_outline : Icons.error_outline),
                  title: Text('${row.status} · ${row.filename.isEmpty ? 'No file' : row.filename}'),
                  subtitle: Text('${_formatDateTime(row.startedAt)} · ${row.recipientCount} recipients$error'),
                );
              },
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}

class _DownloadHistoryDialog extends StatelessWidget {
  const _DownloadHistoryDialog({required this.repository});

  final ReportsRepository repository;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Report download history'),
      content: SizedBox(
        width: 720,
        height: 420,
        child: FutureBuilder<List<ReportDownloadLog>>(
          future: repository.fetchReportDownloadHistory(),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) return Text('${snapshot.error}');
            final rows = snapshot.data ?? const <ReportDownloadLog>[];
            if (rows.isEmpty) return const Center(child: Text('No report downloads recorded yet.'));
            return ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (_, index) {
                final row = rows[index];
                return ListTile(
                  leading: const Icon(Icons.file_download_outlined),
                  title: Text(row.filename),
                  subtitle: Text('${row.reportType} · ${_formatDateTime(row.downloadedAt)}'),
                );
              },
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}

class _ScheduledReportDraft {
  const _ScheduledReportDraft({
    required this.name,
    required this.reportType,
    required this.frequency,
    required this.recipientEmails,
  });

  final String name;
  final String reportType;
  final String frequency;
  final List<String> recipientEmails;
}

class _ScheduledReportFormDialog extends StatefulWidget {
  const _ScheduledReportFormDialog({this.existing});

  final ScheduledReport? existing;

  @override
  State<_ScheduledReportFormDialog> createState() => _ScheduledReportFormDialogState();
}

class _ScheduledReportFormDialogState extends State<_ScheduledReportFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailsController;
  late String _reportType;
  late String _frequency;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _emailsController = TextEditingController(
      text: existing?.recipientEmails.join(', ') ?? '',
    );
    _reportType = existing?.reportType ?? 'REQUESTS';
    _frequency = existing?.frequency ?? 'WEEKLY';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'New scheduled report' : 'Edit scheduled report'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _reportType,
              decoration: const InputDecoration(labelText: 'Report'),
              items: const [
                DropdownMenuItem(value: 'REQUESTS', child: Text('Approval requests')),
                DropdownMenuItem(value: 'ANALYTICS', child: Text('Approval analytics')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _reportType = value);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _frequency,
              decoration: const InputDecoration(labelText: 'Frequency'),
              items: const [
                DropdownMenuItem(value: 'DAILY', child: Text('Daily')),
                DropdownMenuItem(value: 'WEEKLY', child: Text('Weekly')),
                DropdownMenuItem(value: 'MONTHLY', child: Text('Monthly')),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _frequency = value);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _emailsController,
              decoration: const InputDecoration(
                labelText: 'Recipient emails',
                hintText: 'finance@example.com, ops@example.com',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final emails = _emailsController.text
                .split(',')
                .map((email) => email.trim())
                .where((email) => email.isNotEmpty)
                .toList(growable: false);
            if (_nameController.text.trim().isEmpty || emails.isEmpty) return;
            Navigator.pop(
              context,
              _ScheduledReportDraft(
                name: _nameController.text.trim(),
                reportType: _reportType,
                frequency: _frequency,
                recipientEmails: emails,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

String _formatDate(DateTime? value) {
  if (value == null) return 'Not scheduled';
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}

String _formatDateTime(DateTime? value) {
  if (value == null) return 'Unknown time';
  final local = value.toLocal();
  return '${_formatDate(local)} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}
