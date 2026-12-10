import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/platform_models.dart';
import '../data/platform_repository.dart';

class PlatformPage extends StatefulWidget {
  const PlatformPage({super.key, required this.repository});

  final PlatformRepository repository;

  @override
  State<PlatformPage> createState() => _PlatformPageState();
}

class _PlatformPageState extends State<PlatformPage> {
  late Future<PlatformWorkspace> _workspaceFuture;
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
              child: FutureBuilder<PlatformWorkspace>(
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
                    return _PlatformError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final workspace = snapshot.data;
                  if (workspace == null) return const _PlatformEmpty();
                  return _WorkspaceContent(
                    workspace: workspace,
                    busyAction: _busyAction,
                    onRefresh: _reload,
                    onSaveFlag: _saveFlag,
                    onSaveSettings: _saveSettings,
                    onRotateKey: _rotateKey,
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

  Future<void> _saveFlag(FeatureFlagDraft draft) async {
    setState(() => _busyAction = 'flag');
    try {
      await widget.repository.saveFeatureFlag(
        key: draft.key,
        enabled: draft.enabled,
        config: draft.config,
      );
      _finishMutation('Feature flag saved.');
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _saveSettings(PlatformSettingsDraft draft) async {
    setState(() => _busyAction = 'settings');
    try {
      await widget.repository.updateSettings(
        maintenanceEnabled: draft.maintenanceEnabled,
        maintenanceMessage: draft.maintenanceMessage,
        apiRateLimitPerMinute: draft.apiRateLimitPerMinute,
      );
      _finishMutation('Platform settings saved.');
    } catch (error) {
      _failMutation(error);
    }
  }

  Future<void> _rotateKey() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rotate encryption key?'),
        content: const Text(
          'Newly encrypted values will use a new tenant key. Existing values remain decryptable through key metadata retained by the server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Rotate key'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busyAction = 'key');
    try {
      await widget.repository.rotateEncryptionKey();
      _finishMutation('Encryption key rotated.');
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
}

class FeatureFlagDraft {
  const FeatureFlagDraft({
    required this.key,
    required this.enabled,
    required this.config,
  });

  final String key;
  final bool enabled;
  final Map<String, dynamic> config;
}

class PlatformSettingsDraft {
  const PlatformSettingsDraft({
    required this.maintenanceEnabled,
    required this.maintenanceMessage,
    required this.apiRateLimitPerMinute,
  });

  final bool maintenanceEnabled;
  final String maintenanceMessage;
  final int apiRateLimitPerMinute;
}

class _WorkspaceContent extends StatelessWidget {
  const _WorkspaceContent({
    required this.workspace,
    required this.busyAction,
    required this.onRefresh,
    required this.onSaveFlag,
    required this.onSaveSettings,
    required this.onRotateKey,
  });

  final PlatformWorkspace workspace;
  final String? busyAction;
  final VoidCallback onRefresh;
  final ValueChanged<FeatureFlagDraft> onSaveFlag;
  final ValueChanged<PlatformSettingsDraft> onSaveSettings;
  final VoidCallback onRotateKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PlatformHeader(onRefresh: onRefresh),
        const SizedBox(height: 20),
        _PlatformSummary(workspace: workspace),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final settings = _SettingsCard(
              settings: workspace.settings,
              saving: busyAction == 'settings',
              onSave: onSaveSettings,
            );
            final flags = _FlagsCard(
              flags: workspace.flags,
              saving: busyAction == 'flag',
              onSave: onSaveFlag,
            );
            if (constraints.maxWidth < 780) {
              return Column(
                children: [settings, const SizedBox(height: 16), flags],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: settings),
                const SizedBox(width: 16),
                Expanded(child: flags),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        _KeysCard(
          keys: workspace.encryptionKeys,
          rotating: busyAction == 'key',
          onRotate: onRotateKey,
        ),
      ],
    );
  }
}

class _PlatformHeader extends StatelessWidget {
  const _PlatformHeader({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Platform controls',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Manage organization feature flags, maintenance behavior, rate limits, and encryption-key rotation.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        );
        final actions = IconButton.filledTonal(
          onPressed: onRefresh,
          tooltip: 'Refresh platform controls',
          icon: const Icon(Icons.refresh),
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

class _PlatformSummary extends StatelessWidget {
  const _PlatformSummary({required this.workspace});

  final PlatformWorkspace workspace;

  @override
  Widget build(BuildContext context) {
    final activeKey = workspace.encryptionKeys
        .where((key) => key.isActive)
        .firstOrNull;
    final metrics = [
      _MetricData(
        label: 'Enabled flags',
        value:
            '${workspace.flags.where((flag) => flag.enabled).length}/${workspace.flags.length}',
        icon: Icons.flag_outlined,
      ),
      _MetricData(
        label: 'Maintenance',
        value: workspace.settings.maintenanceEnabled ? 'Enabled' : 'Off',
        icon: Icons.build_circle_outlined,
      ),
      _MetricData(
        label: 'Rate limit',
        value: '${workspace.settings.apiRateLimitPerMinute}/min',
        icon: Icons.speed_outlined,
      ),
      _MetricData(
        label: 'Active key',
        value: activeKey == null ? 'None' : 'v${activeKey.version}',
        icon: Icons.key_outlined,
      ),
    ];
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

class _SettingsCard extends StatefulWidget {
  const _SettingsCard({
    required this.settings,
    required this.saving,
    required this.onSave,
  });

  final PlatformSettings settings;
  final bool saving;
  final ValueChanged<PlatformSettingsDraft> onSave;

  @override
  State<_SettingsCard> createState() => _SettingsCardState();
}

class _SettingsCardState extends State<_SettingsCard> {
  late final TextEditingController _messageController;
  late final TextEditingController _rateController;
  late bool _maintenanceEnabled;

  @override
  void initState() {
    super.initState();
    _messageController = TextEditingController(
      text: widget.settings.maintenanceMessage,
    );
    _rateController = TextEditingController(
      text: '${widget.settings.apiRateLimitPerMinute}',
    );
    _maintenanceEnabled = widget.settings.maintenanceEnabled;
  }

  @override
  void dispose() {
    _messageController.dispose();
    _rateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _PlatformCard(
      title: 'Workspace settings',
      icon: Icons.settings_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _maintenanceEnabled,
            title: const Text('Maintenance mode'),
            subtitle: const Text(
              'Blocks regular workspace requests while enabled.',
            ),
            onChanged: (value) => setState(() => _maintenanceEnabled = value),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _messageController,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(labelText: 'Maintenance message'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rateController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'API rate limit per minute',
              helperText: 'Allowed range: 1 to 10,000 requests per minute.',
            ),
          ),
          const SizedBox(height: 14),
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
              label: const Text('Save settings'),
            ),
          ),
        ],
      ),
    );
  }

  void _save() {
    final rate = int.tryParse(_rateController.text.trim());
    if (rate == null || rate < 1 || rate > 10000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rate limit must be between 1 and 10,000.'),
        ),
      );
      return;
    }
    widget.onSave(
      PlatformSettingsDraft(
        maintenanceEnabled: _maintenanceEnabled,
        maintenanceMessage: _messageController.text.trim(),
        apiRateLimitPerMinute: rate,
      ),
    );
  }
}

class _FlagsCard extends StatelessWidget {
  const _FlagsCard({
    required this.flags,
    required this.saving,
    required this.onSave,
  });

  final List<FeatureFlag> flags;
  final bool saving;
  final ValueChanged<FeatureFlagDraft> onSave;

  @override
  Widget build(BuildContext context) {
    return _PlatformCard(
      title: 'Feature flags',
      icon: Icons.flag_outlined,
      action: TextButton.icon(
        onPressed: saving ? null : () => _openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('New'),
      ),
      child: flags.isEmpty
          ? const _CardEmpty(
              message: 'No organization feature flags configured.',
            )
          : Column(
              children: [
                for (final flag in flags)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      flag.enabled
                          ? Icons.toggle_on_outlined
                          : Icons.toggle_off_outlined,
                      color: flag.enabled
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    title: Text(flag.key),
                    subtitle: Text(
                      flag.enabled
                          ? 'Enabled · ${_configSummary(flag.config)}'
                          : 'Disabled',
                    ),
                    trailing: IconButton(
                      tooltip: 'Edit ${flag.key}',
                      onPressed: saving
                          ? null
                          : () => _openEditor(context, flag),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _openEditor(BuildContext context, [FeatureFlag? flag]) async {
    final draft = await _showFlagDialog(context, flag);
    if (draft != null) onSave(draft);
  }
}

Future<FeatureFlagDraft?> _showFlagDialog(
  BuildContext context,
  FeatureFlag? flag,
) {
  final formKey = GlobalKey<FormState>();
  final keyController = TextEditingController(text: flag?.key ?? '');
  final configController = TextEditingController(
    text: flag == null
        ? '{}'
        : const JsonEncoder.withIndent('  ').convert(flag.config),
  );
  var enabled = flag?.enabled ?? false;
  return showDialog<FeatureFlagDraft>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: Text(flag == null ? 'Create feature flag' : 'Edit feature flag'),
        content: SizedBox(
          width: 520,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: keyController,
                    autofocus: flag == null,
                    readOnly: flag != null,
                    decoration: const InputDecoration(labelText: 'Flag key'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter a flag key.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: configController,
                    minLines: 5,
                    maxLines: 10,
                    decoration: const InputDecoration(
                      labelText: 'Configuration JSON object',
                      alignLabelWithHint: true,
                    ),
                    validator: (value) {
                      try {
                        final parsed = jsonDecode(value?.trim() ?? '{}');
                        return parsed is Map<String, dynamic>
                            ? null
                            : 'Configuration must be a JSON object.';
                      } catch (_) {
                        return 'Enter valid JSON.';
                      }
                    },
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: enabled,
                    title: const Text('Enabled'),
                    onChanged: (value) =>
                        setDialogState(() => enabled = value ?? false),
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
              final parsed = jsonDecode(configController.text.trim());
              Navigator.pop(
                context,
                FeatureFlagDraft(
                  key: keyController.text.trim(),
                  enabled: enabled,
                  config: Map<String, dynamic>.from(parsed as Map),
                ),
              );
            },
            child: const Text('Save flag'),
          ),
        ],
      ),
    ),
  ).whenComplete(() {
    keyController.dispose();
    configController.dispose();
  });
}

class _KeysCard extends StatelessWidget {
  const _KeysCard({
    required this.keys,
    required this.rotating,
    required this.onRotate,
  });

  final List<EncryptionKeyMetadata> keys;
  final bool rotating;
  final VoidCallback onRotate;

  @override
  Widget build(BuildContext context) {
    return _PlatformCard(
      title: 'Tenant encryption keys',
      icon: Icons.key_outlined,
      action: FilledButton.tonalIcon(
        onPressed: rotating ? null : onRotate,
        icon: rotating
            ? const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.autorenew),
        label: const Text('Rotate key'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Only key metadata is displayed. Key material remains protected on the server.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (keys.isEmpty)
            const _CardEmpty(
              message: 'No encryption keys have been initialized.',
            )
          else
            for (final key in keys)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  key.isActive ? Icons.verified_outlined : Icons.history,
                ),
                title: Text('Key version ${key.version}'),
                subtitle: Text(key.isActive ? 'Active' : 'Retired'),
                trailing: key.isActive
                    ? const Chip(label: Text('Current'))
                    : null,
              ),
        ],
      ),
    );
  }
}

class _PlatformCard extends StatelessWidget {
  const _PlatformCard({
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

class _PlatformError extends StatelessWidget {
  const _PlatformError({required this.message, required this.onRetry});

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

class _PlatformEmpty extends StatelessWidget {
  const _PlatformEmpty();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: Text('Platform controls are unavailable.')),
      ),
    );
  }
}

String _configSummary(Map<String, dynamic> config) {
  if (config.isEmpty) return 'No config';
  return '${config.length} setting${config.length == 1 ? '' : 's'}';
}

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
