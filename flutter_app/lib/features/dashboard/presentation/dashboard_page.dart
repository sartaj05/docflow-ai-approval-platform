import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../notifications/data/notification_models.dart';
import '../../notifications/data/notifications_repository.dart';
import '../../reports/data/report_models.dart';
import '../../reports/data/reports_repository.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    this.reportsRepository,
    this.notificationsRepository,
  });

  final ReportsRepository? reportsRepository;
  final NotificationsRepository? notificationsRepository;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late Future<_DashboardMetrics> _metricsFuture;

  @override
  void initState() {
    super.initState();
    _metricsFuture = _loadMetrics();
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
              child: FutureBuilder<_DashboardMetrics>(
                future: _metricsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 360,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _DashboardError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  return _DashboardContent(metrics: snapshot.data);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<_DashboardMetrics> _loadMetrics() async {
    final reportFuture = widget.reportsRepository == null
        ? Future<ReportDashboard?>.value(null)
        : widget.reportsRepository!.fetchSummary();
    final notificationFuture = widget.notificationsRepository == null
        ? Future<NotificationPage?>.value(null)
        : widget.notificationsRepository!.fetchNotifications(status: 'unread');
    final values = await Future.wait<Object?>([reportFuture, notificationFuture]);
    return _DashboardMetrics(
      dashboard: values[0] as ReportDashboard?,
      notifications: values[1] as NotificationPage?,
    );
  }

  Future<void> _refresh() async {
    final future = _loadMetrics();
    setState(() => _metricsFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder displays the error state after refresh completes.
    }
  }

  void _reload() => setState(() => _metricsFuture = _loadMetrics());

  String _errorMessage(Object? error) {
    final message = error?.toString() ?? 'Unable to load dashboard metrics.';
    return message.startsWith('Exception: ')
        ? message.substring('Exception: '.length)
        : message;
  }
}

class _DashboardMetrics {
  const _DashboardMetrics({this.dashboard, this.notifications});

  final ReportDashboard? dashboard;
  final NotificationPage? notifications;
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({required this.metrics});

  final _DashboardMetrics? metrics;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final summary = metrics?.dashboard?.summary;
    final unreadCount = metrics?.notifications?.unreadCount;
    final live = summary != null || unreadCount != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          live ? 'Live workspace overview' : 'Workspace overview',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          live
              ? 'Role-based metrics from your authenticated DocFlow workspace.'
              : 'Flutter client foundation aligned with the existing DocFlow Django API.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  avatar: Icon(
                    live ? Icons.sync : Icons.check_circle,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  label: Text(live ? 'Live data' : 'Flutter setup complete'),
                ),
                Chip(
                  avatar: const Icon(Icons.api, size: 18),
                  label: Text(AppConfig.apiBaseUrl),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 4
                : constraints.maxWidth >= 560
                ? 2
                : 1;
            final pending = summary == null
                ? null
                : summary.submittedCount + summary.inReviewCount;
            return GridView.count(
              crossAxisCount: columns,
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: columns == 1 ? 2.5 : 1.55,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _MetricCard(
                  label: 'Requests',
                  value: summary?.totalRequests.toString() ?? '—',
                  icon: Icons.description_outlined,
                ),
                _MetricCard(
                  label: 'Pending approvals',
                  value: pending?.toString() ?? '—',
                  icon: Icons.pending_actions_outlined,
                ),
                _MetricCard(
                  label: 'Approved',
                  value: summary?.approvedCount.toString() ?? '—',
                  icon: Icons.verified_outlined,
                ),
                _MetricCard(
                  label: 'Unread notifications',
                  value: unreadCount?.toString() ?? '—',
                  icon: Icons.notifications_none_outlined,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        if (live && summary != null) _StatusCard(summary: summary),
        if (!live) const _IntegrationPlan(),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: colorScheme.primaryContainer,
              foregroundColor: colorScheme.onPrimaryContainer,
              child: Icon(icon),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.summary});

  final ReportSummary summary;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Request status mix',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _StatusChip('Draft', summary.draftCount),
                _StatusChip('Submitted', summary.submittedCount),
                _StatusChip('In review', summary.inReviewCount),
                _StatusChip('Approved', summary.approvedCount),
                _StatusChip('Rejected', summary.rejectedCount),
                _StatusChip('Cancelled', summary.cancelledCount),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.label, this.value);

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Chip(label: Text('$label: $value'));
  }
}

class _IntegrationPlan extends StatelessWidget {
  const _IntegrationPlan();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Backend integration plan',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'Sign in to replace these placeholders with role-scoped API metrics.',
            ),
            const SizedBox(height: 16),
            const _PlanRow(
              step: '1',
              title: 'Authentication',
              detail: 'POST auth/token/ and persist the access token securely.',
            ),
            const _PlanRow(
              step: '2',
              title: 'Requests',
              detail: 'Load, filter, create, submit, and cancel approval requests.',
            ),
            const _PlanRow(
              step: '3',
              title: 'Approvals and documents',
              detail: 'Connect inbox actions, attachments, OCR status, and secure downloads.',
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.step, required this.title, required this.detail});

  final String step;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(radius: 14, child: Text(step)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(detail),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardError extends StatelessWidget {
  const _DashboardError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(Icons.cloud_off_outlined, size: 42),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
