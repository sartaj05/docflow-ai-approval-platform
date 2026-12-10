import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../auth/data/auth_repository.dart';
import '../../requests/data/request_models.dart';
import '../data/admin_models.dart';
import '../data/admin_repository.dart';
import 'delegations_page.dart';
import 'workflow_management_page.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({super.key, required this.repository});

  final AdminRepository repository;

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  static const _categories = [
    'PURCHASE',
    'LEAVE',
    'VENDOR_PAYMENT',
    'CONTRACT',
    'HR_DOCUMENT',
    'GENERAL',
  ];
  static const _priorities = ['LOW', 'MEDIUM', 'HIGH', 'URGENT'];
  static const _riskLevels = ['HIGH', 'MEDIUM', 'LOW'];

  late Future<AdminWorkspace> _workspaceFuture;
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _designationController;
  late final TextEditingController _amountController;
  String _category = _categories.first;
  String _priority = 'MEDIUM';
  String _riskLevel = 'MEDIUM';
  int? _policyId;
  PolicySimulationResult? _simulation;
  bool _savingProfile = false;
  bool _simulating = false;

  @override
  void initState() {
    super.initState();
    final profile = widget.repository.profile;
    _nameController = TextEditingController(text: profile.fullName);
    _phoneController = TextEditingController(text: profile.phone);
    _designationController = TextEditingController(text: profile.designation);
    _amountController = TextEditingController();
    _workspaceFuture = widget.repository.fetchWorkspace();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _designationController.dispose();
    _amountController.dispose();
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
              constraints: const BoxConstraints(maxWidth: 1100),
              child: FutureBuilder<AdminWorkspace>(
                future: _workspaceFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 320,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _AdminError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final workspace =
                      snapshot.data ??
                      const AdminWorkspace(
                        workflows: [],
                        departments: [],
                        policies: [],
                      );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _AdminHeader(
                        profile: widget.repository.profile,
                        onOpenDelegations: _openDelegations,
                        onOpenWorkflowManagement: _openWorkflowManagement,
                      ),
                      const SizedBox(height: 18),
                      _ProfileCard(
                        nameController: _nameController,
                        phoneController: _phoneController,
                        designationController: _designationController,
                        saving: _savingProfile,
                        onSave: _saveProfile,
                      ),
                      const SizedBox(height: 16),
                      _WorkspaceOverview(
                        workflows: workspace.workflows,
                        departments: workspace.departments,
                      ),
                      const SizedBox(height: 16),
                      _PolicySimulationCard(
                        policies: workspace.policies,
                        policyId: _policyId,
                        amountController: _amountController,
                        category: _category,
                        priority: _priority,
                        riskLevel: _riskLevel,
                        categories: _categories,
                        priorities: _priorities,
                        riskLevels: _riskLevels,
                        simulating: _simulating,
                        onPolicyChanged: (value) =>
                            setState(() => _policyId = value),
                        onCategoryChanged: (value) =>
                            setState(() => _category = value ?? _category),
                        onPriorityChanged: (value) =>
                            setState(() => _priority = value ?? _priority),
                        onRiskChanged: (value) =>
                            setState(() => _riskLevel = value ?? _riskLevel),
                        onSimulate: _simulate,
                      ),
                      if (_simulation != null) ...[
                        const SizedBox(height: 16),
                        _SimulationResultCard(result: _simulation!),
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
    final future = widget.repository.fetchWorkspace();
    setState(() => _workspaceFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the error after refresh completes.
    }
  }

  void _reload() {
    setState(() => _workspaceFuture = widget.repository.fetchWorkspace());
  }

  Future<void> _saveProfile() async {
    setState(() => _savingProfile = true);
    try {
      await widget.repository.updateProfile(
        fullName: _nameController.text,
        phone: _phoneController.text,
        designation: _designationController.text,
      );
      if (!mounted) return;
      setState(() => _savingProfile = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profile settings saved.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _savingProfile = false);
      _showError(error);
    }
  }

  Future<void> _simulate() async {
    setState(() => _simulating = true);
    try {
      final result = await widget.repository.simulatePolicy(
        policyId: _policyId,
        amount: _amountController.text,
        category: _category,
        priority: _priority,
        riskLevel: _riskLevel,
      );
      if (!mounted) return;
      setState(() {
        _simulation = result;
        _simulating = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _simulating = false);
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

  Future<void> _openDelegations() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DelegationsPage(repository: widget.repository),
      ),
    );
  }

  Future<void> _openWorkflowManagement() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WorkflowManagementPage(repository: widget.repository),
      ),
    );
  }
}

class _AdminHeader extends StatelessWidget {
  const _AdminHeader({
    required this.profile,
    required this.onOpenDelegations,
    required this.onOpenWorkflowManagement,
  });

  final UserProfile profile;
  final VoidCallback onOpenDelegations;
  final VoidCallback onOpenWorkflowManagement;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Workspace administration',
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Manage your contact details, inspect workspace options, and test approval policies safely.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        Chip(
          avatar: const Icon(Icons.badge_outlined, size: 18),
          label: Text(
            profile.role == null
                ? 'Workspace member'
                : _humanize(profile.role!),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              onPressed: onOpenDelegations,
              icon: const Icon(Icons.swap_horiz_outlined),
              label: const Text('Manage approval delegations'),
            ),
            FilledButton.tonalIcon(
              onPressed: onOpenWorkflowManagement,
              icon: const Icon(Icons.history_outlined),
              label: const Text('Workflow versioning'),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.nameController,
    required this.phoneController,
    required this.designationController,
    required this.saving,
    required this.onSave,
  });

  final TextEditingController nameController;
  final TextEditingController phoneController;
  final TextEditingController designationController;
  final bool saving;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return _AdminCard(
      title: 'Profile settings',
      icon: Icons.person_outline,
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final fields = [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Full name'),
                ),
                TextField(
                  controller: phoneController,
                  decoration: const InputDecoration(labelText: 'Phone'),
                ),
                TextField(
                  controller: designationController,
                  decoration: const InputDecoration(labelText: 'Designation'),
                ),
              ];
              return constraints.maxWidth < 640
                  ? Column(
                      children: [
                        for (final field in fields) ...[
                          field,
                          const SizedBox(height: 12),
                        ],
                      ],
                    )
                  : Row(
                      children: [
                        for (var index = 0; index < fields.length; index++) ...[
                          Expanded(child: fields[index]),
                          if (index != fields.length - 1)
                            const SizedBox(width: 12),
                        ],
                      ],
                    );
            },
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: saving ? null : onSave,
              icon: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Save profile'),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceOverview extends StatelessWidget {
  const _WorkspaceOverview({
    required this.workflows,
    required this.departments,
  });

  final List<WorkflowOption> workflows;
  final List<DepartmentOption> departments;

  @override
  Widget build(BuildContext context) {
    return _AdminCard(
      title: 'Workspace options',
      icon: Icons.account_tree_outlined,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final workflowCard = _OptionList(
            title: 'Workflows (${workflows.length})',
            icon: Icons.route_outlined,
            emptyText: 'No active workflows.',
            children: [
              for (final workflow in workflows)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(workflow.name),
                  subtitle: Text(
                    '${_humanize(workflow.category)} · v${workflow.version} · ${workflow.stepCount} steps',
                  ),
                ),
            ],
          );
          final departmentCard = _OptionList(
            title: 'Departments (${departments.length})',
            icon: Icons.groups_outlined,
            emptyText: 'No active departments.',
            children: [
              for (final department in departments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(department.name),
                  subtitle: Text(
                    department.headName == null
                        ? 'No department head'
                        : 'Head: ${department.headName}',
                  ),
                ),
            ],
          );
          if (constraints.maxWidth < 720) {
            return Column(
              children: [
                workflowCard,
                const SizedBox(height: 14),
                departmentCard,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: workflowCard),
              const SizedBox(width: 14),
              Expanded(child: departmentCard),
            ],
          );
        },
      ),
    );
  }
}

class _PolicySimulationCard extends StatelessWidget {
  const _PolicySimulationCard({
    required this.policies,
    required this.policyId,
    required this.amountController,
    required this.category,
    required this.priority,
    required this.riskLevel,
    required this.categories,
    required this.priorities,
    required this.riskLevels,
    required this.simulating,
    required this.onPolicyChanged,
    required this.onCategoryChanged,
    required this.onPriorityChanged,
    required this.onRiskChanged,
    required this.onSimulate,
  });

  final List<PolicySummary> policies;
  final int? policyId;
  final TextEditingController amountController;
  final String category;
  final String priority;
  final String riskLevel;
  final List<String> categories;
  final List<String> priorities;
  final List<String> riskLevels;
  final bool simulating;
  final ValueChanged<int?> onPolicyChanged;
  final ValueChanged<String?> onCategoryChanged;
  final ValueChanged<String?> onPriorityChanged;
  final ValueChanged<String?> onRiskChanged;
  final VoidCallback onSimulate;

  @override
  Widget build(BuildContext context) {
    return _AdminCard(
      title: 'Policy simulation',
      icon: Icons.rule_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Test amount, category, priority, and risk inputs without changing a request or policy.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final fields = [
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Amount'),
                ),
                _AdminDropdown<int>(
                  label: 'Policy (optional)',
                  value: policyId,
                  items: [
                    const DropdownMenuItem<int>(
                      value: null,
                      child: Text('All active policies'),
                    ),
                    for (final policy in policies)
                      DropdownMenuItem<int>(
                        value: policy.id,
                        child: Text(policy.name),
                      ),
                  ],
                  onChanged: onPolicyChanged,
                ),
                _AdminDropdown(
                  label: 'Category',
                  value: category,
                  items: [
                    for (final item in categories)
                      DropdownMenuItem<String>(
                        value: item,
                        child: Text(_humanize(item)),
                      ),
                  ],
                  onChanged: onCategoryChanged,
                ),
                _AdminDropdown(
                  label: 'Priority',
                  value: priority,
                  items: [
                    for (final item in priorities)
                      DropdownMenuItem<String>(
                        value: item,
                        child: Text(_humanize(item)),
                      ),
                  ],
                  onChanged: onPriorityChanged,
                ),
                _AdminDropdown(
                  label: 'Risk level',
                  value: riskLevel,
                  items: [
                    for (final item in riskLevels)
                      DropdownMenuItem<String>(
                        value: item,
                        child: Text(_humanize(item)),
                      ),
                  ],
                  onChanged: onRiskChanged,
                ),
              ];
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final field in fields)
                    SizedBox(
                      width: constraints.maxWidth < 600
                          ? constraints.maxWidth
                          : 210,
                      child: field,
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: simulating ? null : onSimulate,
            icon: simulating
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow_outlined),
            label: const Text('Simulate policy'),
          ),
          if (policies.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Policy catalog is unavailable for this role or workspace.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AdminDropdown<T> extends StatelessWidget {
  const _AdminDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items,
      onChanged: onChanged,
    );
  }
}

class _SimulationResultCard extends StatelessWidget {
  const _SimulationResultCard({required this.result});

  final PolicySimulationResult result;

  @override
  Widget build(BuildContext context) {
    final matched = result.matchedPolicy;
    final matchedName = matched?['policy_name'];
    return _AdminCard(
      title: 'Simulation result',
      icon: matched == null ? Icons.info_outline : Icons.check_circle_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Chip(
            avatar: Icon(matched == null ? Icons.close : Icons.check, size: 18),
            label: Text(
              matched == null
                  ? 'No policy matched'
                  : 'Matched ${matchedName is String ? matchedName : 'policy'}',
            ),
          ),
          const SizedBox(height: 12),
          Text('${result.evaluations.length} policy evaluation(s) checked.'),
          const SizedBox(height: 10),
          for (final evaluation in result.evaluations)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('${evaluation['policy_name'] ?? 'Policy'}'),
              subtitle: Text(
                evaluation['matched'] == true
                    ? 'Matched all configured rules'
                    : 'Did not match all rules',
              ),
              trailing: Icon(
                evaluation['matched'] == true ? Icons.check : Icons.remove,
                color: evaluation['matched'] == true
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _AdminCard extends StatelessWidget {
  const _AdminCard({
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

class _OptionList extends StatelessWidget {
  const _OptionList({
    required this.title,
    required this.icon,
    required this.emptyText,
    required this.children,
  });

  final String title;
  final IconData icon;
  final String emptyText;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (children.isEmpty) Text(emptyText) else ...children,
          ],
        ),
      ),
    );
  }
}

class _AdminError extends StatelessWidget {
  const _AdminError({required this.message, required this.onRetry});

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
