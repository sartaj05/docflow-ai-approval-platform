import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/request_models.dart';
import '../data/requests_repository.dart';

class RequestFormPage extends StatefulWidget {
  const RequestFormPage({
    super.key,
    required this.repository,
    this.initialRequest,
    this.initialDraft,
  });

  final RequestsRepository repository;
  final ApprovalRequestDetail? initialRequest;
  final OfflineRequestDraft? initialDraft;

  bool get isEditing => initialRequest != null;

  @override
  State<RequestFormPage> createState() => _RequestFormPageState();
}

class _RequestFormPageState extends State<RequestFormPage> {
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

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late Future<RequestFormOptions> _optionsFuture;
  late String _category;
  late String _priority;
  int? _departmentId;
  int? _workflowId;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final request = widget.initialRequest;
    final draft = widget.initialDraft;
    _titleController = TextEditingController(
      text: request?.title ?? draft?.title ?? '',
    );
    _descriptionController = TextEditingController(
      text: request?.description ?? draft?.description ?? '',
    );
    _category = request?.category ?? draft?.category ?? 'GENERAL';
    _priority = request?.priority ?? draft?.priority ?? 'MEDIUM';
    _departmentId = request?.departmentId ?? draft?.departmentId;
    _workflowId = request?.workflowId ?? draft?.workflowId;
    _optionsFuture = widget.repository.fetchFormOptions();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit request' : 'New request'),
      ),
      body: FutureBuilder<RequestFormOptions>(
        future: _optionsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return _FormError(
              message: _errorMessage(snapshot.error),
              onRetry: () => setState(() {
                _optionsFuture = widget.repository.fetchFormOptions();
              }),
            );
          }
          final options = snapshot.data;
          if (options == null) {
            return const Center(
              child: Text('Request options are unavailable.'),
            );
          }
          return _buildForm(context, options);
        },
      ),
    );
  }

  Widget _buildForm(BuildContext context, RequestFormOptions options) {
    final selectedDepartment =
        options.departments.any((department) => department.id == _departmentId)
        ? _departmentId
        : 0;
    final selectedWorkflow =
        options.workflows.any((workflow) => workflow.id == _workflowId)
        ? _workflowId
        : 0;

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.isEditing
                        ? 'Update your draft request'
                        : 'Create an approval request',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'The request stays as a draft until you submit it for approval.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (_error != null) ...[
                    _InlineFormError(message: _error!),
                    const SizedBox(height: 16),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _titleController,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Title',
                              hintText: 'What needs approval?',
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'A title is required.';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final stacked = constraints.maxWidth < 560;
                              final categoryField =
                                  DropdownButtonFormField<String>(
                                    initialValue:
                                        _categories.contains(_category)
                                        ? _category
                                        : 'GENERAL',
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Category',
                                    ),
                                    items: [
                                      for (final value in _categories)
                                        DropdownMenuItem(
                                          value: value,
                                          child: Text(_formLabel(value)),
                                        ),
                                    ],
                                    onChanged: _saving
                                        ? null
                                        : (value) => setState(
                                            () =>
                                                _category = value ?? 'GENERAL',
                                          ),
                                  );
                              final priorityField =
                                  DropdownButtonFormField<String>(
                                    initialValue:
                                        _priorities.contains(_priority)
                                        ? _priority
                                        : 'MEDIUM',
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Priority',
                                    ),
                                    items: [
                                      for (final value in _priorities)
                                        DropdownMenuItem(
                                          value: value,
                                          child: Text(_formLabel(value)),
                                        ),
                                    ],
                                    onChanged: _saving
                                        ? null
                                        : (value) => setState(
                                            () => _priority = value ?? 'MEDIUM',
                                          ),
                                  );
                              return stacked
                                  ? Column(
                                      children: [
                                        categoryField,
                                        const SizedBox(height: 16),
                                        priorityField,
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        Expanded(child: categoryField),
                                        const SizedBox(width: 12),
                                        Expanded(child: priorityField),
                                      ],
                                    );
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _descriptionController,
                            minLines: 4,
                            maxLines: 8,
                            decoration: const InputDecoration(
                              labelText: 'Description',
                              hintText: 'Add context for reviewers (optional)',
                              alignLabelWithHint: true,
                            ),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<int>(
                            initialValue: selectedDepartment,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Department (optional)',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: 0,
                                child: Text('No department'),
                              ),
                              for (final department in options.departments)
                                DropdownMenuItem(
                                  value: department.id,
                                  child: Text(department.name),
                                ),
                            ],
                            onChanged: _saving
                                ? null
                                : (value) => setState(
                                    () => _departmentId = value == 0
                                        ? null
                                        : value,
                                  ),
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<int>(
                            initialValue: selectedWorkflow,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Workflow (optional until submit)',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: 0,
                                child: Text('No workflow'),
                              ),
                              for (final workflow in options.workflows)
                                DropdownMenuItem(
                                  value: workflow.id,
                                  child: Text(
                                    '${workflow.name} (${workflow.stepCount} steps)',
                                  ),
                                ),
                            ],
                            onChanged: _saving
                                ? null
                                : (value) => setState(
                                    () =>
                                        _workflowId = value == 0 ? null : value,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _saving ? null : _saveOfflineDraft,
                          icon: const Icon(Icons.cloud_off_outlined),
                          label: const Text('Save offline'),
                        ),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(
                            widget.isEditing ? 'Save draft' : 'Create draft',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final request = widget.isEditing
          ? await widget.repository.updateRequest(
              id: widget.initialRequest!.id,
              title: _titleController.text,
              category: _category,
              priority: _priority,
              description: _descriptionController.text,
              departmentId: _departmentId,
              workflowId: _workflowId,
            )
          : await widget.repository.createRequest(
              title: _titleController.text,
              category: _category,
              priority: _priority,
              description: _descriptionController.text,
              departmentId: _departmentId,
              workflowId: _workflowId,
            );
      if (!mounted) return;
      if (widget.initialDraft != null) {
        await widget.repository.deleteOfflineDraft(widget.initialDraft!.id);
      }
      Navigator.of(context).pop(request);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _errorMessage(error);
      });
    }
  }

  Future<void> _saveOfflineDraft() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Add a title before saving an offline draft.');
      return;
    }
    await widget.repository.saveOfflineDraft(
      title: title,
      category: _category,
      priority: _priority,
      description: _descriptionController.text,
      departmentId: _departmentId,
      workflowId: _workflowId,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Offline draft saved securely on this device.')),
    );
  }
}

class _FormError extends StatelessWidget {
  const _FormError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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

class _InlineFormError extends StatelessWidget {
  const _InlineFormError({required this.message});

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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline,
            color: Theme.of(context).colorScheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formLabel(String value) {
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
  return 'Request options could not be loaded. Check the Django API and retry.';
}
