import 'package:flutter/material.dart';

import '../data/integrations_repository.dart';

class IntegrationsPage extends StatefulWidget {
  const IntegrationsPage({super.key, required this.repository});

  final IntegrationsRepository repository;

  @override
  State<IntegrationsPage> createState() => _IntegrationsPageState();
}

class _IntegrationsPageState extends State<IntegrationsPage> {
  late Future<IntegrationWorkspace> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.fetchWorkspace();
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
              child: FutureBuilder<IntegrationWorkspace>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                    return const SizedBox(height: 320, child: Center(child: CircularProgressIndicator()));
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return Card(child: Padding(padding: const EdgeInsets.all(24), child: Text('${snapshot.error}')));
                  }
                  final workspace = snapshot.data;
                  if (workspace == null) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Integrations hub', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      const Text('Configure storage, accounting, and chat connections; test or sync them and review the latest error status.'),
                      const SizedBox(height: 20),
                      _section('Storage', workspace.storage, _openStorageForm, _syncStorage),
                      const SizedBox(height: 16),
                      _section('Accounting', workspace.accounting, _openAccountingForm, _syncAccounting),
                      const SizedBox(height: 16),
                      _section('Chat notifications', workspace.chat, _openChatForm, _testChat),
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

  Widget _section(
    String title,
    List<IntegrationRecord> records,
    VoidCallback onAdd,
    Future<void> Function(IntegrationRecord) onAction,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                OutlinedButton.icon(onPressed: _busy ? null : onAdd, icon: const Icon(Icons.add), label: const Text('Configure')),
              ],
            ),
            const SizedBox(height: 10),
            if (records.isEmpty)
              const Text('No connections configured.')
            else
              for (final record in records) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(record.isActive ? Icons.link_outlined : Icons.link_off_outlined),
                  title: Text(record.name),
                  subtitle: Text('${record.provider} · ${record.lastSyncStatus.isEmpty ? 'Not tested' : record.lastSyncStatus}${record.lastSyncError.isEmpty ? '' : '\n${record.lastSyncError}'}'),
                  isThreeLine: record.lastSyncError.isNotEmpty,
                  trailing: OutlinedButton.icon(
                    onPressed: _busy ? null : () => onAction(record),
                    icon: Icon(title == 'Chat notifications' ? Icons.send_outlined : Icons.sync_outlined),
                    label: Text(title == 'Chat notifications' ? 'Test' : 'Sync'),
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    final future = widget.repository.fetchWorkspace();
    setState(() => _future = future);
    try {
      await future;
    } catch (_) {}
  }

  Future<void> _openStorageForm() async {
    final values = await _showForm('Storage connection', const ['GOOGLE_DRIVE', 'MICROSOFT_GRAPH', 'DROPBOX'], needsUrl: false);
    if (values == null) return;
    await _runBusy(() => widget.repository.createStorage(name: values.name, provider: values.provider, accessToken: values.secret));
  }

  Future<void> _openAccountingForm() async {
    final values = await _showForm('Accounting integration', const ['GENERIC', 'QUICKBOOKS', 'XERO'], needsUrl: true);
    if (values == null) return;
    await _runBusy(() => widget.repository.createAccounting(name: values.name, provider: values.provider, baseUrl: values.baseUrl, accessToken: values.secret));
  }

  Future<void> _openChatForm() async {
    final values = await _showForm('Chat notification channel', const ['SLACK', 'TEAMS'], needsUrl: true);
    if (values == null) return;
    await _runBusy(() => widget.repository.createChat(name: values.name, provider: values.provider, webhookUrl: values.baseUrl));
  }

  Future<void> _syncStorage(IntegrationRecord record) => _runBusy(() => widget.repository.syncStorage(record.id));

  Future<void> _syncAccounting(IntegrationRecord record) async {
    final requestId = await _requestIdDialog();
    if (requestId == null) return;
    await _runBusy(() => widget.repository.syncAccounting(id: record.id, requestId: requestId));
  }

  Future<void> _testChat(IntegrationRecord record) => _runBusy(() => widget.repository.testChat(record.id));

  Future<void> _runBusy(Future<Object?> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      setState(() {
        _busy = false;
        _future = widget.repository.fetchWorkspace();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$error'), backgroundColor: Theme.of(context).colorScheme.error));
    }
  }

  Future<int?> _requestIdDialog() async {
    final controller = TextEditingController();
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sync an approved request'),
        content: TextField(controller: controller, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Request ID')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, int.tryParse(controller.text.trim())), child: const Text('Sync')),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<_IntegrationDraft?> _showForm(String title, List<String> providers, {required bool needsUrl}) {
    return showDialog<_IntegrationDraft>(
      context: context,
      builder: (_) => _IntegrationFormDialog(title: title, providers: providers, needsUrl: needsUrl),
    );
  }
}

class _IntegrationDraft {
  const _IntegrationDraft({required this.name, required this.provider, required this.secret, required this.baseUrl});
  final String name;
  final String provider;
  final String secret;
  final String baseUrl;
}

class _IntegrationFormDialog extends StatefulWidget {
  const _IntegrationFormDialog({required this.title, required this.providers, required this.needsUrl});
  final String title;
  final List<String> providers;
  final bool needsUrl;
  @override
  State<_IntegrationFormDialog> createState() => _IntegrationFormDialogState();
}

class _IntegrationFormDialogState extends State<_IntegrationFormDialog> {
  final _name = TextEditingController();
  final _secret = TextEditingController();
  final _url = TextEditingController();
  late String _provider;

  @override
  void initState() {
    super.initState();
    _provider = widget.providers.first;
  }

  @override
  void dispose() {
    _name.dispose();
    _secret.dispose();
    _url.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(initialValue: _provider, items: [for (final provider in widget.providers) DropdownMenuItem(value: provider, child: Text(provider))], onChanged: (value) { if (value != null) setState(() => _provider = value); }),
            if (widget.needsUrl) ...[
              const SizedBox(height: 12),
              TextField(controller: _url, decoration: const InputDecoration(labelText: 'Base URL or webhook URL')),
            ],
            const SizedBox(height: 12),
            TextField(controller: _secret, obscureText: true, decoration: const InputDecoration(labelText: 'Access token / secret')),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (_name.text.trim().isEmpty || _secret.text.trim().isEmpty || (widget.needsUrl && _url.text.trim().isEmpty)) return; Navigator.pop(context, _IntegrationDraft(name: _name.text.trim(), provider: _provider, secret: _secret.text.trim(), baseUrl: _url.text.trim())); }, child: const Text('Save')),
      ],
    );
  }
}
