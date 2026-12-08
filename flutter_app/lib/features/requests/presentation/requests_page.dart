import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/request_models.dart';
import '../data/requests_repository.dart';

class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key, required this.repository});

  final RequestsRepository repository;

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage> {
  late Future<RequestPage> _requestsFuture;

  @override
  void initState() {
    super.initState();
    _requestsFuture = widget.repository.fetchRequests();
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
              child: _RequestsContent(
                future: _requestsFuture,
                onRetry: _setRequestsFuture,
                onOpen: _openDetail,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh() async {
    final future = widget.repository.fetchRequests();
    setState(() => _requestsFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the request error state after the refresh ends.
    }
  }

  void _setRequestsFuture() {
    setState(() => _requestsFuture = widget.repository.fetchRequests());
  }

  Future<void> _openDetail(ApprovalRequestSummary request) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RequestDetailPage(
          repository: widget.repository,
          requestId: request.id,
          requestNumber: request.requestNumber,
        ),
      ),
    );
  }
}

class _RequestsContent extends StatelessWidget {
  const _RequestsContent({
    required this.future,
    required this.onRetry,
    required this.onOpen,
  });

  final Future<RequestPage> future;
  final VoidCallback onRetry;
  final ValueChanged<ApprovalRequestSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<RequestPage>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const SizedBox(
            height: 320,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError && !snapshot.hasData) {
          return _RequestError(
            message: _errorMessage(snapshot.error),
            onRetry: onRetry,
          );
        }

        final page = snapshot.data;
        if (page == null || page.results.isEmpty) {
          return const _EmptyRequests();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _RequestsHeader(count: page.count),
            const SizedBox(height: 20),
            for (final request in page.results) ...[
              _RequestCard(request: request, onTap: () => onOpen(request)),
              const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }
}

class _RequestsHeader extends StatelessWidget {
  const _RequestsHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Requests',
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Approval requests visible in your organization workspace.',
          style: Theme.of(
            context,
          ).textTheme.bodyLarge?.copyWith(color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        Chip(
          avatar: const Icon(Icons.description_outlined, size: 18),
          label: Text('$count total ${count == 1 ? 'request' : 'requests'}'),
        ),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.onTap});

  final ApprovalRequestSummary request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
                          request.requestNumber,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          request.title,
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
                  _RequestChip(
                    label: _humanize(request.status),
                    color: _statusColor(context, request.status),
                  ),
                  _RequestChip(
                    label: _humanize(request.priority),
                    color: _priorityColor(context, request.priority),
                  ),
                  if (request.riskLevel != null)
                    _RequestChip(
                      label: 'Risk: ${_humanize(request.riskLevel!)}',
                      color: _riskColor(context, request.riskLevel!),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _RequestMeta(
                    icon: Icons.category_outlined,
                    label: _humanize(request.category),
                  ),
                  if (request.departmentName != null)
                    _RequestMeta(
                      icon: Icons.business_outlined,
                      label: request.departmentName!,
                    ),
                  _RequestMeta(
                    icon: Icons.calendar_today_outlined,
                    label: 'Created ${_formatDate(context, request.createdAt)}',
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

class RequestDetailPage extends StatefulWidget {
  const RequestDetailPage({
    super.key,
    required this.repository,
    required this.requestId,
    this.requestNumber,
  });

  final RequestsRepository repository;
  final int requestId;
  final String? requestNumber;

  @override
  State<RequestDetailPage> createState() => _RequestDetailPageState();
}

class _RequestDetailPageState extends State<RequestDetailPage> {
  late Future<ApprovalRequestDetail> _requestFuture;

  @override
  void initState() {
    super.initState();
    _requestFuture = widget.repository.fetchRequest(widget.requestId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.requestNumber ?? 'Request details')),
      body: FutureBuilder<ApprovalRequestDetail>(
        future: _requestFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return _RequestError(
              message: _errorMessage(snapshot.error),
              onRetry: () => setState(
                () => _requestFuture = widget.repository.fetchRequest(
                  widget.requestId,
                ),
              ),
            );
          }
          final request = snapshot.data;
          if (request == null) {
            return const Center(child: Text('Request was not found.'));
          }
          return _RequestDetailContent(request: request);
        },
      ),
    );
  }
}

class _RequestDetailContent extends StatelessWidget {
  const _RequestDetailContent({required this.request});

  final ApprovalRequestDetail request;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailSummaryCard(request: request),
                const SizedBox(height: 16),
                _DetailSection(
                  title: 'Description',
                  icon: Icons.notes_outlined,
                  child: Text(
                    request.description.isEmpty
                        ? 'No description provided.'
                        : request.description,
                  ),
                ),
                if (request.riskNotes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _DetailSection(
                    title: 'Risk notes',
                    icon: Icons.warning_amber_outlined,
                    child: Text(request.riskNotes),
                  ),
                ],
                if (request.aiSummary.isNotEmpty ||
                    request.aiCategory.isNotEmpty ||
                    request.aiExtractedData.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _AiSection(request: request),
                ],
                const SizedBox(height: 16),
                _DetailSection(
                  title: 'Request metadata',
                  icon: Icons.info_outline,
                  child: Column(
                    children: [
                      _DetailRow(
                        label: 'Created',
                        value: _formatDateTime(context, request.createdAt),
                      ),
                      _DetailRow(
                        label: 'Updated',
                        value: _formatDateTime(context, request.updatedAt),
                      ),
                      _DetailRow(
                        label: 'Submitted',
                        value: _formatDateTime(context, request.submittedAt),
                      ),
                      _DetailRow(
                        label: 'Workflow',
                        value: request.workflowName ?? 'Not assigned',
                      ),
                      _DetailRow(
                        label: 'Workflow version',
                        value: request.workflowVersion == 0
                            ? 'Not versioned'
                            : '${request.workflowVersion}',
                      ),
                      _DetailRow(
                        label: 'Current step',
                        value: '${request.currentStep}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DetailSummaryCard extends StatelessWidget {
  const _DetailSummaryCard({required this.request});

  final ApprovalRequestDetail request;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              request.requestNumber,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              request.title,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _RequestChip(
                  label: _humanize(request.status),
                  color: _statusColor(context, request.status),
                ),
                _RequestChip(
                  label: _humanize(request.priority),
                  color: _priorityColor(context, request.priority),
                ),
                if (request.riskLevel != null)
                  _RequestChip(
                    label: 'Risk: ${_humanize(request.riskLevel!)}',
                    color: _riskColor(context, request.riskLevel!),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AiSection extends StatelessWidget {
  const _AiSection({required this.request});

  final ApprovalRequestDetail request;

  @override
  Widget build(BuildContext context) {
    return _DetailSection(
      title: 'AI analysis',
      icon: Icons.auto_awesome_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (request.aiCategory.isNotEmpty)
            _DetailRow(label: 'Category', value: request.aiCategory),
          if (request.aiSummary.isNotEmpty) ...[
            if (request.aiCategory.isNotEmpty) const Divider(height: 20),
            Text(request.aiSummary),
          ],
          if (request.aiExtractedData.isNotEmpty) ...[
            if (request.aiSummary.isNotEmpty) const Divider(height: 20),
            for (final entry in request.aiExtractedData.entries)
              _DetailRow(label: entry.key, value: '${entry.value}'),
          ],
        ],
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 145,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value.isEmpty ? '—' : value)),
        ],
      ),
    );
  }
}

class _RequestChip extends StatelessWidget {
  const _RequestChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label),
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide(color: color.withValues(alpha: 0.24)),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w700),
    );
  }
}

class _RequestMeta extends StatelessWidget {
  const _RequestMeta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _RequestsHeader(count: 0),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No requests found',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Requests created in your workspace will appear here.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RequestError extends StatelessWidget {
  const _RequestError({required this.message, required this.onRetry});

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
              'Could not load requests',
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

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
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
  if (value == null) return 'unknown date';
  return MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
}

String _formatDateTime(BuildContext context, DateTime? value) {
  if (value == null) return 'Not available';
  final local = value.toLocal();
  final date = MaterialLocalizations.of(context).formatMediumDate(local);
  final time = MaterialLocalizations.of(
    context,
  ).formatTimeOfDay(TimeOfDay.fromDateTime(local));
  return '$date, $time';
}

Color _statusColor(BuildContext context, String status) {
  final colors = Theme.of(context).colorScheme;
  return switch (status) {
    'APPROVED' => Colors.green.shade700,
    'REJECTED' || 'CANCELLED' => colors.error,
    'IN_REVIEW' || 'SUBMITTED' => colors.primary,
    _ => colors.onSurfaceVariant,
  };
}

Color _priorityColor(BuildContext context, String priority) {
  final colors = Theme.of(context).colorScheme;
  return switch (priority) {
    'URGENT' => colors.error,
    'HIGH' => Colors.deepOrange.shade700,
    'LOW' => colors.onSurfaceVariant,
    _ => colors.primary,
  };
}

Color _riskColor(BuildContext context, String risk) {
  final colors = Theme.of(context).colorScheme;
  return switch (risk) {
    'HIGH' => colors.error,
    'MEDIUM' => Colors.deepOrange.shade700,
    _ => Colors.green.shade700,
  };
}
