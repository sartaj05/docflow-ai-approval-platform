import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/ai_governance_models.dart';
import '../data/ai_governance_repository.dart';

class AIGovernancePage extends StatefulWidget {
  const AIGovernancePage({
    super.key,
    required this.repository,
    required this.canManage,
  });

  final AIGovernanceRepository repository;
  final bool canManage;

  @override
  State<AIGovernancePage> createState() => _AIGovernancePageState();
}

class _AIGovernancePageState extends State<AIGovernancePage> {
  late Future<AIGovernanceWorkspace> _workspaceFuture;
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
              constraints: const BoxConstraints(maxWidth: 1180),
              child: FutureBuilder<AIGovernanceWorkspace>(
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
                    return _GovernanceError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final workspace = snapshot.data;
                  if (workspace == null) {
                    return const _GovernanceEmpty();
                  }
                  return _WorkspaceContent(
                    workspace: workspace,
                    canManage: widget.canManage,
                    busyAction: _busyAction,
                    onRefresh: _reload,
                    onCreatePrompt: _createPrompt,
                    onCreateModel: _createModel,
                    onReview: _submitFeedback,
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
      // FutureBuilder renders the error state after refresh completes.
    }
  }

  void _reload() {
    setState(() => _workspaceFuture = widget.repository.fetchWorkspace());
  }

  Future<void> _createPrompt() async {
    final data = await _showPromptDialog();
    if (data == null) return;
    setState(() => _busyAction = 'prompt');
    try {
      await widget.repository.createPrompt(
        name: data['name']! as String,
        systemPrompt: data['systemPrompt']! as String,
        isActive: data['isActive']! as bool,
      );
      _finishMutation('Prompt template created.');
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _createModel(List<AIPromptTemplate> prompts) async {
    final data = await _showModelDialog(prompts);
    if (data == null) return;
    setState(() => _busyAction = 'model');
    try {
      await widget.repository.createModel(
        provider: data['provider']! as String,
        modelName: data['modelName']! as String,
        promptId: data['promptId'] as int?,
        temperature: data['temperature']! as double,
        isActive: data['isActive']! as bool,
      );
      _finishMutation('AI model configuration created.');
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _submitFeedback(AIEvaluationRun evaluation) async {
    final data = await _showFeedbackDialog(evaluation);
    if (data == null) return;
    setState(() => _busyAction = 'evaluation-${evaluation.id}');
    try {
      await widget.repository.submitFeedback(
        evaluationId: evaluation.id,
        score: data['score'] as double?,
        feedback: data['feedback']! as String,
        feedbackLabel: data['feedbackLabel']! as String,
        expectedCategory: data['expectedCategory']! as String,
        expectedRiskLevel: data['expectedRiskLevel']! as String,
      );
      _finishMutation('Evaluation feedback saved.');
    } catch (error) {
      _failMutation(error);
    }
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

  Future<Map<String, Object?>?> _showPromptDialog() {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final promptController = TextEditingController();
    var isActive = false;
    return showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create prompt template'),
          content: SizedBox(
            width: 520,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: nameController,
                      autofocus: true,
                      decoration: const InputDecoration(labelText: 'Name'),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a template name.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: promptController,
                      minLines: 5,
                      maxLines: 10,
                      decoration: const InputDecoration(
                        labelText: 'System prompt',
                        alignLabelWithHint: true,
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter the system prompt.'
                          : null,
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: isActive,
                      title: const Text('Activate immediately'),
                      onChanged: (value) {
                        setDialogState(() => isActive = value ?? false);
                      },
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
                Navigator.pop(context, {
                  'name': nameController.text.trim(),
                  'systemPrompt': promptController.text.trim(),
                  'isActive': isActive,
                });
              },
              child: const Text('Create template'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nameController.dispose();
      promptController.dispose();
    });
  }

  Future<Map<String, Object?>?> _showModelDialog(
    List<AIPromptTemplate> prompts,
  ) {
    final formKey = GlobalKey<FormState>();
    final providerController = TextEditingController(text: 'docflow');
    final modelController = TextEditingController();
    final temperatureController = TextEditingController(text: '0');
    var promptId = prompts.where((prompt) => prompt.isActive).firstOrNull?.id;
    var isActive = false;
    return showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add AI model configuration'),
          content: SizedBox(
            width: 520,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: providerController,
                      decoration: const InputDecoration(labelText: 'Provider'),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a provider.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: modelController,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: 'Model name',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a model name.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: temperatureController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Temperature',
                        helperText: 'Use a value from 0 to 2.',
                      ),
                      validator: (value) {
                        final temperature = double.tryParse(
                          value?.trim() ?? '',
                        );
                        return temperature == null ||
                                temperature < 0 ||
                                temperature > 2
                            ? 'Enter a number from 0 to 2.'
                            : null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int?>(
                      initialValue: promptId,
                      decoration: const InputDecoration(
                        labelText: 'Prompt template (optional)',
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('No prompt template'),
                        ),
                        for (final prompt in prompts)
                          DropdownMenuItem<int?>(
                            value: prompt.id,
                            child: Text('${prompt.name} v${prompt.version}'),
                          ),
                      ],
                      onChanged: (value) {
                        setDialogState(() => promptId = value);
                      },
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: isActive,
                      title: const Text('Activate immediately'),
                      onChanged: (value) {
                        setDialogState(() => isActive = value ?? false);
                      },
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
                Navigator.pop(context, {
                  'provider': providerController.text.trim(),
                  'modelName': modelController.text.trim(),
                  'promptId': promptId,
                  'temperature': double.parse(
                    temperatureController.text.trim(),
                  ),
                  'isActive': isActive,
                });
              },
              child: const Text('Create model'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      providerController.dispose();
      modelController.dispose();
      temperatureController.dispose();
    });
  }

  Future<Map<String, Object?>?> _showFeedbackDialog(
    AIEvaluationRun evaluation,
  ) {
    final formKey = GlobalKey<FormState>();
    final scoreController = TextEditingController(
      text: evaluation.score?.toString() ?? '',
    );
    final feedbackController = TextEditingController(text: evaluation.feedback);
    final labelController = TextEditingController(
      text: evaluation.feedbackLabel,
    );
    final categoryController = TextEditingController(
      text: evaluation.expectedCategory,
    );
    final riskController = TextEditingController(
      text: evaluation.expectedRiskLevel,
    );
    return showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Review evaluation #${evaluation.id}'),
        content: SizedBox(
          width: 520,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${evaluation.modelVersion.isEmpty ? 'Unknown model' : evaluation.modelVersion} · ${evaluation.promptVersion.isEmpty ? 'No prompt version' : evaluation.promptVersion}',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: scoreController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Score (optional)',
                      helperText: 'Use a value from 0 to 1.',
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) return null;
                      final score = double.tryParse(value.trim());
                      return score == null || score < 0 || score > 1
                          ? 'Enter a number from 0 to 1.'
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: feedbackController,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Feedback'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: labelController,
                    decoration: const InputDecoration(
                      labelText: 'Feedback label',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: categoryController,
                    decoration: const InputDecoration(
                      labelText: 'Expected category',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: riskController,
                    decoration: const InputDecoration(
                      labelText: 'Expected risk level',
                    ),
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
              final score = scoreController.text.trim();
              Navigator.pop(context, {
                'score': score.isEmpty ? null : double.parse(score),
                'feedback': feedbackController.text.trim(),
                'feedbackLabel': labelController.text.trim(),
                'expectedCategory': categoryController.text.trim(),
                'expectedRiskLevel': riskController.text.trim(),
              });
            },
            child: const Text('Save feedback'),
          ),
        ],
      ),
    ).whenComplete(() {
      scoreController.dispose();
      feedbackController.dispose();
      labelController.dispose();
      categoryController.dispose();
      riskController.dispose();
    });
  }
}

class _WorkspaceContent extends StatelessWidget {
  const _WorkspaceContent({
    required this.workspace,
    required this.canManage,
    required this.busyAction,
    required this.onRefresh,
    required this.onCreatePrompt,
    required this.onCreateModel,
    required this.onReview,
  });

  final AIGovernanceWorkspace workspace;
  final bool canManage;
  final String? busyAction;
  final VoidCallback onRefresh;
  final VoidCallback onCreatePrompt;
  final ValueChanged<List<AIPromptTemplate>> onCreateModel;
  final ValueChanged<AIEvaluationRun> onReview;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _GovernanceHeader(
          canManage: canManage,
          busyAction: busyAction,
          onRefresh: onRefresh,
          onCreatePrompt: onCreatePrompt,
          onCreateModel: () => onCreateModel(workspace.prompts),
        ),
        const SizedBox(height: 20),
        _GovernanceSummary(workspace: workspace),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final configurations = _ConfigurationsCard(
              prompts: workspace.prompts,
              models: workspace.models,
            );
            final drift = _DriftCard(drift: workspace.drift);
            if (constraints.maxWidth < 780) {
              return Column(
                children: [configurations, const SizedBox(height: 16), drift],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: configurations),
                const SizedBox(width: 16),
                Expanded(child: drift),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        _EvaluationsCard(
          evaluations: workspace.evaluations,
          canManage: canManage,
          busyAction: busyAction,
          onReview: onReview,
        ),
      ],
    );
  }
}

class _GovernanceHeader extends StatelessWidget {
  const _GovernanceHeader({
    required this.canManage,
    required this.busyAction,
    required this.onRefresh,
    required this.onCreatePrompt,
    required this.onCreateModel,
  });

  final bool canManage;
  final String? busyAction;
  final VoidCallback onRefresh;
  final VoidCallback onCreatePrompt;
  final VoidCallback onCreateModel;

  @override
  Widget build(BuildContext context) {
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        IconButton.filledTonal(
          onPressed: onRefresh,
          tooltip: 'Refresh AI governance',
          icon: const Icon(Icons.refresh),
        ),
        if (canManage)
          OutlinedButton.icon(
            onPressed: busyAction == 'prompt' ? null : onCreatePrompt,
            icon: const Icon(Icons.psychology_outlined),
            label: const Text('New prompt'),
          ),
        if (canManage)
          FilledButton.tonalIcon(
            onPressed: busyAction == 'model' ? null : onCreateModel,
            icon: const Icon(Icons.memory_outlined),
            label: const Text('Add model'),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'AI governance',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Manage model and prompt versions, review evaluation quality, and monitor drift.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
        if (constraints.maxWidth < 700) {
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

class _GovernanceSummary extends StatelessWidget {
  const _GovernanceSummary({required this.workspace});

  final AIGovernanceWorkspace workspace;

  @override
  Widget build(BuildContext context) {
    final activeModel = workspace.models
        .where((model) => model.isActive)
        .firstOrNull;
    final drift = workspace.drift;
    final metrics = [
      _MetricData(
        label: 'Active model',
        value: activeModel == null
            ? 'None'
            : '${activeModel.provider}/${activeModel.modelName}',
        icon: Icons.memory_outlined,
      ),
      _MetricData(
        label: 'Prompt templates',
        value: '${workspace.prompts.length}',
        icon: Icons.psychology_outlined,
      ),
      _MetricData(
        label: 'Evaluations',
        value: '${drift.evaluationCount}',
        icon: Icons.fact_check_outlined,
      ),
      _MetricData(
        label: 'Reviewed',
        value: '${drift.reviewedCount}',
        icon: Icons.rate_review_outlined,
      ),
      _MetricData(
        label: 'Disagreement rate',
        value: '${(drift.disagreementRate * 100).toStringAsFixed(1)}%',
        icon: Icons.warning_amber_outlined,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < 500
            ? constraints.maxWidth
            : constraints.maxWidth < 900
            ? (constraints.maxWidth - 16) / 2
            : 218.0;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final metric in metrics)
              SizedBox(
                width: width,
                child: _MetricCard(data: metric),
              ),
          ],
        );
      },
    );
  }
}

class _MetricData {
  const _MetricData({
    required this.label,
    required this.value,
    required this.icon,
  });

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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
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

class _ConfigurationsCard extends StatelessWidget {
  const _ConfigurationsCard({required this.prompts, required this.models});

  final List<AIPromptTemplate> prompts;
  final List<AIModelConfig> models;

  @override
  Widget build(BuildContext context) {
    return _GovernanceCard(
      title: 'Configurations',
      icon: Icons.tune_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Prompt templates',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (prompts.isEmpty)
            const _CardEmpty(message: 'No prompt templates configured.')
          else
            for (final prompt in prompts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  prompt.isActive
                      ? Icons.check_circle_outline
                      : Icons.circle_outlined,
                ),
                title: Text('${prompt.name} v${prompt.version}'),
                subtitle: Text(
                  prompt.isActive
                      ? 'Active prompt version'
                      : 'Inactive prompt version',
                ),
              ),
          const Divider(height: 24),
          Text(
            'Model configurations',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          if (models.isEmpty)
            const _CardEmpty(message: 'No model configurations configured.')
          else
            for (final model in models)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(
                  model.isActive
                      ? Icons.check_circle_outline
                      : Icons.circle_outlined,
                ),
                title: Text('${model.provider}/${model.modelName}'),
                subtitle: Text(
                  'Temperature ${model.temperature.toStringAsFixed(2)}${model.promptId == null ? '' : ' · Prompt #${model.promptId}'}',
                ),
              ),
        ],
      ),
    );
  }
}

class _DriftCard extends StatelessWidget {
  const _DriftCard({required this.drift});

  final AIModelDrift drift;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final disagreement = drift.disagreementRate;
    final score = drift.averageScore;
    return _GovernanceCard(
      title: 'Model drift',
      icon: Icons.insights_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            drift.modelVersion.isEmpty
                ? 'No model version selected'
                : drift.modelVersion,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          _DriftRow(
            label: 'Evaluation count',
            value: '${drift.evaluationCount}',
          ),
          _DriftRow(label: 'Reviewed count', value: '${drift.reviewedCount}'),
          _DriftRow(
            label: 'Disagreements',
            value: '${drift.disagreementCount}',
          ),
          _DriftRow(
            label: 'Disagreement rate',
            value: '${(disagreement * 100).toStringAsFixed(1)}%',
          ),
          _DriftRow(
            label: 'Average score',
            value: score == null ? 'Not available' : score.toStringAsFixed(2),
          ),
          const SizedBox(height: 14),
          LinearProgressIndicator(value: disagreement.clamp(0, 1)),
          const SizedBox(height: 8),
          Text(
            'Higher disagreement indicates that reviewed results differ more often from the model output.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _DriftRow extends StatelessWidget {
  const _DriftRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _EvaluationsCard extends StatelessWidget {
  const _EvaluationsCard({
    required this.evaluations,
    required this.canManage,
    required this.busyAction,
    required this.onReview,
  });

  final List<AIEvaluationRun> evaluations;
  final bool canManage;
  final String? busyAction;
  final ValueChanged<AIEvaluationRun> onReview;

  @override
  Widget build(BuildContext context) {
    return _GovernanceCard(
      title: 'Evaluation runs',
      icon: Icons.fact_check_outlined,
      child: evaluations.isEmpty
          ? const _CardEmpty(message: 'No AI evaluations have been recorded.')
          : Column(
              children: [
                for (final evaluation in evaluations)
                  _EvaluationTile(
                    evaluation: evaluation,
                    canManage: canManage,
                    busy: busyAction == 'evaluation-${evaluation.id}',
                    onReview: () => onReview(evaluation),
                  ),
              ],
            ),
    );
  }
}

class _EvaluationTile extends StatelessWidget {
  const _EvaluationTile({
    required this.evaluation,
    required this.canManage,
    required this.busy,
    required this.onReview,
  });

  final AIEvaluationRun evaluation;
  final bool canManage;
  final bool busy;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final isReviewed = evaluation.status.toUpperCase() == 'REVIEWED';
    final color = isReviewed
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.tertiary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Evaluation #${evaluation.id} · Attachment #${evaluation.attachmentId}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${evaluation.modelVersion.isEmpty ? 'Unknown model' : evaluation.modelVersion} · ${evaluation.promptVersion.isEmpty ? 'No prompt version' : evaluation.promptVersion}',
                ),
                const SizedBox(height: 6),
                Text(
                  'Score: ${evaluation.score == null ? 'Not scored' : evaluation.score!.toStringAsFixed(2)}${evaluation.isCorrect == null ? '' : ' · ${evaluation.isCorrect! ? 'Correct' : 'Needs correction'}'}',
                  style: TextStyle(color: color),
                ),
              ],
            );
            final action = canManage
                ? TextButton.icon(
                    onPressed: busy ? null : onReview,
                    icon: busy
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            isReviewed
                                ? Icons.edit_note_outlined
                                : Icons.rate_review_outlined,
                          ),
                    label: Text(isReviewed ? 'Edit feedback' : 'Review'),
                  )
                : null;
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [details, if (action case final Widget value) value],
              );
            }
            return Row(
              children: [
                Expanded(child: details),
                if (action case final Widget value) value,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _GovernanceCard extends StatelessWidget {
  const _GovernanceCard({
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

class _GovernanceError extends StatelessWidget {
  const _GovernanceError({required this.message, required this.onRetry});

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

class _GovernanceEmpty extends StatelessWidget {
  const _GovernanceEmpty();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: Text('AI governance data is unavailable.')),
      ),
    );
  }
}

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
