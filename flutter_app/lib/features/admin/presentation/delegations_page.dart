import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/admin_models.dart';
import '../data/admin_repository.dart';

class DelegationsPage extends StatefulWidget {
  const DelegationsPage({super.key, required this.repository});

  final AdminRepository repository;

  @override
  State<DelegationsPage> createState() => _DelegationsPageState();
}

class _DelegationsPageState extends State<DelegationsPage> {
  late Future<_DelegationData> _dataFuture;
  late final TextEditingController _reasonController;
  int? _delegatorId;
  int? _delegateToId;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _saving = false;
  int? _deactivatingId;

  @override
  void initState() {
    super.initState();
    _reasonController = TextEditingController();
    _dataFuture = _load();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Approval delegations')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: FutureBuilder<_DelegationData>(
                  future: _dataFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const SizedBox(
                        height: 300,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError && !snapshot.hasData) {
                      return _DelegationError(
                        message: _errorMessage(snapshot.error),
                        onRetry: _reload,
                      );
                    }
                    final data =
                        snapshot.data ??
                        const _DelegationData(delegations: [], candidates: []);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Approval delegations',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Temporarily route approval responsibilities to another eligible user with a clear date range and audit trail.',
                          style: Theme.of(context).textTheme.bodyLarge
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 18),
                        _CreateDelegationCard(
                          candidates: data.candidates,
                          delegatorId: _delegatorId,
                          delegateToId: _delegateToId,
                          startDate: _startDate,
                          endDate: _endDate,
                          reasonController: _reasonController,
                          saving: _saving,
                          onDelegatorChanged: (value) =>
                              setState(() => _delegatorId = value),
                          onDelegateToChanged: (value) =>
                              setState(() => _delegateToId = value),
                          onStartChanged: (value) =>
                              setState(() => _startDate = value),
                          onEndChanged: (value) =>
                              setState(() => _endDate = value),
                          onCreate: () => _create(data.candidates),
                        ),
                        const SizedBox(height: 18),
                        _DelegationList(
                          delegations: data.delegations,
                          deactivatingId: _deactivatingId,
                          onDeactivate: _deactivate,
                        ),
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

  Future<_DelegationData> _load() async {
    final result = await Future.wait([
      widget.repository.fetchDelegations(),
      widget.repository.fetchDelegationCandidates(),
    ]);
    return _DelegationData(
      delegations: result[0] as List<ApprovalDelegation>,
      candidates: result[1] as List<DelegationCandidate>,
    );
  }

  Future<void> _refresh() async {
    final future = _load();
    setState(() => _dataFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder displays the API error after refresh completes.
    }
  }

  void _reload() {
    setState(() => _dataFuture = _load());
  }

  Future<void> _create(List<DelegationCandidate> candidates) async {
    if (_delegatorId == null ||
        _delegateToId == null ||
        _startDate == null ||
        _endDate == null) {
      _showMessage('Choose both users and a start and end date.');
      return;
    }
    if (_delegatorId == _delegateToId) {
      _showMessage('A user cannot delegate approval to themselves.');
      return;
    }
    if (_endDate!.isBefore(_startDate!)) {
      _showMessage('End date must be on or after the start date.');
      return;
    }
    if (!candidates.any((item) => item.id == _delegatorId) ||
        !candidates.any((item) => item.id == _delegateToId)) {
      _showMessage('Choose active eligible users from the list.');
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.repository.createDelegation(
        delegatorId: _delegatorId!,
        delegateToId: _delegateToId!,
        startDate: _startDate!,
        endDate: _endDate!,
        reason: _reasonController.text,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _reasonController.clear();
        _delegatorId = null;
        _delegateToId = null;
        _startDate = null;
        _endDate = null;
        _dataFuture = _load();
      });
      _showMessage('Delegation created.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(_errorMessage(error));
    }
  }

  Future<void> _deactivate(ApprovalDelegation delegation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Deactivate delegation?'),
        content: Text(
          'Stop routing approvals from ${delegation.delegator.name} to ${delegation.delegateTo.name}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep active'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Deactivate'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deactivatingId = delegation.id);
    try {
      await widget.repository.deactivateDelegation(delegation.id);
      if (!mounted) return;
      setState(() {
        _deactivatingId = null;
        _dataFuture = _load();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _deactivatingId = null);
      _showMessage(_errorMessage(error));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _DelegationData {
  const _DelegationData({required this.delegations, required this.candidates});

  final List<ApprovalDelegation> delegations;
  final List<DelegationCandidate> candidates;
}

class _CreateDelegationCard extends StatelessWidget {
  const _CreateDelegationCard({
    required this.candidates,
    required this.delegatorId,
    required this.delegateToId,
    required this.startDate,
    required this.endDate,
    required this.reasonController,
    required this.saving,
    required this.onDelegatorChanged,
    required this.onDelegateToChanged,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onCreate,
  });

  final List<DelegationCandidate> candidates;
  final int? delegatorId;
  final int? delegateToId;
  final DateTime? startDate;
  final DateTime? endDate;
  final TextEditingController reasonController;
  final bool saving;
  final ValueChanged<int?> onDelegatorChanged;
  final ValueChanged<int?> onDelegateToChanged;
  final ValueChanged<DateTime?> onStartChanged;
  final ValueChanged<DateTime?> onEndChanged;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Create delegation',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final fields = [
                  _CandidateDropdown(
                    label: 'Delegator',
                    value: delegatorId,
                    candidates: candidates,
                    onChanged: onDelegatorChanged,
                  ),
                  _CandidateDropdown(
                    label: 'Delegate to',
                    value: delegateToId,
                    candidates: candidates,
                    onChanged: onDelegateToChanged,
                  ),
                ];
                return constraints.maxWidth < 600
                    ? Column(
                        children: [
                          fields[0],
                          const SizedBox(height: 12),
                          fields[1],
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(child: fields[0]),
                          const SizedBox(width: 12),
                          Expanded(child: fields[1]),
                        ],
                      );
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _DateButton(
                  label: 'Start date',
                  value: startDate,
                  onChanged: onStartChanged,
                ),
                _DateButton(
                  label: 'End date',
                  value: endDate,
                  onChanged: onEndChanged,
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                hintText: 'Add context for the audit trail',
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: saving ? null : onCreate,
              icon: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add),
              label: const Text('Create delegation'),
            ),
            if (candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'No eligible delegation candidates are available for this account.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CandidateDropdown extends StatelessWidget {
  const _CandidateDropdown({
    required this.label,
    required this.value,
    required this.candidates,
    required this.onChanged,
  });

  final String label;
  final int? value;
  final List<DelegationCandidate> candidates;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final candidate in candidates)
          DropdownMenuItem<int>(
            value: candidate.id,
            child: Text(
              '${candidate.name} · ${_humanize(candidate.role)}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: onChanged,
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
      label: Text(value == null ? label : '$label ${_apiDate(value!)}'),
    );
  }
}

class _DelegationList extends StatelessWidget {
  const _DelegationList({
    required this.delegations,
    required this.deactivatingId,
    required this.onDeactivate,
  });

  final List<ApprovalDelegation> delegations;
  final int? deactivatingId;
  final ValueChanged<ApprovalDelegation> onDeactivate;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Delegation history',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (delegations.isEmpty)
              const Text('No delegations have been created in this workspace.')
            else
              for (final delegation in delegations) ...[
                _DelegationTile(
                  delegation: delegation,
                  busy: deactivatingId == delegation.id,
                  onDeactivate: delegation.isActive
                      ? () => onDeactivate(delegation)
                      : null,
                ),
                if (delegation != delegations.last) const Divider(),
              ],
          ],
        ),
      ),
    );
  }
}

class _DelegationTile extends StatelessWidget {
  const _DelegationTile({
    required this.delegation,
    required this.busy,
    required this.onDeactivate,
  });

  final ApprovalDelegation delegation;
  final bool busy;
  final VoidCallback? onDeactivate;

  @override
  Widget build(BuildContext context) {
    final status = !delegation.isActive
        ? 'Inactive'
        : delegation.isCurrentlyActive
        ? 'Active now'
        : 'Scheduled';
    return LayoutBuilder(
      builder: (context, constraints) {
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${delegation.delegator.name} → ${delegation.delegateTo.name}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            Text(
              '${_date(delegation.startDate)} to ${_date(delegation.endDate)}${delegation.reason.isEmpty ? '' : ' · ${delegation.reason}'}',
            ),
          ],
        );
        final action = Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(label: Text(status)),
            if (onDeactivate != null)
              OutlinedButton(
                onPressed: busy ? null : onDeactivate,
                child: busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Deactivate'),
              ),
          ],
        );
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [details, const SizedBox(height: 10), action],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: details),
            const SizedBox(width: 12),
            action,
          ],
        );
      },
    );
  }
}

class _DelegationError extends StatelessWidget {
  const _DelegationError({required this.message, required this.onRetry});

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

String _apiDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

String _date(DateTime? date) => date == null ? 'Unknown date' : _apiDate(date);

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
