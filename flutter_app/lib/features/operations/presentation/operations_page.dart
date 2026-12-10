import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/operations_models.dart';
import '../data/operations_repository.dart';

class OperationsPage extends StatefulWidget {
  const OperationsPage({super.key, required this.repository});

  final OperationsRepository repository;

  @override
  State<OperationsPage> createState() => _OperationsPageState();
}

class _OperationsPageState extends State<OperationsPage> {
  late Future<OperationsWorkspace> _workspaceFuture;
  String? _busyAction;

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
              child: FutureBuilder<OperationsWorkspace>(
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
                    return _OperationsError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final workspace = snapshot.data;
                  if (workspace == null) return const _OperationsEmpty();
                  return _WorkspaceContent(
                    workspace: workspace,
                    busyAction: _busyAction,
                    onRefresh: _reload,
                    onCreateAccount: _createAccount,
                    onIssueKey: _issueKey,
                    onRevokeKey: _revokeKey,
                    onCreateRule: _createRule,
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

  Future<void> _createAccount() async {
    final draft = await _showAccountDialog();
    if (draft == null) return;
    setState(() => _busyAction = 'account');
    try {
      final secret = await widget.repository.createServiceAccount(
        name: draft.name,
        description: draft.description,
        scopes: draft.scopes,
      );
      _finishMutation('Service account created.');
      if (!mounted) return;
      await _showSecret(secret.apiKey, secret.scopes);
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _issueKey(ServiceAccountSummary account) async {
    final scopes = await _showScopesDialog(
      title: 'Issue API key for ${account.name}',
      initial: const ['requests.read'],
    );
    if (scopes == null) return;
    setState(() => _busyAction = 'key-${account.id}');
    try {
      final secret = await widget.repository.issueKey(
        accountId: account.id,
        scopes: scopes,
      );
      _finishMutation('API key issued.');
      if (!mounted) return;
      await _showSecret(secret.apiKey, secret.scopes);
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _revokeKey(
    ServiceAccountSummary account,
    ServiceAccountKey key,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revoke API key?'),
        content: Text(
          'The key beginning with ${key.prefix} will stop working.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Revoke key'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busyAction = 'revoke-${key.id}');
    try {
      await widget.repository.revokeKey(accountId: account.id, keyId: key.id);
      _finishMutation('API key revoked.');
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _createRule() async {
    final draft = await _showRuleDialog();
    if (draft == null) return;
    setState(() => _busyAction = 'rule');
    try {
      await widget.repository.createRule(
        name: draft.name,
        eventType: draft.eventType,
        conditions: draft.conditions,
        actions: draft.actions,
        isActive: draft.isActive,
      );
      _finishMutation('Automation rule created.');
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<_AccountDraft?> _showAccountDialog() async {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    final scopes = await _showFormDialog<_AccountDraft>(
      title: 'Create service account',
      builder: (context, close) => _AccountForm(
        formKey: formKey,
        nameController: nameController,
        descriptionController: descriptionController,
        onSubmit: (draft) => close(draft),
      ),
    );
    nameController.dispose();
    descriptionController.dispose();
    return scopes;
  }

  Future<List<String>?> _showScopesDialog({
    required String title,
    required List<String> initial,
  }) {
    var selected = initial.toSet();
    return showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final scope in _scopes)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: selected.contains(scope),
                    title: Text(scope),
                    onChanged: (value) {
                      setDialogState(() {
                        if (value == true) {
                          selected.add(scope);
                        } else {
                          selected.remove(scope);
                        }
                      });
                    },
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
              onPressed: selected.isEmpty
                  ? null
                  : () => Navigator.pop(context, selected.toList()),
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }

  Future<_RuleDraft?> _showRuleDialog() async {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final conditionsController = TextEditingController(text: '{}');
    final actionsController = TextEditingController(
      text: '[{"type":"NOTIFY_CREATOR","message":"Automation completed"}]',
    );
    var eventType = _eventTypes.first;
    var isActive = true;
    final result = await showDialog<_RuleDraft>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create automation rule'),
          content: SizedBox(
            width: 560,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameController,
                      autofocus: true,
                      decoration: const InputDecoration(labelText: 'Rule name'),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a rule name.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: eventType,
                      decoration: const InputDecoration(
                        labelText: 'Event type',
                      ),
                      items: [
                        for (final event in _eventTypes)
                          DropdownMenuItem(value: event, child: Text(event)),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => eventType = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _JsonFormField(
                      controller: conditionsController,
                      label: 'Conditions JSON object',
                      object: true,
                    ),
                    const SizedBox(height: 12),
                    _JsonFormField(
                      controller: actionsController,
                      label: 'Actions JSON array',
                      object: false,
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: isActive,
                      title: const Text('Active immediately'),
                      onChanged: (value) =>
                          setDialogState(() => isActive = value ?? true),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!(formKey.currentState?.validate() ?? false)) return;
                final conditions = jsonDecode(conditionsController.text.trim());
                final actions = jsonDecode(actionsController.text.trim());
                Navigator.pop(
                  context,
                  _RuleDraft(
                    name: nameController.text.trim(),
                    eventType: eventType,
                    conditions: Map<String, dynamic>.from(conditions as Map),
                    actions: List<dynamic>.from(actions as List),
                    isActive: isActive,
                  ),
                );
              },
              child: const Text('Create rule'),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    conditionsController.dispose();
    actionsController.dispose();
    return result;
  }

  Future<T?> _showFormDialog<T>({
    required String title,
    required Widget Function(BuildContext, void Function(T)) builder,
  }) {
    return showDialog<T>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: builder(context, (value) => Navigator.pop(context, value)),
      ),
    );
  }

  Future<void> _showSecret(String apiKey, List<String> scopes) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Copy this API key now'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('The raw key is shown only once.'),
              const SizedBox(height: 12),
              SelectableText(apiKey),
              const SizedBox(height: 12),
              Text('Scopes: ${scopes.join(', ')}'),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  void _finishMutation(String message) {
    if (!mounted) return;
    setState(() {
      _busyAction = null;
      _workspaceFuture = widget.repository.fetchWorkspace();
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _failMutation(Object error) {
    if (!mounted) return;
    setState(() => _busyAction = null);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_errorMessage(error)),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

const _scopes = [
  'requests.read',
  'requests.write',
  'documents.read',
  'documents.write',
  'webhooks.manage',
];

const _eventTypes = [
  'REQUEST_SUBMITTED',
  'REQUEST_APPROVED',
  'REQUEST_REJECTED',
  'REQUEST_OVERDUE',
];

class _AccountDraft {
  const _AccountDraft({
    required this.name,
    required this.description,
    required this.scopes,
  });

  final String name;
  final String description;
  final List<String> scopes;
}

class _RuleDraft {
  const _RuleDraft({
    required this.name,
    required this.eventType,
    required this.conditions,
    required this.actions,
    required this.isActive,
  });

  final String name;
  final String eventType;
  final Map<String, dynamic> conditions;
  final List<dynamic> actions;
  final bool isActive;
}

class _WorkspaceContent extends StatelessWidget {
  const _WorkspaceContent({
    required this.workspace,
    required this.busyAction,
    required this.onRefresh,
    required this.onCreateAccount,
    required this.onIssueKey,
    required this.onRevokeKey,
    required this.onCreateRule,
  });

  final OperationsWorkspace workspace;
  final String? busyAction;
  final VoidCallback onRefresh;
  final VoidCallback onCreateAccount;
  final ValueChanged<ServiceAccountSummary> onIssueKey;
  final void Function(ServiceAccountSummary, ServiceAccountKey) onRevokeKey;
  final VoidCallback onCreateRule;

  @override
  Widget build(BuildContext context) {
    final activeKeys = workspace.serviceAccounts
        .expand((account) => account.keys)
        .where((key) => key.isActive)
        .length;
    final failed = workspace.executions
        .where((execution) => execution.status == 'FAILED')
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _OperationsHeader(onRefresh: onRefresh),
        const SizedBox(height: 20),
        _SummaryGrid(
          values: [
            _MetricData(
              'Service accounts',
              '${workspace.serviceAccounts.length}',
              Icons.smart_toy_outlined,
            ),
            _MetricData('Active API keys', '$activeKeys', Icons.key_outlined),
            _MetricData(
              'Automation rules',
              '${workspace.automationRules.length}',
              Icons.auto_fix_high_outlined,
            ),
            _MetricData('Failed executions', '$failed', Icons.error_outline),
          ],
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final accounts = _AccountsCard(
              accounts: workspace.serviceAccounts,
              busyAction: busyAction,
              onCreate: onCreateAccount,
              onIssueKey: onIssueKey,
              onRevokeKey: onRevokeKey,
            );
            final rules = _RulesCard(
              rules: workspace.automationRules,
              busyAction: busyAction,
              onCreate: onCreateRule,
            );
            if (constraints.maxWidth < 780) {
              return Column(
                children: [accounts, const SizedBox(height: 16), rules],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: accounts),
                const SizedBox(width: 16),
                Expanded(child: rules),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        _ExecutionsCard(executions: workspace.executions),
      ],
    );
  }
}

class _OperationsHeader extends StatelessWidget {
  const _OperationsHeader({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Operations & automation',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Manage machine credentials, event-driven rules, and execution history.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
        final action = IconButton.filledTonal(
          onPressed: onRefresh,
          tooltip: 'Refresh operations',
          icon: const Icon(Icons.refresh),
        );
        if (constraints.maxWidth < 700) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 16), action],
          );
        }
        return Row(
          children: [
            Expanded(child: title),
            action,
          ],
        );
      },
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.values});

  final List<_MetricData> values;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < 500
            ? constraints.maxWidth
            : constraints.maxWidth < 900
            ? (constraints.maxWidth - 16) / 2
            : 250.0;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final value in values)
              SizedBox(
                width: width,
                child: _MetricCard(data: value),
              ),
          ],
        );
      },
    );
  }
}

class _MetricData {
  const _MetricData(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.data});

  final _MetricData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(
                data.icon,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.value,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    data.label,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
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

class _AccountsCard extends StatelessWidget {
  const _AccountsCard({
    required this.accounts,
    required this.busyAction,
    required this.onCreate,
    required this.onIssueKey,
    required this.onRevokeKey,
  });

  final List<ServiceAccountSummary> accounts;
  final String? busyAction;
  final VoidCallback onCreate;
  final ValueChanged<ServiceAccountSummary> onIssueKey;
  final void Function(ServiceAccountSummary, ServiceAccountKey) onRevokeKey;

  @override
  Widget build(BuildContext context) {
    return _OperationsCard(
      title: 'Service accounts',
      icon: Icons.smart_toy_outlined,
      action: FilledButton.tonalIcon(
        onPressed: busyAction == 'account' ? null : onCreate,
        icon: const Icon(Icons.add),
        label: const Text('New account'),
      ),
      child: accounts.isEmpty
          ? const _CardEmpty(message: 'No service accounts configured.')
          : Column(
              children: [
                for (final account in accounts)
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    leading: const Icon(Icons.smart_toy_outlined),
                    title: Text(account.name),
                    subtitle: Text(
                      account.description.isEmpty
                          ? 'No description'
                          : account.description,
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: busyAction == 'key-${account.id}'
                                  ? null
                                  : () => onIssueKey(account),
                              icon: const Icon(Icons.add_link),
                              label: const Text('Issue key'),
                            ),
                          ],
                        ),
                      ),
                      for (final key in account.keys)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: Icon(
                            key.isActive
                                ? Icons.key_outlined
                                : Icons.block_outlined,
                          ),
                          title: Text(
                            '${key.prefix} · ${key.isActive ? 'Active' : 'Revoked'}',
                          ),
                          subtitle: Text(key.scopes.join(', ')),
                          trailing: key.isActive
                              ? IconButton(
                                  tooltip: 'Revoke key',
                                  onPressed: busyAction == 'revoke-${key.id}'
                                      ? null
                                      : () => onRevokeKey(account, key),
                                  icon: const Icon(Icons.delete_outline),
                                )
                              : null,
                        ),
                    ],
                  ),
              ],
            ),
    );
  }
}

class _RulesCard extends StatelessWidget {
  const _RulesCard({
    required this.rules,
    required this.busyAction,
    required this.onCreate,
  });

  final List<AutomationRuleSummary> rules;
  final String? busyAction;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return _OperationsCard(
      title: 'Automation rules',
      icon: Icons.auto_fix_high_outlined,
      action: FilledButton.tonalIcon(
        onPressed: busyAction == 'rule' ? null : onCreate,
        icon: const Icon(Icons.add),
        label: const Text('New rule'),
      ),
      child: rules.isEmpty
          ? const _CardEmpty(message: 'No automation rules configured.')
          : Column(
              children: [
                for (final rule in rules)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      rule.isActive
                          ? Icons.play_circle_outline
                          : Icons.pause_circle_outline,
                    ),
                    title: Text(rule.name),
                    subtitle: Text(
                      '${rule.eventType} · ${rule.actions.length} action(s)',
                    ),
                    trailing: Chip(
                      label: Text(rule.isActive ? 'Active' : 'Paused'),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _ExecutionsCard extends StatelessWidget {
  const _ExecutionsCard({required this.executions});

  final List<AutomationExecutionSummary> executions;

  @override
  Widget build(BuildContext context) {
    return _OperationsCard(
      title: 'Automation executions',
      icon: Icons.history_outlined,
      child: executions.isEmpty
          ? const _CardEmpty(message: 'No automation executions recorded.')
          : Column(
              children: [
                for (final execution in executions.take(20))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      execution.status == 'SUCCEEDED'
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: execution.status == 'SUCCEEDED'
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.error,
                    ),
                    title: Text(execution.eventKey),
                    subtitle: Text(
                      'Rule #${execution.ruleId} · ${_humanize(execution.status)}${execution.errorMessage.isEmpty ? '' : ' · ${execution.errorMessage}'}',
                    ),
                  ),
              ],
            ),
    );
  }
}

class _AccountForm extends StatefulWidget {
  const _AccountForm({
    required this.formKey,
    required this.nameController,
    required this.descriptionController,
    required this.onSubmit,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController nameController;
  final TextEditingController descriptionController;
  final ValueChanged<_AccountDraft> onSubmit;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  final Set<String> _selectedScopes = {'requests.read'};

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Form(
        key: widget.formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: widget.nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Account name'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Enter an account name.'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: widget.descriptionController,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('API scopes'),
            ),
            for (final scope in _scopes)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _selectedScopes.contains(scope),
                title: Text(scope),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _selectedScopes.add(scope);
                  } else {
                    _selectedScopes.remove(scope);
                  }
                }),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () {
                  if (!(widget.formKey.currentState?.validate() ?? false) ||
                      _selectedScopes.isEmpty) {
                    return;
                  }
                  widget.onSubmit(
                    _AccountDraft(
                      name: widget.nameController.text.trim(),
                      description: widget.descriptionController.text.trim(),
                      scopes: _selectedScopes.toList(),
                    ),
                  );
                },
                child: const Text('Create account'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JsonFormField extends StatelessWidget {
  const _JsonFormField({
    required this.controller,
    required this.label,
    required this.object,
  });

  final TextEditingController controller;
  final String label;
  final bool object;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      minLines: 4,
      maxLines: 8,
      decoration: InputDecoration(labelText: label, alignLabelWithHint: true),
      validator: (value) {
        try {
          final decoded = jsonDecode(value?.trim() ?? '');
          if (object ? decoded is Map : decoded is List) return null;
        } catch (_) {}
        return object ? 'Enter a JSON object.' : 'Enter a JSON array.';
      },
    );
  }
}

class _OperationsCard extends StatelessWidget {
  const _OperationsCard({
    required this.title,
    required this.icon,
    required this.child,
    this.action,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? action;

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
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (action case final Widget value) value,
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

class _CardEmpty extends StatelessWidget {
  const _CardEmpty({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _OperationsError extends StatelessWidget {
  const _OperationsError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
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
    );
  }
}

class _OperationsEmpty extends StatelessWidget {
  const _OperationsEmpty();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: Text('Operations data is unavailable.')),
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

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
