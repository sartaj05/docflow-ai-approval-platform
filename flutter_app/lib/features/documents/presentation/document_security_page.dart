import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/document_security_models.dart';
import '../data/document_security_repository.dart';

class DocumentSecurityPage extends StatefulWidget {
  const DocumentSecurityPage({
    super.key,
    required this.repository,
    required this.canManage,
  });

  final DocumentSecurityRepository repository;
  final bool canManage;

  @override
  State<DocumentSecurityPage> createState() => _DocumentSecurityPageState();
}

class _DocumentSecurityPageState extends State<DocumentSecurityPage> {
  late Future<DocumentSecurityPolicy> _policyFuture;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _policyFuture = widget.repository.fetchPolicy();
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
              constraints: const BoxConstraints(maxWidth: 1000),
              child: FutureBuilder<DocumentSecurityPolicy>(
                future: _policyFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 320,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _SecurityError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final policy = snapshot.data;
                  if (policy == null) return const _SecurityEmpty();
                  return _PolicyContent(
                    policy: policy,
                    canManage: widget.canManage,
                    saving: _saving,
                    onSave: _save,
                    onRefresh: _reload,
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
    final future = widget.repository.fetchPolicy();
    setState(() => _policyFuture = future);
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the error state after refresh completes.
    }
  }

  void _reload() {
    setState(() => _policyFuture = widget.repository.fetchPolicy());
  }

  Future<void> _save(DocumentSecurityDraft draft) async {
    setState(() => _saving = true);
    try {
      final policy = await widget.repository.updatePolicy(
        watermarkEnabled: draft.watermarkEnabled,
        watermarkText: draft.watermarkText,
        requireDlpScan: draft.requireDlpScan,
        blockDownloadOnDlp: draft.blockDownloadOnDlp,
        allowedDownloadRoles: draft.allowedDownloadRoles,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _policyFuture = Future.value(policy);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Document security policy saved.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

class DocumentSecurityDraft {
  const DocumentSecurityDraft({
    required this.watermarkEnabled,
    required this.watermarkText,
    required this.requireDlpScan,
    required this.blockDownloadOnDlp,
    required this.allowedDownloadRoles,
  });

  final bool watermarkEnabled;
  final String watermarkText;
  final bool requireDlpScan;
  final bool blockDownloadOnDlp;
  final List<String> allowedDownloadRoles;
}

class _PolicyContent extends StatelessWidget {
  const _PolicyContent({
    required this.policy,
    required this.canManage,
    required this.saving,
    required this.onSave,
    required this.onRefresh,
  });

  final DocumentSecurityPolicy policy;
  final bool canManage;
  final bool saving;
  final ValueChanged<DocumentSecurityDraft> onSave;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SecurityHeader(canManage: canManage, onRefresh: onRefresh),
        const SizedBox(height: 20),
        _SecuritySummary(policy: policy),
        const SizedBox(height: 20),
        _PolicyCard(
          policy: policy,
          canManage: canManage,
          saving: saving,
          onSave: onSave,
        ),
        const SizedBox(height: 20),
        _RoleExplanation(),
      ],
    );
  }
}

class _SecurityHeader extends StatelessWidget {
  const _SecurityHeader({required this.canManage, required this.onRefresh});

  final bool canManage;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Document security',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Control watermarking, DLP requirements, and who can download protected documents.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
        final actions = Wrap(
          spacing: 8,
          children: [
            Chip(
              avatar: Icon(
                canManage
                    ? Icons.admin_panel_settings_outlined
                    : Icons.visibility_outlined,
                size: 18,
              ),
              label: Text(canManage ? 'Admin controls' : 'Read-only'),
            ),
            IconButton.filledTonal(
              onPressed: onRefresh,
              tooltip: 'Refresh security policy',
              icon: const Icon(Icons.refresh),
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

class _SecuritySummary extends StatelessWidget {
  const _SecuritySummary({required this.policy});

  final DocumentSecurityPolicy policy;

  @override
  Widget build(BuildContext context) {
    final metrics = [
      _MetricData(
        label: 'Watermarking',
        value: policy.watermarkEnabled ? 'Enabled' : 'Off',
        icon: Icons.branding_watermark_outlined,
      ),
      _MetricData(
        label: 'DLP before download',
        value: policy.requireDlpScan ? 'Required' : 'Optional',
        icon: Icons.policy_outlined,
      ),
      _MetricData(
        label: 'Block findings',
        value: policy.blockDownloadOnDlp ? 'Enabled' : 'Off',
        icon: Icons.block_outlined,
      ),
      _MetricData(
        label: 'Allowed roles',
        value: policy.allowedDownloadRoles.isEmpty
            ? 'All roles'
            : '${policy.allowedDownloadRoles.length}',
        icon: Icons.groups_outlined,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < 500
            ? constraints.maxWidth
            : constraints.maxWidth < 900
            ? (constraints.maxWidth - 16) / 2
            : 238.0;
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

class _PolicyCard extends StatefulWidget {
  const _PolicyCard({
    required this.policy,
    required this.canManage,
    required this.saving,
    required this.onSave,
  });

  final DocumentSecurityPolicy policy;
  final bool canManage;
  final bool saving;
  final ValueChanged<DocumentSecurityDraft> onSave;

  @override
  State<_PolicyCard> createState() => _PolicyCardState();
}

class _PolicyCardState extends State<_PolicyCard> {
  static const _roles = [
    'ORG_ADMIN',
    'DEPARTMENT_HEAD',
    'APPROVER',
    'STAFF',
    'AUDITOR',
  ];

  late final TextEditingController _watermarkController;
  late bool _watermarkEnabled;
  late bool _requireDlpScan;
  late bool _blockDownloadOnDlp;
  late Set<String> _allowedRoles;

  @override
  void initState() {
    super.initState();
    _watermarkController = TextEditingController(
      text: widget.policy.watermarkText,
    );
    _watermarkEnabled = widget.policy.watermarkEnabled;
    _requireDlpScan = widget.policy.requireDlpScan;
    _blockDownloadOnDlp = widget.policy.blockDownloadOnDlp;
    _allowedRoles = widget.policy.allowedDownloadRoles.toSet();
  }

  @override
  void dispose() {
    _watermarkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _SecurityCard(
      title: 'Download policy',
      icon: Icons.rule_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _watermarkEnabled,
            title: const Text('Watermark downloaded documents'),
            onChanged: widget.canManage
                ? (value) => setState(() => _watermarkEnabled = value)
                : null,
          ),
          TextField(
            controller: _watermarkController,
            enabled: widget.canManage,
            decoration: const InputDecoration(
              labelText: 'Watermark text',
              helperText: 'Supports {organization}, {user}, and {filename}.',
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _requireDlpScan,
            title: const Text('Require DLP scan before download'),
            onChanged: widget.canManage
                ? (value) => setState(() => _requireDlpScan = value)
                : null,
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _blockDownloadOnDlp,
            title: const Text('Block downloads with DLP findings'),
            onChanged: widget.canManage
                ? (value) => setState(() => _blockDownloadOnDlp = value)
                : null,
          ),
          const SizedBox(height: 8),
          Text(
            'Allowed download roles',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final role in _roles)
                FilterChip(
                  label: Text(_humanize(role)),
                  selected: _allowedRoles.contains(role),
                  onSelected: widget.canManage
                      ? (selected) => setState(() {
                          if (selected) {
                            _allowedRoles.add(role);
                          } else {
                            _allowedRoles.remove(role);
                          }
                        })
                      : null,
                ),
            ],
          ),
          if (_allowedRoles.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'No role restriction is configured; all authorized roles may download.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (widget.canManage) ...[
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: widget.saving ? null : _save,
                icon: widget.saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('Save policy'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _save() {
    widget.onSave(
      DocumentSecurityDraft(
        watermarkEnabled: _watermarkEnabled,
        watermarkText: _watermarkController.text.trim(),
        requireDlpScan: _requireDlpScan,
        blockDownloadOnDlp: _blockDownloadOnDlp,
        allowedDownloadRoles: _allowedRoles.toList()..sort(),
      ),
    );
  }
}

class _RoleExplanation extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _SecurityCard(
      title: 'How protected downloads work',
      icon: Icons.info_outline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text(
            '• Downloads require an authenticated, authorized workspace member.',
          ),
          SizedBox(height: 8),
          Text('• Antivirus status is checked before a file is served.'),
          SizedBox(height: 8),
          Text('• DLP findings can block a download according to this policy.'),
          SizedBox(height: 8),
          Text(
            '• Watermarks are generated server-side for the requesting user.',
          ),
        ],
      ),
    );
  }
}

class _SecurityCard extends StatelessWidget {
  const _SecurityCard({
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

class _SecurityError extends StatelessWidget {
  const _SecurityError({required this.message, required this.onRetry});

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

class _SecurityEmpty extends StatelessWidget {
  const _SecurityEmpty();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: Text('Document security policy is unavailable.')),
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
