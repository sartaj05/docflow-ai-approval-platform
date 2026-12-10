import 'package:flutter/material.dart';

import '../data/billing_models.dart';
import '../data/billing_repository.dart';

class BillingPage extends StatefulWidget {
  const BillingPage({
    super.key,
    required this.repository,
    required this.canManage,
  });

  final BillingRepository repository;
  final bool canManage;

  @override
  State<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends State<BillingPage> {
  late Future<BillingWorkspace> _workspaceFuture;
  String? _busyPlan;

  @override
  void initState() {
    super.initState();
    _workspaceFuture = widget.repository.fetchWorkspace();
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
              constraints: const BoxConstraints(maxWidth: 1160),
              child: FutureBuilder<BillingWorkspace>(
                future: _workspaceFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 360,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _BillingError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final workspace = snapshot.data;
                  if (workspace == null) return const _BillingEmpty();
                  return _BillingContent(
                    workspace: workspace,
                    canManage: widget.canManage,
                    busyPlan: _busyPlan,
                    onRefresh: _reload,
                    onSelectPlan: _selectPlan,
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
    final future = widget.repository.fetchWorkspace();
    setState(() => _workspaceFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the error state.
    }
  }

  void _reload() {
    setState(() => _workspaceFuture = widget.repository.fetchWorkspace());
  }

  Future<void> _selectPlan(BillingPlan plan) async {
    if (!widget.canManage) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${plan.name} plan'),
        content: Text(
          'Set ${plan.name} as the organization plan for ${_priceLabel(plan)} per month?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Activate plan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busyPlan = plan.code);
    try {
      await widget.repository.updateSubscription(planCode: plan.code);
      if (!mounted) return;
      setState(() {
        _busyPlan = null;
        _workspaceFuture = widget.repository.fetchWorkspace();
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${plan.name} plan activated.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyPlan = null);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_errorMessage(error))));
    }
  }
}

class _BillingContent extends StatelessWidget {
  const _BillingContent({
    required this.workspace,
    required this.canManage,
    required this.busyPlan,
    required this.onRefresh,
    required this.onSelectPlan,
  });

  final BillingWorkspace workspace;
  final bool canManage;
  final String? busyPlan;
  final VoidCallback onRefresh;
  final ValueChanged<BillingPlan> onSelectPlan;

  @override
  Widget build(BuildContext context) {
    final currentPlan = _currentPlan(workspace);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _BillingHeader(onRefresh: onRefresh),
        const SizedBox(height: 20),
        _SubscriptionCard(
          subscription: workspace.subscription,
          currentPlan: currentPlan,
        ),
        const SizedBox(height: 20),
        _SectionTitle(
          title: 'Current-period usage',
          subtitle: _periodLabel(workspace.usage),
        ),
        const SizedBox(height: 12),
        if (workspace.usage.metrics.isEmpty)
          const _InfoCard(
            icon: Icons.insights_outlined,
            message: 'No billable activity has been recorded this period.',
          )
        else
          _UsageGrid(metrics: workspace.usage.metrics),
        const SizedBox(height: 28),
        _SectionTitle(
          title: 'Available plans',
          subtitle: canManage
              ? 'Organization admins can change the active plan.'
              : 'Contact an organization admin to change the active plan.',
        ),
        const SizedBox(height: 12),
        if (workspace.plans.isEmpty)
          const _InfoCard(
            icon: Icons.credit_card_off_outlined,
            message: 'No active subscription plans are available.',
          )
        else
          _PlanGrid(
            plans: workspace.plans,
            currentPlanCode: workspace.subscription?.planCode,
            canManage: canManage,
            busyPlan: busyPlan,
            onSelectPlan: onSelectPlan,
          ),
      ],
    );
  }
}

class _BillingHeader extends StatelessWidget {
  const _BillingHeader({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Billing & usage',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 6),
              Text(
                'Review subscription limits and monitor workspace consumption.',
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Refresh billing',
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({
    required this.subscription,
    required this.currentPlan,
  });

  final BillingSubscription? subscription;
  final BillingPlan? currentPlan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final active = subscription;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(
                Icons.credit_score_outlined,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active == null
                        ? 'No active subscription'
                        : currentPlan?.name ?? active.planCode,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    active == null
                        ? 'Usage is currently unmetered until a plan is activated.'
                        : 'Status: ${_humanize(active.status)}${_renewalLabel(active)}',
                  ),
                ],
              ),
            ),
            if (currentPlan != null)
              Text(
                _priceLabel(currentPlan!),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _UsageGrid extends StatelessWidget {
  const _UsageGrid({required this.metrics});

  final List<BillingMetric> metrics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth >= 760
            ? (constraints.maxWidth - 16) / 2
            : constraints.maxWidth;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: width,
                child: _UsageCard(metric: metric),
              ),
          ],
        );
      },
    );
  }
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({required this.metric});

  final BillingMetric metric;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quota = metric.quota;
    final progress = quota == null || quota == 0
        ? null
        : (metric.used / quota).clamp(0.0, 1.0).toDouble();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_humanize(metric.metric), style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            Text(
              quota == null
                  ? '${metric.used} used · Unlimited'
                  : '${metric.used} used of $quota',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (progress != null) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 8),
              Text('${metric.remaining?.clamp(0, quota!) ?? 0} remaining'),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanGrid extends StatelessWidget {
  const _PlanGrid({
    required this.plans,
    required this.currentPlanCode,
    required this.canManage,
    required this.busyPlan,
    required this.onSelectPlan,
  });

  final List<BillingPlan> plans;
  final String? currentPlanCode;
  final bool canManage;
  final String? busyPlan;
  final ValueChanged<BillingPlan> onSelectPlan;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 960
            ? 3
            : constraints.maxWidth >= 600
            ? 2
            : 1;
        final gap = 16.0;
        final width = columns == 1
            ? constraints.maxWidth
            : (constraints.maxWidth - (gap * (columns - 1))) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final plan in plans)
              SizedBox(
                width: width,
                child: _PlanCard(
                  plan: plan,
                  isCurrent: plan.code == currentPlanCode,
                  canManage: canManage,
                  busy: busyPlan == plan.code,
                  onSelect: () => onSelectPlan(plan),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.isCurrent,
    required this.canManage,
    required this.busy,
    required this.onSelect,
  });

  final BillingPlan plan;
  final bool isCurrent;
  final bool canManage;
  final bool busy;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quotaEntries = plan.quotas.entries.toList(growable: false);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    plan.name,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (isCurrent)
                  const Chip(
                    avatar: Icon(Icons.check, size: 16),
                    label: Text('Current'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${_priceLabel(plan)} / month',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            if (quotaEntries.isEmpty)
              const Text('Unlimited usage quotas')
            else
              for (final entry in quotaEntries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('${_humanize(entry.key)}: ${entry.value}'),
                ),
            if (canManage && !isCurrent) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: busy ? null : onSelect,
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Activate plan'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(subtitle),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(icon),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}

class _BillingError extends StatelessWidget {
  const _BillingError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            const Icon(Icons.error_outline),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _BillingEmpty extends StatelessWidget {
  const _BillingEmpty();

  @override
  Widget build(BuildContext context) {
    return const _InfoCard(
      icon: Icons.credit_card_off_outlined,
      message: 'Billing data is unavailable.',
    );
  }
}

BillingPlan? _currentPlan(BillingWorkspace workspace) {
  final code = workspace.subscription?.planCode;
  if (code == null) return null;
  for (final plan in workspace.plans) {
    if (plan.code == code) return plan;
  }
  return null;
}

String _periodLabel(BillingUsage usage) {
  final start = usage.periodStart;
  final end = usage.periodEnd;
  if (start == null || end == null) return 'Current billing period';
  return 'From ${_dateLabel(start)} to ${_dateLabel(end)}';
}

String _renewalLabel(BillingSubscription subscription) {
  final renewal = subscription.renewalAt;
  return renewal == null ? '' : ' · Renews ${_dateLabel(renewal)}';
}

String _priceLabel(BillingPlan plan) {
  final price = plan.monthlyPrice;
  return price.isEmpty || price == '0' || price == '0.00' ? 'Free' : '\$$price';
}

String _dateLabel(DateTime date) {
  return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

String _humanize(String value) {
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
  return error is Exception ? error.toString() : 'Unable to load billing data.';
}
