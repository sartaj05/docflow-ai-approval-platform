import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/compliance_models.dart';
import '../data/compliance_repository.dart';

class CompliancePage extends StatefulWidget {
  const CompliancePage({
    super.key,
    required this.repository,
    required this.canManage,
  });

  final ComplianceRepository repository;
  final bool canManage;

  @override
  State<CompliancePage> createState() => _CompliancePageState();
}

class _CompliancePageState extends State<CompliancePage> {
  late Future<ComplianceWorkspace> _workspaceFuture;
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
              constraints: const BoxConstraints(maxWidth: 1150),
              child: FutureBuilder<ComplianceWorkspace>(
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
                    return _ComplianceError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final workspace = snapshot.data;
                  if (workspace == null) {
                    return const _ComplianceEmpty();
                  }
                  return _WorkspaceContent(
                    workspace: workspace,
                    canManage: widget.canManage,
                    busyAction: _busyAction,
                    onRefresh: _reload,
                    onCreateLegalHold: _createLegalHold,
                    onReleaseLegalHold: _releaseLegalHold,
                    onCreateDsarExport: _createDsarExport,
                    onCreateEvidencePack: _createEvidencePack,
                    onCreateAttestationSchedule: _createAttestationSchedule,
                    onUpdateRetention: _updateRetention,
                    onExportCompliance: _exportCompliance,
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
      // FutureBuilder renders the error state after the refresh completes.
    }
  }

  void _reload() {
    setState(() => _workspaceFuture = widget.repository.fetchWorkspace());
  }

  Future<void> _createLegalHold() async {
    final data = await _showLegalHoldDialog();
    if (data == null) return;
    setState(() => _busyAction = 'create-hold');
    try {
      await widget.repository.createLegalHold(
        name: data['name']! as String,
        reason: data['reason']! as String,
        scope: data['scope']! as String,
        documentRequestId: data['documentRequestId'] as int?,
      );
      if (!mounted) return;
      setState(() {
        _busyAction = null;
        _workspaceFuture = widget.repository.fetchWorkspace();
      });
      _showMessage('Legal hold created.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyAction = null);
      _showError(error);
    }
  }

  Future<void> _updateRetention() async {
    final values = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => const _RetentionPolicyDialog(),
    );
    if (values == null) return;
    setState(() => _busyAction = 'retention');
    try {
      await widget.repository.updateRetentionPolicy(
        retentionDays: values['retentionDays']! as int,
        quarantineRetentionDays: values['quarantineRetentionDays']! as int,
        isActive: values['isActive']! as bool,
      );
      if (!mounted) return;
      setState(() {
        _busyAction = null;
        _workspaceFuture = widget.repository.fetchWorkspace();
      });
      _showMessage('Retention controls updated.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyAction = null);
      _showError(error);
    }
  }

  Future<void> _exportCompliance() async {
    try {
      final response = await widget.repository.downloadComplianceExport();
      final saved = await FilePicker.saveFile(
        fileName: 'compliance-audit-export.csv',
        bytes: response.bodyBytes,
        mimeType: 'text/csv',
      );
      if (!mounted || saved == null) return;
      _showMessage('Compliance export saved.');
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _releaseLegalHold(LegalHold hold) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Release legal hold?'),
        content: Text(
          'Requests covered by “${hold.name}” can be removed by retention jobs after it is released.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Release hold'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busyAction = 'release-${hold.id}');
    try {
      await widget.repository.releaseLegalHold(hold.id);
      if (!mounted) return;
      setState(() {
        _busyAction = null;
        _workspaceFuture = widget.repository.fetchWorkspace();
      });
      _showMessage('Legal hold released.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyAction = null);
      _showError(error);
    }
  }

  Future<void> _createDsarExport() async {
    final email = await _showDsarDialog();
    if (email == null) return;
    setState(() => _busyAction = 'create-dsar');
    try {
      await widget.repository.createDsarExport(email: email);
      if (!mounted) return;
      setState(() {
        _busyAction = null;
        _workspaceFuture = widget.repository.fetchWorkspace();
      });
      _showMessage('Data subject export requested.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyAction = null);
      _showError(error);
    }
  }

  Future<void> _createEvidencePack() async {
    final data = await _showEvidencePackDialog();
    if (data == null) return;
    setState(() => _busyAction = 'create-evidence');
    try {
      await widget.repository.createEvidencePack(
        name: data['name']!,
        periodStart: data['periodStart']!,
        periodEnd: data['periodEnd']!,
      );
      if (!mounted) return;
      setState(() {
        _busyAction = null;
        _workspaceFuture = widget.repository.fetchWorkspace();
      });
      _showMessage('Evidence pack generated.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyAction = null);
      _showError(error);
    }
  }

  Future<void> _createAttestationSchedule() async {
    final data = await _showAttestationScheduleDialog();
    if (data == null) return;
    setState(() => _busyAction = 'create-attestation');
    try {
      await widget.repository.createAttestationSchedule(
        name: data['name']!,
        cadence: data['cadence']!,
        recipientEmails: data['recipientEmails']!
            .split(',')
            .map((email) => email.trim())
            .where((email) => email.isNotEmpty)
            .toList(growable: false),
      );
      if (!mounted) return;
      setState(() {
        _busyAction = null;
        _workspaceFuture = widget.repository.fetchWorkspace();
      });
      _showMessage('Attestation schedule created.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busyAction = null);
      _showError(error);
    }
  }

  Future<Map<String, String>?> _showEvidencePackDialog() {
    final formKey = GlobalKey<FormState>();
    final now = DateTime.now();
    final nameController = TextEditingController();
    final startController = TextEditingController(
      text: _dateString(DateTime(now.year, now.month, 1)),
    );
    final endController = TextEditingController(text: _dateString(now));
    return showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Generate evidence pack'),
        content: SizedBox(
          width: 480,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Pack name',
                      hintText: 'December compliance evidence',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: startController,
                    decoration: const InputDecoration(
                      labelText: 'Period start',
                      hintText: 'YYYY-MM-DD',
                    ),
                    validator: _dateValidator,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: endController,
                    decoration: const InputDecoration(
                      labelText: 'Period end',
                      hintText: 'YYYY-MM-DD',
                    ),
                    validator: _dateValidator,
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
                'periodStart': startController.text.trim(),
                'periodEnd': endController.text.trim(),
              });
            },
            child: const Text('Generate pack'),
          ),
        ],
      ),
    ).whenComplete(() {
      nameController.dispose();
      startController.dispose();
      endController.dispose();
    });
  }

  Future<Map<String, String>?> _showAttestationScheduleDialog() {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final recipientsController = TextEditingController();
    var cadence = 'MONTHLY';
    return showDialog<Map<String, String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create attestation schedule'),
          content: SizedBox(
            width: 480,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameController,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a schedule name.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: cadence,
                    decoration: const InputDecoration(labelText: 'Cadence'),
                    items: const [
                      DropdownMenuItem(value: 'WEEKLY', child: Text('Weekly')),
                      DropdownMenuItem(
                        value: 'MONTHLY',
                        child: Text('Monthly'),
                      ),
                      DropdownMenuItem(
                        value: 'QUARTERLY',
                        child: Text('Quarterly'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => cadence = value);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: recipientsController,
                    decoration: const InputDecoration(
                      labelText: 'Recipient emails',
                      hintText: 'security@example.com, audit@example.com',
                    ),
                    validator: (value) =>
                        value == null ||
                            value
                                .split(',')
                                .map((email) => email.trim())
                                .where((email) => email.isNotEmpty)
                                .isEmpty
                        ? 'Enter at least one email.'
                        : null,
                  ),
                ],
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
                  'cadence': cadence,
                  'recipientEmails': recipientsController.text.trim(),
                });
              },
              child: const Text('Create schedule'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nameController.dispose();
      recipientsController.dispose();
    });
  }

  Future<Map<String, Object?>?> _showLegalHoldDialog() {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final reasonController = TextEditingController();
    final requestController = TextEditingController();
    var scope = 'REQUEST';

    return showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create legal hold'),
          content: SizedBox(
            width: 480,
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
                          ? 'Enter a hold name.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: reasonController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(labelText: 'Reason'),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter a reason.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: scope,
                      decoration: const InputDecoration(labelText: 'Scope'),
                      items: const [
                        DropdownMenuItem(
                          value: 'REQUEST',
                          child: Text('Single request'),
                        ),
                        DropdownMenuItem(
                          value: 'ORGANIZATION',
                          child: Text('Entire organization'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => scope = value);
                      },
                    ),
                    if (scope == 'REQUEST') ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: requestController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Document request ID',
                          helperText: 'Required for a single-request hold.',
                        ),
                        validator: (value) {
                          if (scope != 'REQUEST') return null;
                          final id = int.tryParse(value?.trim() ?? '');
                          return id == null || id <= 0
                              ? 'Enter a valid request ID.'
                              : null;
                        },
                      ),
                    ],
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
                  'reason': reasonController.text.trim(),
                  'scope': scope,
                  'documentRequestId': scope == 'REQUEST'
                      ? int.parse(requestController.text.trim())
                      : null,
                });
              },
              child: const Text('Create hold'),
            ),
          ],
        ),
      ),
    ).whenComplete(() {
      nameController.dispose();
      reasonController.dispose();
      requestController.dispose();
    });
  }

  Future<String?> _showDsarDialog() {
    final formKey = GlobalKey<FormState>();
    final emailController = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Request data export'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: emailController,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Subject email',
              helperText: 'The export includes data held for this user.',
            ),
            validator: (value) {
              final email = value?.trim() ?? '';
              return email.contains('@') ? null : 'Enter a valid email.';
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.pop(context, emailController.text.trim());
              }
            },
            child: const Text('Request export'),
          ),
        ],
      ),
    ).whenComplete(emailController.dispose);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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

class _WorkspaceContent extends StatelessWidget {
  const _WorkspaceContent({
    required this.workspace,
    required this.canManage,
    required this.busyAction,
    required this.onRefresh,
    required this.onCreateLegalHold,
    required this.onReleaseLegalHold,
    required this.onCreateDsarExport,
    required this.onCreateEvidencePack,
    required this.onCreateAttestationSchedule,
    required this.onUpdateRetention,
    required this.onExportCompliance,
  });

  final ComplianceWorkspace workspace;
  final bool canManage;
  final String? busyAction;
  final VoidCallback onRefresh;
  final VoidCallback onCreateLegalHold;
  final ValueChanged<LegalHold> onReleaseLegalHold;
  final VoidCallback onCreateDsarExport;
  final VoidCallback onCreateEvidencePack;
  final VoidCallback onCreateAttestationSchedule;
  final VoidCallback onUpdateRetention;
  final VoidCallback onExportCompliance;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ComplianceHeader(
          canManage: canManage,
          onRefresh: onRefresh,
          onCreateLegalHold: onCreateLegalHold,
          onCreateDsarExport: onCreateDsarExport,
          onExportCompliance: onExportCompliance,
        ),
        const SizedBox(height: 20),
        _SummaryGrid(summary: workspace.summary),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final holds = _LegalHoldsCard(
              holds: workspace.legalHolds,
              canManage: canManage,
              busyAction: busyAction,
              onCreate: onCreateLegalHold,
              onRelease: onReleaseLegalHold,
            );
            final dsar = _DsarCard(
              exports: workspace.dsarExports,
              canManage: canManage,
              busyAction: busyAction,
              onCreate: onCreateDsarExport,
            );
            if (constraints.maxWidth < 760) {
              return Column(
                children: [holds, const SizedBox(height: 16), dsar],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: holds),
                const SizedBox(width: 16),
                Expanded(child: dsar),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        _RequestStatusCard(statuses: workspace.summary.requestsByStatus),
        const SizedBox(height: 20),
        _RetentionPolicyCard(
          policy: workspace.retentionPolicy,
          canManage: canManage,
          busy: busyAction == 'retention',
          onEdit: onUpdateRetention,
        ),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final packs = _EvidencePacksCard(
              packs: workspace.evidencePacks,
              canManage: canManage,
              busy: busyAction == 'create-evidence',
              onCreate: onCreateEvidencePack,
            );
            final schedules = _AttestationSchedulesCard(
              schedules: workspace.attestationSchedules,
              canManage: canManage,
              busy: busyAction == 'create-attestation',
              onCreate: onCreateAttestationSchedule,
            );
            if (constraints.maxWidth < 760) {
              return Column(
                children: [packs, const SizedBox(height: 16), schedules],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: packs),
                const SizedBox(width: 16),
                Expanded(child: schedules),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ComplianceHeader extends StatelessWidget {
  const _ComplianceHeader({
    required this.canManage,
    required this.onRefresh,
    required this.onCreateLegalHold,
    required this.onCreateDsarExport,
    required this.onExportCompliance,
  });

  final bool canManage;
  final VoidCallback onRefresh;
  final VoidCallback onCreateLegalHold;
  final VoidCallback onCreateDsarExport;
  final VoidCallback onExportCompliance;

  @override
  Widget build(BuildContext context) {
    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        IconButton.filledTonal(
          onPressed: onRefresh,
          tooltip: 'Refresh compliance data',
          icon: const Icon(Icons.refresh),
        ),
        OutlinedButton.icon(
          onPressed: onExportCompliance,
          icon: const Icon(Icons.file_download_outlined),
          label: const Text('Export compliance'),
        ),
        if (canManage)
          OutlinedButton.icon(
            onPressed: onCreateLegalHold,
            icon: const Icon(Icons.gavel_outlined),
            label: const Text('Create legal hold'),
          ),
        if (canManage)
          FilledButton.tonalIcon(
            onPressed: onCreateDsarExport,
            icon: const Icon(Icons.privacy_tip_outlined),
            label: const Text('Request data export'),
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Compliance & privacy',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Monitor retention holds, privacy exports, and compliance-related processing work.',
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

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.summary});

  final ComplianceSummary summary;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _MetricData(
        label: 'Active legal holds',
        value: summary.activeLegalHolds,
        icon: Icons.gavel_outlined,
      ),
      _MetricData(
        label: 'Held requests',
        value: summary.heldRequests,
        icon: Icons.lock_clock_outlined,
      ),
      _MetricData(
        label: 'Privacy findings',
        value: summary.privacyFindings,
        icon: Icons.policy_outlined,
      ),
      _MetricData(
        label: 'Pending virus scans',
        value: summary.pendingVirusScans,
        icon: Icons.security_outlined,
      ),
      _MetricData(
        label: 'DSAR pending',
        value: summary.pendingDsarExports,
        icon: Icons.hourglass_top_outlined,
      ),
      _MetricData(
        label: 'DSAR completed',
        value: summary.completedDsarExports,
        icon: Icons.check_circle_outline,
      ),
      _MetricData(
        label: 'DSAR failed',
        value: summary.failedDsarExports,
        icon: Icons.error_outline,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < 500
            ? constraints.maxWidth
            : constraints.maxWidth < 900
            ? (constraints.maxWidth - 16) / 2
            : 205.0;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final card in cards)
              SizedBox(
                width: width,
                child: _MetricCard(data: card),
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
  final int value;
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
                    '${data.value}',
                    style: theme.textTheme.headlineSmall?.copyWith(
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

class _LegalHoldsCard extends StatelessWidget {
  const _LegalHoldsCard({
    required this.holds,
    required this.canManage,
    required this.busyAction,
    required this.onCreate,
    required this.onRelease,
  });

  final List<LegalHold> holds;
  final bool canManage;
  final String? busyAction;
  final VoidCallback onCreate;
  final ValueChanged<LegalHold> onRelease;

  @override
  Widget build(BuildContext context) {
    return _ComplianceCard(
      title: 'Legal holds',
      icon: Icons.gavel_outlined,
      action: canManage
          ? TextButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: const Text('New'),
            )
          : null,
      child: holds.isEmpty
          ? const _CardEmpty(message: 'No legal holds in this organization.')
          : Column(
              children: [
                for (final hold in holds)
                  _LegalHoldTile(
                    hold: hold,
                    canManage: canManage,
                    busy: busyAction == 'release-${hold.id}',
                    onRelease: () => onRelease(hold),
                  ),
              ],
            ),
    );
  }
}

class _LegalHoldTile extends StatelessWidget {
  const _LegalHoldTile({
    required this.hold,
    required this.canManage,
    required this.busy,
    required this.onRelease,
  });

  final LegalHold hold;
  final bool canManage;
  final bool busy;
  final VoidCallback onRelease;

  @override
  Widget build(BuildContext context) {
    final activeColor = hold.isActive
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Theme.of(context).dividerColor),
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    hold.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Chip(
                  label: Text(hold.isActive ? 'Active' : 'Released'),
                  labelStyle: TextStyle(color: activeColor),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(hold.reason),
            const SizedBox(height: 6),
            Text(
              '${_humanize(hold.scope)}${hold.documentRequestId == null ? '' : ' · Request #${hold.documentRequestId}'}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (canManage && hold.isActive)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: busy ? null : onRelease,
                  icon: busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_open_outlined),
                  label: const Text('Release'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DsarCard extends StatelessWidget {
  const _DsarCard({
    required this.exports,
    required this.canManage,
    required this.busyAction,
    required this.onCreate,
  });

  final List<DataSubjectExport> exports;
  final bool canManage;
  final String? busyAction;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return _ComplianceCard(
      title: 'Data subject exports',
      icon: Icons.privacy_tip_outlined,
      action: canManage
          ? TextButton.icon(
              onPressed: busyAction == 'create-dsar' ? null : onCreate,
              icon: busyAction == 'create-dsar'
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add),
              label: const Text('New request'),
            )
          : null,
      child: exports.isEmpty
          ? const _CardEmpty(message: 'No data subject exports requested.')
          : Column(
              children: [for (final item in exports) _DsarTile(item: item)],
            ),
    );
  }
}

class _DsarTile extends StatelessWidget {
  const _DsarTile({required this.item});

  final DataSubjectExport item;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (item.status.toUpperCase()) {
      'COMPLETED' => Theme.of(context).colorScheme.primary,
      'FAILED' => Theme.of(context).colorScheme.error,
      _ => Theme.of(context).colorScheme.tertiary,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: statusColor.withValues(alpha: 0.12),
        child: Icon(Icons.person_search_outlined, color: statusColor),
      ),
      title: Text(
        item.subjectEmail.isEmpty ? 'Unknown subject' : item.subjectEmail,
      ),
      subtitle: Text(
        '${_humanize(item.status)}${item.errorMessage.isEmpty ? '' : ' · ${item.errorMessage}'}',
      ),
      trailing: Text('#${item.id}'),
    );
  }
}

class _RetentionPolicyCard extends StatelessWidget {
  const _RetentionPolicyCard({
    required this.policy,
    required this.canManage,
    required this.busy,
    required this.onEdit,
  });

  final RetentionPolicy policy;
  final bool canManage;
  final bool busy;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return _ComplianceCard(
      title: 'Retention controls',
      icon: Icons.timer_outlined,
      action: canManage
          ? TextButton.icon(
              onPressed: busy ? null : onEdit,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.edit_outlined),
              label: const Text('Edit'),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Document retention: ${policy.retentionDays} days'),
          const SizedBox(height: 6),
          Text('Quarantine retention: ${policy.quarantineRetentionDays} days'),
          const SizedBox(height: 6),
          Text(policy.isActive ? 'Automatic retention purge is active.' : 'Automatic retention purge is paused.'),
        ],
      ),
    );
  }
}

class _RetentionPolicyDialog extends StatefulWidget {
  const _RetentionPolicyDialog();

  @override
  State<_RetentionPolicyDialog> createState() => _RetentionPolicyDialogState();
}

class _RetentionPolicyDialogState extends State<_RetentionPolicyDialog> {
  final _retentionController = TextEditingController(text: '365');
  final _quarantineController = TextEditingController(text: '30');
  bool _active = true;

  @override
  void dispose() {
    _retentionController.dispose();
    _quarantineController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Retention controls'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _retentionController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Document retention days'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _quarantineController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Quarantine retention days'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Automatic purge active'),
            value: _active,
            onChanged: (value) => setState(() => _active = value),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final retentionDays = int.tryParse(_retentionController.text.trim());
            final quarantineDays = int.tryParse(_quarantineController.text.trim());
            if (retentionDays == null || quarantineDays == null || retentionDays < 1 || quarantineDays < 1) return;
            Navigator.pop(context, {
              'retentionDays': retentionDays,
              'quarantineRetentionDays': quarantineDays,
              'isActive': _active,
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EvidencePacksCard extends StatelessWidget {
  const _EvidencePacksCard({
    required this.packs,
    required this.canManage,
    required this.busy,
    required this.onCreate,
  });

  final List<ComplianceEvidencePack> packs;
  final bool canManage;
  final bool busy;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return _ComplianceCard(
      title: 'Evidence packs',
      icon: Icons.inventory_2_outlined,
      action: canManage
          ? TextButton.icon(
              onPressed: busy ? null : onCreate,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add),
              label: const Text('Generate'),
            )
          : null,
      child: packs.isEmpty
          ? const _CardEmpty(message: 'No evidence packs generated yet.')
          : Column(
              children: [
                for (final pack in packs) _EvidencePackTile(pack: pack),
              ],
            ),
    );
  }
}

class _EvidencePackTile extends StatelessWidget {
  const _EvidencePackTile({required this.pack});

  final ComplianceEvidencePack pack;

  @override
  Widget build(BuildContext context) {
    final statusColor = pack.status == 'GENERATED'
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.error;
    final checksum = pack.checksum.length > 12
        ? '${pack.checksum.substring(0, 12)}…'
        : pack.checksum;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: statusColor.withValues(alpha: 0.12),
        child: Icon(Icons.fact_check_outlined, color: statusColor),
      ),
      title: Text(pack.name),
      subtitle: Text(
        '${_humanize(pack.status)} · ${_dateRange(pack.periodStart, pack.periodEnd)}'
        '${checksum.isEmpty ? '' : ' · $checksum'}',
      ),
      trailing: Text('#${pack.id}'),
    );
  }
}

class _AttestationSchedulesCard extends StatelessWidget {
  const _AttestationSchedulesCard({
    required this.schedules,
    required this.canManage,
    required this.busy,
    required this.onCreate,
  });

  final List<ComplianceAttestationSchedule> schedules;
  final bool canManage;
  final bool busy;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    return _ComplianceCard(
      title: 'Attestation schedules',
      icon: Icons.event_repeat_outlined,
      action: canManage
          ? TextButton.icon(
              onPressed: busy ? null : onCreate,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add),
              label: const Text('New'),
            )
          : null,
      child: schedules.isEmpty
          ? const _CardEmpty(message: 'No recurring attestations configured.')
          : Column(
              children: [
                for (final schedule in schedules)
                  _AttestationScheduleTile(schedule: schedule),
              ],
            ),
    );
  }
}

class _AttestationScheduleTile extends StatelessWidget {
  const _AttestationScheduleTile({required this.schedule});

  final ComplianceAttestationSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final statusColor = schedule.isActive
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final recipients = schedule.recipientEmails.isEmpty
        ? 'No recipients'
        : schedule.recipientEmails.join(', ');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: statusColor.withValues(alpha: 0.12),
        child: Icon(Icons.schedule_outlined, color: statusColor),
      ),
      title: Text(schedule.name),
      subtitle: Text(
        '${_humanize(schedule.cadence)} · Next ${_dateLabel(schedule.nextRunAt)}\n$recipients',
      ),
      isThreeLine: true,
      trailing: Chip(label: Text(schedule.isActive ? 'Active' : 'Paused')),
    );
  }
}

class _RequestStatusCard extends StatelessWidget {
  const _RequestStatusCard({required this.statuses});

  final List<ComplianceStatusCount> statuses;

  @override
  Widget build(BuildContext context) {
    return _ComplianceCard(
      title: 'Requests by status',
      icon: Icons.insights_outlined,
      child: statuses.isEmpty
          ? const _CardEmpty(message: 'No request status data available.')
          : Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final item in statuses)
                  Chip(
                    avatar: const Icon(Icons.circle, size: 10),
                    label: Text('${_humanize(item.status)} · ${item.total}'),
                  ),
              ],
            ),
    );
  }
}

class _ComplianceCard extends StatelessWidget {
  const _ComplianceCard({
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
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Text(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _ComplianceError extends StatelessWidget {
  const _ComplianceError({required this.message, required this.onRetry});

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

class _ComplianceEmpty extends StatelessWidget {
  const _ComplianceEmpty();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: Text('Compliance data is unavailable.')),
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

String? _dateValidator(String? value) {
  return DateTime.tryParse(value?.trim() ?? '') == null
      ? 'Use a valid date in YYYY-MM-DD format.'
      : null;
}

String _dateString(DateTime date) {
  return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}

String _dateLabel(DateTime? date) {
  return date == null ? 'Not scheduled' : _dateString(date);
}

String _dateRange(DateTime? start, DateTime? end) {
  return '${_dateLabel(start)} to ${_dateLabel(end)}';
}

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
