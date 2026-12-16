import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/report_models.dart';
import '../data/reports_repository.dart';
import 'scheduled_reports_dialog.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.repository});

  final ReportsRepository repository;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  static const _statuses = [
    'DRAFT',
    'SUBMITTED',
    'IN_REVIEW',
    'APPROVED',
    'REJECTED',
    'CANCELLED',
  ];
  static const _categories = [
    'PURCHASE',
    'LEAVE',
    'VENDOR_PAYMENT',
    'CONTRACT',
    'HR_DOCUMENT',
    'STUDENT_INSTITUTE_REQUEST',
    'MEDICAL',
    'TENDER',
    'GENERAL',
  ];
  static const _priorities = ['LOW', 'MEDIUM', 'HIGH', 'URGENT'];
  static const _riskLevels = ['HIGH', 'MEDIUM', 'LOW'];

  late Future<ReportDashboard> _dashboardFuture;
  final _queryController = TextEditingController();
  String? _status;
  String? _category;
  String? _priority;
  String? _riskLevel;
  DateTime? _dateFrom;
  DateTime? _dateTo;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _dashboardFuture = _loadDashboard();
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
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
              child: FutureBuilder<ReportDashboard>(
                future: _dashboardFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 360,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _ReportError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final dashboard = snapshot.data;
                  if (dashboard == null) return const _EmptyReport();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ReportsHeader(
                        exporting: _exporting,
                        onRefresh: _reload,
                        onExport: _export,
                        onOpenSchedules: _openSchedules,
                      ),
                      const SizedBox(height: 20),
                      _ReportFilters(
                        queryController: _queryController,
                        status: _status,
                        category: _category,
                        priority: _priority,
                        riskLevel: _riskLevel,
                        dateFrom: _dateFrom,
                        dateTo: _dateTo,
                        statuses: _statuses,
                        categories: _categories,
                        priorities: _priorities,
                        riskLevels: _riskLevels,
                        onStatusChanged: (value) =>
                            setState(() => _status = value),
                        onCategoryChanged: (value) =>
                            setState(() => _category = value),
                        onPriorityChanged: (value) =>
                            setState(() => _priority = value),
                        onRiskChanged: (value) =>
                            setState(() => _riskLevel = value),
                        onDateFromChanged: (value) =>
                            setState(() => _dateFrom = value),
                        onDateToChanged: (value) =>
                            setState(() => _dateTo = value),
                        onApply: _applyFilters,
                        onClear: _clearFilters,
                      ),
                      const SizedBox(height: 20),
                      _SummarySection(summary: dashboard.summary),
                      const SizedBox(height: 16),
                      _PerformanceSection(
                        turnaround: dashboard.turnaround,
                        sla: dashboard.sla,
                      ),
                      const SizedBox(height: 16),
                      _DepartmentSection(departments: dashboard.departments),
                      const SizedBox(height: 16),
                      _RiskSection(
                        riskLevels: dashboard.riskLevels,
                        trends: dashboard.riskTrends,
                      ),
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

  Map<String, String> get _filters {
    final filters = <String, String>{};
    _addFilter(filters, 'q', _queryController.text);
    _addFilter(filters, 'status', _status);
    _addFilter(filters, 'category', _category);
    _addFilter(filters, 'priority', _priority);
    _addFilter(filters, 'risk_level', _riskLevel);
    if (_dateFrom != null) filters['date_from'] = _apiDate(_dateFrom!);
    if (_dateTo != null) filters['date_to'] = _apiDate(_dateTo!);
    return filters;
  }

  Future<ReportDashboard> _loadDashboard() {
    return widget.repository.fetchSummary(filters: _filters);
  }

  Future<void> _refresh() async {
    final future = _loadDashboard();
    setState(() => _dashboardFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder displays the API error after refresh completes.
    }
  }

  void _reload() {
    setState(() => _dashboardFuture = _loadDashboard());
  }

  void _applyFilters() {
    setState(() => _dashboardFuture = _loadDashboard());
  }

  void _clearFilters() {
    setState(() {
      _queryController.clear();
      _status = null;
      _category = null;
      _priority = null;
      _riskLevel = null;
      _dateFrom = null;
      _dateTo = null;
      _dashboardFuture = _loadDashboard();
    });
  }

  Future<void> _export(ReportExport report) async {
    setState(() => _exporting = true);
    try {
      final savedPath = await widget.repository.saveCsv(
        report: report,
        filters: _filters,
      );
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            savedPath == null
                ? '${_humanize(report.name)} export prepared.'
                : 'Saved ${report.fileName}.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _openSchedules() async {
    await showDialog<void>(
      context: context,
      builder: (_) => ScheduledReportsDialog(repository: widget.repository),
    );
  }
}

class _ReportsHeader extends StatelessWidget {
  const _ReportsHeader({
    required this.exporting,
    required this.onRefresh,
    required this.onExport,
    required this.onOpenSchedules,
  });

  final bool exporting;
  final VoidCallback onRefresh;
  final ValueChanged<ReportExport> onExport;
  final VoidCallback onOpenSchedules;

  @override
  Widget build(BuildContext context) {
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        IconButton.filledTonal(
          onPressed: exporting ? null : onRefresh,
          tooltip: 'Refresh dashboard',
          icon: const Icon(Icons.refresh),
        ),
        OutlinedButton.icon(
          onPressed: onOpenSchedules,
          icon: const Icon(Icons.schedule_send_outlined),
          label: const Text('Schedules'),
        ),
        PopupMenuButton<ReportExport>(
          enabled: !exporting,
          onSelected: onExport,
          itemBuilder: (context) => [
            for (final report in ReportExport.values)
              PopupMenuItem(
                value: report,
                child: Text('${_humanize(report.name)} CSV'),
              ),
          ],
          child: OutlinedButton.icon(
            onPressed: null,
            icon: exporting
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
            label: const Text('Export'),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Reports dashboard',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Track approval turnaround, department performance, SLA breaches, and risk trends.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
        if (constraints.maxWidth < 640) {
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

class _ReportFilters extends StatelessWidget {
  const _ReportFilters({
    required this.queryController,
    required this.status,
    required this.category,
    required this.priority,
    required this.riskLevel,
    required this.dateFrom,
    required this.dateTo,
    required this.statuses,
    required this.categories,
    required this.priorities,
    required this.riskLevels,
    required this.onStatusChanged,
    required this.onCategoryChanged,
    required this.onPriorityChanged,
    required this.onRiskChanged,
    required this.onDateFromChanged,
    required this.onDateToChanged,
    required this.onApply,
    required this.onClear,
  });

  final TextEditingController queryController;
  final String? status;
  final String? category;
  final String? priority;
  final String? riskLevel;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final List<String> statuses;
  final List<String> categories;
  final List<String> priorities;
  final List<String> riskLevels;
  final ValueChanged<String?> onStatusChanged;
  final ValueChanged<String?> onCategoryChanged;
  final ValueChanged<String?> onPriorityChanged;
  final ValueChanged<String?> onRiskChanged;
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
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final fields = [
                  SizedBox(
                    width: constraints.maxWidth < 600
                        ? constraints.maxWidth
                        : 260,
                    child: TextField(
                      controller: queryController,
                      decoration: const InputDecoration(
                        labelText: 'Search',
                        hintText: 'Title, request number, department',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onSubmitted: (_) => onApply(),
                    ),
                  ),
                  _ReportDropdown(
                    label: 'Status',
                    value: status,
                    values: statuses,
                    onChanged: onStatusChanged,
                  ),
                  _ReportDropdown(
                    label: 'Category',
                    value: category,
                    values: categories,
                    onChanged: onCategoryChanged,
                  ),
                  _ReportDropdown(
                    label: 'Priority',
                    value: priority,
                    values: priorities,
                    onChanged: onPriorityChanged,
                  ),
                  _ReportDropdown(
                    label: 'Risk',
                    value: riskLevel,
                    values: riskLevels,
                    onChanged: onRiskChanged,
                  ),
                ];
                return Wrap(spacing: 12, runSpacing: 12, children: fields);
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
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
                  label: const Text('Apply filters'),
                ),
                OutlinedButton(onPressed: onClear, child: const Text('Clear')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportDropdown extends StatelessWidget {
  const _ReportDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> values;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('All')),
          for (final item in values)
            DropdownMenuItem<String?>(
              value: item,
              child: Text(_humanize(item)),
            ),
        ],
        onChanged: onChanged,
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

class _SummarySection extends StatelessWidget {
  const _SummarySection({required this.summary});

  final ReportSummary summary;

  @override
  Widget build(BuildContext context) {
    return _ReportCard(
      title: 'Request summary',
      icon: Icons.assessment_outlined,
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _MetricTile(label: 'Total requests', value: summary.totalRequests),
          _MetricTile(label: 'In review', value: summary.inReviewCount),
          _MetricTile(label: 'Approved', value: summary.approvedCount),
          _MetricTile(label: 'Rejected', value: summary.rejectedCount),
          _MetricTile(label: 'High risk', value: summary.highRiskCount),
          _MetricTile(label: 'Pending risk', value: summary.pendingRiskCount),
        ],
      ),
    );
  }
}

class _PerformanceSection extends StatelessWidget {
  const _PerformanceSection({required this.turnaround, required this.sla});

  final TurnaroundAnalytics turnaround;
  final SlaAnalytics sla;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final turnaroundCard = _ReportCard(
          title: 'Approval turnaround',
          icon: Icons.timelapse_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MetricLine(
                label: 'Completed requests',
                value: '${turnaround.completedCount}',
              ),
              _MetricLine(
                label: 'Average',
                value: '${turnaround.averageHours.toStringAsFixed(2)} hours',
              ),
              _MetricLine(
                label: 'Median',
                value: '${turnaround.medianHours.toStringAsFixed(2)} hours',
              ),
              _MetricLine(
                label: 'Approved / rejected',
                value:
                    '${turnaround.approvedCount} / ${turnaround.rejectedCount}',
              ),
            ],
          ),
        );
        final slaCard = _ReportCard(
          title: 'SLA performance',
          icon: Icons.alarm_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MetricLine(label: 'Total steps', value: '${sla.totalSteps}'),
              _MetricLine(label: 'SLA breaches', value: '${sla.breachedSteps}'),
              _MetricLine(
                label: 'Breach rate',
                value: '${sla.breachRate.toStringAsFixed(2)}%',
              ),
              _MetricLine(
                label: 'Pending / escalated',
                value: '${sla.pendingBreaches} / ${sla.escalatedSteps}',
              ),
            ],
          ),
        );
        if (constraints.maxWidth < 720) {
          return Column(
            children: [turnaroundCard, const SizedBox(height: 16), slaCard],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: turnaroundCard),
            const SizedBox(width: 16),
            Expanded(child: slaCard),
          ],
        );
      },
    );
  }
}

class _DepartmentSection extends StatelessWidget {
  const _DepartmentSection({required this.departments});

  final List<DepartmentReport> departments;

  @override
  Widget build(BuildContext context) {
    return _ReportCard(
      title: 'Department performance',
      icon: Icons.groups_outlined,
      child: departments.isEmpty
          ? const Text('No department data is available for these filters.')
          : Column(
              children: [
                for (final department in departments) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      department.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${department.approved} approved · ${department.rejected} rejected · ${department.highRisk} high risk',
                    ),
                    trailing: Chip(label: Text('${department.total} total')),
                  ),
                  if (department != departments.last) const Divider(height: 1),
                ],
              ],
            ),
    );
  }
}

class _RiskSection extends StatelessWidget {
  const _RiskSection({required this.riskLevels, required this.trends});

  final List<RiskReport> riskLevels;
  final RiskTrends trends;

  @override
  Widget build(BuildContext context) {
    final latest = <String, int>{};
    if (trends.labels.isNotEmpty) {
      final index = trends.labels.length - 1;
      latest['High'] = _at(trends.high, index);
      latest['Medium'] = _at(trends.medium, index);
      latest['Low'] = _at(trends.low, index);
      latest['Pending'] = _at(trends.pending, index);
    }
    return _ReportCard(
      title: 'Risk trends',
      icon: Icons.shield_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final item in riskLevels)
                Chip(
                  label: Text('${_humanize(item.riskLevel)}: ${item.total}'),
                ),
              if (riskLevels.isEmpty) const Text('No risk distribution data.'),
            ],
          ),
          if (latest.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Latest month: ${trends.labels.last}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final item in latest.entries)
                  _MetricTile(label: item.key, value: item.value),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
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

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 130),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Text(
            '$value',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _MetricLine extends StatelessWidget {
  const _MetricLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _ReportError extends StatelessWidget {
  const _ReportError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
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

class _EmptyReport extends StatelessWidget {
  const _EmptyReport();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Text('No report data is available.'),
      ),
    );
  }
}

void _addFilter(Map<String, String> filters, String key, String? value) {
  final normalized = value?.trim();
  if (normalized != null && normalized.isNotEmpty) filters[key] = normalized;
}

String _apiDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

int _at(List<int> values, int index) {
  return index >= 0 && index < values.length ? values[index] : 0;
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
