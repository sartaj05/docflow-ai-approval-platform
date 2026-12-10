import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/audit_models.dart';
import '../data/audit_repository.dart';

class AuditPage extends StatefulWidget {
  const AuditPage({super.key, required this.repository});

  final AuditRepository repository;

  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> {
  static const _actions = [
    'CREATED',
    'UPDATED',
    'DELETED',
    'SUBMITTED',
    'CANCELLED',
    'APPROVED',
    'REJECTED',
    'COMMENTED',
    'UPLOADED',
    'DOWNLOADED',
    'LOGIN',
    'LOGOUT',
    'AI_PROCESSED',
    'PDF_GENERATED',
    'STATUS_CHANGED',
    'EXPORTED',
    'PRINTED',
  ];

  late Future<AuditLogPage> _logsFuture;
  String? _action;
  DateTime? _dateFrom;
  DateTime? _dateTo;
  AuditChainStatus? _chainStatus;
  bool _loadingMore = false;
  bool _verifying = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _logsFuture = _loadLogs();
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
              constraints: const BoxConstraints(maxWidth: 1200),
              child: FutureBuilder<AuditLogPage>(
                future: _logsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 360,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _AuditError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final page = snapshot.data;
                  if (page == null) return const _EmptyAudit();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _AuditHeader(
                        verifying: _verifying,
                        exporting: _exporting,
                        onRefresh: _reload,
                        onVerify: _verifyChain,
                        onExport: _export,
                      ),
                      const SizedBox(height: 20),
                      _AuditFilters(
                        action: _action,
                        dateFrom: _dateFrom,
                        dateTo: _dateTo,
                        actions: _actions,
                        onActionChanged: (value) =>
                            setState(() => _action = value),
                        onDateFromChanged: (value) =>
                            setState(() => _dateFrom = value),
                        onDateToChanged: (value) =>
                            setState(() => _dateTo = value),
                        onApply: _reload,
                        onClear: _clearFilters,
                      ),
                      if (_chainStatus != null) ...[
                        const SizedBox(height: 16),
                        _ChainStatusCard(status: _chainStatus!),
                      ],
                      const SizedBox(height: 16),
                      _AuditSummary(page: page),
                      const SizedBox(height: 12),
                      if (page.results.isEmpty)
                        const _EmptyAudit(
                          message: 'No audit events match these filters.',
                        )
                      else
                        for (final entry in page.results)
                          _AuditEntryCard(entry: entry),
                      if (page.hasNext) ...[
                        const SizedBox(height: 8),
                        Center(
                          child: OutlinedButton.icon(
                            onPressed: _loadingMore
                                ? null
                                : () => _loadMore(page),
                            icon: _loadingMore
                                ? const SizedBox.square(
                                    dimension: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.expand_more),
                            label: const Text('Load more'),
                          ),
                        ),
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

  Future<AuditLogPage> _loadLogs() {
    return widget.repository.fetchLogs(
      action: _action,
      dateFrom: _dateFrom == null ? null : _apiDate(_dateFrom!),
      dateTo: _dateTo == null ? null : _apiDate(_dateTo!),
    );
  }

  Future<void> _refresh() async {
    final future = _loadLogs();
    setState(() => _logsFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the error after refresh completes.
    }
  }

  void _reload() {
    setState(() => _logsFuture = _loadLogs());
  }

  void _clearFilters() {
    setState(() {
      _action = null;
      _dateFrom = null;
      _dateTo = null;
      _logsFuture = _loadLogs();
    });
  }

  Future<void> _loadMore(AuditLogPage current) async {
    setState(() => _loadingMore = true);
    try {
      final next = await widget.repository.fetchLogs(
        page: current.nextPage,
        action: _action,
        dateFrom: _dateFrom == null ? null : _apiDate(_dateFrom!),
        dateTo: _dateTo == null ? null : _apiDate(_dateTo!),
      );
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _logsFuture = Future.value(current.append(next));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      _showError(error);
    }
  }

  Future<void> _verifyChain() async {
    setState(() => _verifying = true);
    try {
      final status = await widget.repository.verifyChain();
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _chainStatus = status;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _verifying = false);
      _showError(error);
    }
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final savedPath = await widget.repository.saveCsv();
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedPath == null
                ? 'Audit export prepared.'
                : 'Saved audit-logs.csv.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _exporting = false);
      _showError(error);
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
}

class _AuditHeader extends StatelessWidget {
  const _AuditHeader({
    required this.verifying,
    required this.exporting,
    required this.onRefresh,
    required this.onVerify,
    required this.onExport,
  });

  final bool verifying;
  final bool exporting;
  final VoidCallback onRefresh;
  final VoidCallback onVerify;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        IconButton.filledTonal(
          onPressed: onRefresh,
          tooltip: 'Refresh audit logs',
          icon: const Icon(Icons.refresh),
        ),
        OutlinedButton.icon(
          onPressed: verifying ? null : onVerify,
          icon: verifying
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.verified_outlined),
          label: const Text('Verify chain'),
        ),
        FilledButton.tonalIcon(
          onPressed: exporting ? null : onExport,
          icon: exporting
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_outlined),
          label: const Text('Export CSV'),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Audit logs',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Review organization activity and verify the tamper-evident event chain.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
        if (constraints.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 16), actions],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: title),
            actions,
          ],
        );
      },
    );
  }
}

class _AuditFilters extends StatelessWidget {
  const _AuditFilters({
    required this.action,
    required this.dateFrom,
    required this.dateTo,
    required this.actions,
    required this.onActionChanged,
    required this.onDateFromChanged,
    required this.onDateToChanged,
    required this.onApply,
    required this.onClear,
  });

  final String? action;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final List<String> actions;
  final ValueChanged<String?> onActionChanged;
  final ValueChanged<DateTime?> onDateFromChanged;
  final ValueChanged<DateTime?> onDateToChanged;
  final VoidCallback onApply;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Filters',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String?>(
                    initialValue: action,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Action'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('All actions'),
                      ),
                      for (final value in actions)
                        DropdownMenuItem<String?>(
                          value: value,
                          child: Text(_humanize(value)),
                        ),
                    ],
                    onChanged: onActionChanged,
                  ),
                ),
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
                  onPressed: onApply,
                  icon: const Icon(Icons.filter_alt_outlined),
                  label: const Text('Apply'),
                ),
                OutlinedButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.clear),
                  label: const Text('Clear'),
                ),
              ],
            ),
          ],
        ),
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

class _AuditSummary extends StatelessWidget {
  const _AuditSummary({required this.page});

  final AuditLogPage page;

  @override
  Widget build(BuildContext context) {
    return Text(
      '${page.count} total event${page.count == 1 ? '' : 's'} · showing ${page.results.length}',
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _AuditEntryCard extends StatelessWidget {
  const _AuditEntryCard({required this.entry});

  final AuditLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.secondaryContainer,
          child: Icon(
            _iconForAction(entry.action),
            color: theme.colorScheme.onSecondaryContainer,
          ),
        ),
        title: Text(_humanize(entry.action)),
        subtitle: Text(
          '${entry.modelName}${entry.objectId.isEmpty ? '' : ' #${entry.objectId}'} · ${entry.actor ?? 'System'}\n${_formatDate(context, entry.createdAt)}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Align(alignment: Alignment.centerLeft, child: Text(entry.message)),
          const SizedBox(height: 12),
          _HashRow(label: 'Event hash', value: entry.eventHash),
          _HashRow(label: 'Previous hash', value: entry.previousHash),
        ],
      ),
    );
  }
}

class _HashRow extends StatelessWidget {
  const _HashRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label, style: Theme.of(context).textTheme.labelMedium),
          ),
          Expanded(
            child: SelectableText(
              value.isEmpty ? '—' : value,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChainStatusCard extends StatelessWidget {
  const _ChainStatusCard({required this.status});

  final AuditChainStatus status;

  @override
  Widget build(BuildContext context) {
    final color = status.valid
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.error;
    return Card(
      color: color.withValues(alpha: 0.08),
      child: ListTile(
        leading: Icon(
          status.valid ? Icons.verified : Icons.warning_amber_rounded,
          color: color,
        ),
        title: Text(
          status.valid ? 'Audit chain is valid' : 'Audit chain needs attention',
        ),
        subtitle: Text(
          status.valid
              ? '${status.checked} event${status.checked == 1 ? '' : 's'} checked with ${status.algorithm.toUpperCase()}.'
              : 'Broken event #${status.brokenAuditLogId ?? 'unknown'} was reported by the server.',
        ),
      ),
    );
  }
}

class _AuditError extends StatelessWidget {
  const _AuditError({required this.message, required this.onRetry});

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
              const Icon(Icons.error_outline, size: 40),
              const SizedBox(height: 12),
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
      ),
    );
  }
}

class _EmptyAudit extends StatelessWidget {
  const _EmptyAudit({this.message = 'Audit activity will appear here.'});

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

IconData _iconForAction(String action) {
  return switch (action) {
    'CREATED' || 'UPLOADED' => Icons.add_circle_outline,
    'UPDATED' || 'STATUS_CHANGED' => Icons.edit_outlined,
    'DELETED' => Icons.delete_outline,
    'APPROVED' => Icons.check_circle_outline,
    'REJECTED' || 'CANCELLED' => Icons.cancel_outlined,
    'DOWNLOADED' || 'EXPORTED' || 'PRINTED' => Icons.download_outlined,
    'LOGIN' => Icons.login,
    'LOGOUT' => Icons.logout,
    'AI_PROCESSED' => Icons.auto_awesome_outlined,
    'PDF_GENERATED' => Icons.picture_as_pdf_outlined,
    _ => Icons.history,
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

String _apiDate(DateTime value) {
  final local = value.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  return '${local.year}-$month-$day';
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
