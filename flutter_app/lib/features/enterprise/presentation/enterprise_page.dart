import 'package:flutter/material.dart';

import '../../auth/data/auth_repository.dart';
import '../data/enterprise_models.dart';
import '../data/enterprise_repository.dart';

class EnterprisePage extends StatefulWidget {
  const EnterprisePage({
    super.key,
    required this.repository,
    required this.profile,
  });

  final EnterpriseRepository repository;
  final UserProfile profile;

  @override
  State<EnterprisePage> createState() => _EnterprisePageState();
}

class _EnterprisePageState extends State<EnterprisePage> {
  late Future<EnterpriseWorkspace> _workspaceFuture;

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
              constraints: const BoxConstraints(maxWidth: 1120),
              child: FutureBuilder<EnterpriseWorkspace>(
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
                    return _EnterpriseError(
                      message: snapshot.error.toString(),
                      onRetry: _reload,
                    );
                  }
                  final workspace = snapshot.data;
                  if (workspace == null) return const SizedBox.shrink();
                  return _EnterpriseContent(
                    workspace: workspace,
                    profile: widget.profile,
                    onAddUser: _canManageUsers ? _addUser : null,
                    onInviteUser: _canManageUsers ? _inviteUser : null,
                    onToggleUser: _toggleUser,
                    onUpdateUserRole: _updateUserRole,
                    onResetUserPassword: _resetUserPassword,
                    onAddProvider: _addProvider,
                    onAddSignatureProvider: _canManageUsers
                        ? _addSignatureProvider
                        : null,
                    onIssueScim: _issueScim,
                    onRevokeScim: _revokeScim,
                    onAddWebhook: _addWebhook,
                    onReplayWebhookDelivery: _replayWebhookDelivery,
                    onUseTemplate: _useTemplate,
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _canManageUsers => widget.profile.role == 'ORG_ADMIN';

  Future<void> _addUser() async {
    final values = await _showUserDialog();
    if (values == null) return;
    try {
      final result = await widget.repository.createUser(
        username: values['username']!,
        email: values['email']!,
        fullName: values['full_name']!,
        role: values['role']!,
        password: values['password'],
      );
      _reload();
      final temporaryPassword = result['temporary_password'];
      if (temporaryPassword is String && temporaryPassword.isNotEmpty) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('User created'),
            content: SelectableText(
              'Share this temporary password securely:\n\n$temporaryPassword',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ],
          ),
        );
      } else {
        _showMessage('User created.');
      }
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _inviteUser() async {
    final values = await _showInvitationDialog();
    if (values == null) return;
    try {
      await widget.repository.createInvitation(
        email: values['email']!,
        role: values['role']!,
      );
      _reload();
      _showMessage('Invitation sent.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _toggleUser(EnterpriseUser user) async {
    final action = user.isActive ? 'deactivate' : 'reactivate';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('${_capitalize(action)} user?'),
        content: Text('This changes sign-in access for ${user.name}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_capitalize(action)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.updateUserStatus(
        userId: user.id,
        isActive: !user.isActive,
      );
      _reload();
      _showMessage('User ${user.isActive ? 'deactivated' : 'reactivated'}.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _updateUserRole(EnterpriseUser user) async {
    const roles = <String>[
      'STAFF',
      'APPROVER',
      'AUDITOR',
      'DEPARTMENT_HEAD',
      'ORG_ADMIN',
    ];
    final role = await showDialog<String>(
      context: context,
      builder: (_) => SimpleDialog(
        title: Text('Change role for ${user.name}'),
        children: [
          for (final option in roles)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(option),
              child: Text(_humanize(option)),
            ),
        ],
      ),
    );
    if (role == null || role == user.role) return;
    try {
      await widget.repository.updateUserRole(userId: user.id, role: role);
      _reload();
      _showMessage('User role updated.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _resetUserPassword(EnterpriseUser user) async {
    try {
      final result = await widget.repository.resetUserPassword(user.id);
      final temporaryPassword = result['temporary_password'];
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Temporary password'),
          content: SelectableText('$temporaryPassword'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _refresh() async {
    final future = widget.repository.fetchWorkspace();
    setState(() => _workspaceFuture = future);
    try {
      await future;
    } catch (_) {}
  }

  void _reload() =>
      setState(() => _workspaceFuture = widget.repository.fetchWorkspace());

  Future<void> _addProvider() async {
    final values = await _showProviderDialog();
    if (values == null) return;
    try {
      await widget.repository.createProvider(
        name: values['name']!,
        issuerUrl: values['issuer_url']!,
        clientId: values['client_id']!,
        clientSecret: values['client_secret']!,
      );
      _reload();
      _showMessage('SSO provider added.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _addSignatureProvider() async {
    final values = await _showSignatureProviderDialog();
    if (values == null) return;
    try {
      await widget.repository.createSignatureProvider(
        provider: values['provider']!,
        name: values['name']!,
        apiBaseUrl: values['api_base_url']!,
        accessToken: values['access_token']!,
        accountId: values['account_id'],
      );
      _reload();
      _showMessage('Signature provider added.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _issueScim() async {
    final name = await _showSingleFieldDialog(
      title: 'Issue SCIM token',
      label: 'Token name',
      initialValue: 'DocFlow provisioning',
    );
    if (name == null || name.trim().isEmpty) return;
    try {
      final result = await widget.repository.issueScimToken(name);
      _reload();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('SCIM token created'),
          content: SelectableText(
            '${result['token'] ?? 'The token was created.'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _revokeScim(ScimTokenSummary token) async {
    try {
      await widget.repository.revokeScimToken(token.id);
      _reload();
      _showMessage('SCIM token revoked.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _addWebhook() async {
    final values = await _showWebhookDialog();
    if (values == null) return;
    try {
      await widget.repository.createWebhook(
        name: values['name']!,
        url: values['url']!,
        secret: values['secret']!,
        events: const [
          'request.submitted',
          'request.cancelled',
          'request.approved',
          'request.rejected',
          'request.overdue',
        ],
      );
      _reload();
      _showMessage('Webhook endpoint added.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _replayWebhookDelivery(WebhookDeliverySummary delivery) async {
    try {
      await widget.repository.replayWebhookDelivery(delivery.id);
      _reload();
      _showMessage('Webhook delivery replay queued.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  Future<void> _useTemplate(RequestTemplateSummary template) async {
    try {
      await widget.repository.useTemplate(template.id);
      _showMessage('Draft created from ${template.name}.');
    } catch (error) {
      _showMessage(error.toString(), isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  Future<String?> _showSingleFieldDialog({
    required String title,
    required String label,
    required String initialValue,
  }) async {
    final controller = TextEditingController(text: initialValue);
    final value = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<Map<String, String>?> _showProviderDialog() async {
    final controllers = {
      'name': TextEditingController(),
      'issuer_url': TextEditingController(),
      'client_id': TextEditingController(),
      'client_secret': TextEditingController(),
    };
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _FieldDialog(
        title: 'Add SSO provider',
        fields: controllers,
        labels: const {
          'name': 'Provider name',
          'issuer_url': 'Issuer URL',
          'client_id': 'Client ID',
          'client_secret': 'Client secret',
        },
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    return result;
  }

  Future<Map<String, String>?> _showSignatureProviderDialog() async {
    final controllers = {
      'provider': TextEditingController(text: 'DOCUSIGN'),
      'name': TextEditingController(),
      'api_base_url': TextEditingController(),
      'account_id': TextEditingController(),
      'access_token': TextEditingController(),
    };
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _FieldDialog(
        title: 'Add signature provider',
        fields: controllers,
        labels: const {
          'provider': 'Provider (DOCUSIGN or ADOBE_SIGN)',
          'name': 'Configuration name',
          'api_base_url': 'API base URL',
          'account_id': 'Account ID (optional)',
          'access_token': 'Access token',
        },
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    return result;
  }

  Future<Map<String, String>?> _showUserDialog() async {
    final controllers = {
      'username': TextEditingController(),
      'email': TextEditingController(),
      'full_name': TextEditingController(),
      'role': TextEditingController(text: 'STAFF'),
      'password': TextEditingController(),
    };
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _FieldDialog(
        title: 'Add workspace user',
        fields: controllers,
        labels: const {
          'username': 'Username',
          'email': 'Email address',
          'full_name': 'Full name',
          'role': 'Role (STAFF, APPROVER, AUDITOR, ...)',
          'password': 'Initial password (optional)',
        },
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    return result;
  }

  Future<Map<String, String>?> _showInvitationDialog() async {
    final controllers = {
      'email': TextEditingController(),
      'role': TextEditingController(text: 'STAFF'),
    };
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _FieldDialog(
        title: 'Invite workspace user',
        fields: controllers,
        labels: const {
          'email': 'Email address',
          'role': 'Role (STAFF, APPROVER, AUDITOR, ...)',
        },
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    return result;
  }

  Future<Map<String, String>?> _showWebhookDialog() async {
    final controllers = {
      'name': TextEditingController(),
      'url': TextEditingController(),
      'secret': TextEditingController(),
    };
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _FieldDialog(
        title: 'Add webhook endpoint',
        fields: controllers,
        labels: const {
          'name': 'Endpoint name',
          'url': 'HTTPS URL',
          'secret': 'Signing secret (optional)',
        },
      ),
    );
    for (final controller in controllers.values) {
      controller.dispose();
    }
    return result;
  }
}

class _EnterpriseContent extends StatelessWidget {
  const _EnterpriseContent({
    required this.workspace,
    required this.profile,
    required this.onAddUser,
    required this.onInviteUser,
    required this.onToggleUser,
    required this.onUpdateUserRole,
    required this.onResetUserPassword,
    required this.onAddProvider,
    required this.onAddSignatureProvider,
    required this.onIssueScim,
    required this.onRevokeScim,
    required this.onAddWebhook,
    required this.onReplayWebhookDelivery,
    required this.onUseTemplate,
  });

  final EnterpriseWorkspace workspace;
  final UserProfile profile;
  final VoidCallback? onAddUser;
  final VoidCallback? onInviteUser;
  final ValueChanged<EnterpriseUser> onToggleUser;
  final ValueChanged<EnterpriseUser> onUpdateUserRole;
  final ValueChanged<EnterpriseUser> onResetUserPassword;
  final VoidCallback onAddProvider;
  final VoidCallback? onAddSignatureProvider;
  final VoidCallback onIssueScim;
  final ValueChanged<ScimTokenSummary> onRevokeScim;
  final VoidCallback onAddWebhook;
  final ValueChanged<WebhookDeliverySummary> onReplayWebhookDelivery;
  final ValueChanged<RequestTemplateSummary> onUseTemplate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Enterprise controls',
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Manage directory visibility, SSO, SCIM provisioning, webhooks, and reusable request templates.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        Chip(
          avatar: const Icon(Icons.badge_outlined, size: 18),
          label: Text('Signed in as ${profile.role ?? 'workspace member'}'),
        ),
        const SizedBox(height: 18),
        _EnterpriseSection(
          title: 'Users and directory',
          icon: Icons.people_outline,
          action: onAddUser == null
              ? null
              : Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: onInviteUser,
                      icon: const Icon(Icons.mail_outline),
                      label: const Text('Invite user'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: onAddUser,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Add user'),
                    ),
                  ],
                ),
          child: workspace.users.isEmpty
              ? const Text('The directory is unavailable for this role.')
              : Column(
                  children: [
                    for (final user in workspace.users)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(user.name),
                        trailing: onAddUser == null
                            ? null
                            : PopupMenuButton<String>(
                                onSelected: (value) {
                                  if (value == 'toggle') onToggleUser(user);
                                  if (value == 'role') onUpdateUserRole(user);
                                  if (value == 'reset') {
                                    onResetUserPassword(user);
                                  }
                                },
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: 'toggle',
                                    child: Text(
                                      user.isActive
                                          ? 'Deactivate'
                                          : 'Reactivate',
                                    ),
                                  ),
                                  const PopupMenuItem(
                                    value: 'role',
                                    child: Text('Change role'),
                                  ),
                                  const PopupMenuItem(
                                    value: 'reset',
                                    child: Text('Reset password'),
                                  ),
                                ],
                              ),
                        subtitle: Text(
                          [
                            user.username,
                            user.email,
                            _humanize(user.role),
                            if (user.department != null) user.department!,
                          ].join(' • '),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _EnterpriseSection(
          title: 'External signatures',
          icon: Icons.draw_outlined,
          action: onAddSignatureProvider == null
              ? null
              : OutlinedButton.icon(
                  onPressed: onAddSignatureProvider,
                  icon: const Icon(Icons.add),
                  label: const Text('Add provider'),
                ),
          child: workspace.signatureProviders.isEmpty
              ? const Text('No external signature providers configured.')
              : Column(
                  children: [
                    for (final provider in workspace.signatureProviders)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.verified_user_outlined),
                        title: Text(provider.name),
                        subtitle: Text(
                          '${provider.provider} · Config #${provider.id} · ${provider.apiBaseUrl}',
                        ),
                        trailing: Chip(
                          label: Text(
                            provider.accessTokenConfigured
                                ? 'Configured'
                                : 'Missing token',
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _EnterpriseSection(
          title: 'Single sign-on',
          icon: Icons.lock_outline,
          action: OutlinedButton.icon(
            onPressed: onAddProvider,
            icon: const Icon(Icons.add),
            label: const Text('Add provider'),
          ),
          child: workspace.providers.isEmpty
              ? const Text('No active OIDC providers configured.')
              : Column(
                  children: [
                    for (final provider in workspace.providers)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(provider.name),
                        subtitle: Text(
                          '${provider.issuerUrl} • role ${_humanize(provider.defaultRole)}',
                        ),
                        trailing: Chip(
                          label: Text(
                            provider.autoProvisionUsers
                                ? 'Auto-provisioning'
                                : 'Manual users',
                          ),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _EnterpriseSection(
          title: 'SCIM provisioning',
          icon: Icons.sync_alt_outlined,
          action: FilledButton.tonalIcon(
            onPressed: onIssueScim,
            icon: const Icon(Icons.add),
            label: const Text('Issue token'),
          ),
          child: workspace.scimTokens.isEmpty
              ? const Text('No SCIM tokens have been issued.')
              : Column(
                  children: [
                    for (final token in workspace.scimTokens)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(token.name),
                        subtitle: Text(
                          '${token.tokenPrefix} • ${token.isActive ? 'Active' : 'Revoked'}',
                        ),
                        trailing: token.isActive
                            ? IconButton(
                                tooltip: 'Revoke token',
                                onPressed: () => onRevokeScim(token),
                                icon: const Icon(Icons.delete_outline),
                              )
                            : null,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _EnterpriseSection(
          title: 'Webhooks',
          icon: Icons.webhook_outlined,
          action: OutlinedButton.icon(
            onPressed: onAddWebhook,
            icon: const Icon(Icons.add),
            label: const Text('Add endpoint'),
          ),
          child: workspace.webhooks.isEmpty
              ? const Text('No webhook endpoints configured.')
              : Column(
                  children: [
                    for (final webhook in workspace.webhooks)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(webhook.name),
                        subtitle: Text(
                          '${webhook.url} • ${webhook.events.length} event(s)',
                        ),
                        trailing: Chip(
                          label: Text(webhook.isActive ? 'Active' : 'Inactive'),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _EnterpriseSection(
          title: 'Request templates',
          icon: Icons.content_copy_outlined,
          child: workspace.templates.isEmpty
              ? const Text('No active request templates available.')
              : Column(
                  children: [
                    for (final template in workspace.templates)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(template.name),
                        subtitle: Text(
                          '${template.title} • ${_humanize(template.category)} • ${_humanize(template.priority)}',
                        ),
                        trailing: FilledButton.tonal(
                          onPressed: () => onUseTemplate(template),
                          child: const Text('Use'),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _EnterpriseSection(
          title: 'Webhook delivery dashboard',
          icon: Icons.monitor_heart_outlined,
          child: workspace.deliveries.isEmpty
              ? const Text('No webhook deliveries recorded.')
              : Column(
                  children: [
                    for (final delivery in workspace.deliveries)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          delivery.status == 'SENT'
                              ? Icons.check_circle_outline
                              : Icons.error_outline,
                        ),
                        title: Text(
                          '${delivery.eventType} • ${delivery.endpoint ?? 'Deleted endpoint'}',
                        ),
                        subtitle: Text(
                          '${delivery.status} • ${delivery.attemptCount} attempt(s)',
                        ),
                        trailing: delivery.status == 'SENT'
                            ? null
                            : IconButton(
                                tooltip: 'Replay delivery',
                                onPressed: () =>
                                    onReplayWebhookDelivery(delivery),
                                icon: const Icon(Icons.replay),
                              ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _EnterpriseSection extends StatelessWidget {
  const _EnterpriseSection({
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
                ?action,
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _FieldDialog extends StatelessWidget {
  const _FieldDialog({
    required this.title,
    required this.fields,
    required this.labels,
  });

  final String title;
  final Map<String, TextEditingController> fields;
  final Map<String, String> labels;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in fields.entries) ...[
              TextField(
                controller: entry.value,
                obscureText:
                    entry.key == 'client_secret' || entry.key == 'password',
                decoration: InputDecoration(labelText: labels[entry.key]),
              ),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop({
            for (final entry in fields.entries) entry.key: entry.value.text,
          }),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EnterpriseError extends StatelessWidget {
  const _EnterpriseError({required this.message, required this.onRetry});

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

String _capitalize(String value) {
  if (value.isEmpty) return value;
  return '${value[0].toUpperCase()}${value.substring(1)}';
}
