import 'dart:convert';

import 'package:flutter/material.dart';

import '../data/migrations_repository.dart';

class MigrationsPage extends StatefulWidget {
  const MigrationsPage({super.key, required this.repository});

  final MigrationsRepository repository;

  @override
  State<MigrationsPage> createState() => _MigrationsPageState();
}

class _MigrationsPageState extends State<MigrationsPage> {
  late Future<List<DataMigrationJob>> _future;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.fetchJobs();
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
              child: FutureBuilder<List<DataMigrationJob>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                    return const SizedBox(height: 320, child: Center(child: CircularProgressIndicator()));
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return Card(child: Padding(padding: const EdgeInsets.all(24), child: Text('${snapshot.error}')));
                  }
                  final jobs = snapshot.data ?? const <DataMigrationJob>[];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Data migration center', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      const Text('Upload/import a validated JSON payload, preview counts with dry run, track progress, and restore completed exports.'),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(onPressed: _busy ? null : () => _openCreate('EXPORT'), icon: const Icon(Icons.upload_outlined), label: const Text('Create export')),
                          OutlinedButton.icon(onPressed: _busy ? null : () => _openCreate('IMPORT'), icon: const Icon(Icons.file_upload_outlined), label: const Text('Import payload')),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (jobs.isEmpty)
                        const Card(child: Padding(padding: EdgeInsets.all(24), child: Text('No migration jobs recorded.')))
                      else
                        for (final job in jobs) ...[
                          _MigrationCard(job: job, busy: _busy, onRestore: job.canRestore ? () => _restore(job) : null),
                          const SizedBox(height: 12),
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
    final future = widget.repository.fetchJobs();
    setState(() => _future = future);
    try { await future; } catch (_) {}
  }

  Future<void> _openCreate(String kind) async {
    final draft = await showDialog<_MigrationDraft>(
      context: context,
      builder: (_) => _MigrationFormDialog(kind: kind),
    );
    if (draft == null) return;
    setState(() => _busy = true);
    try {
      await widget.repository.create(kind: kind, payload: draft.payload, dryRun: draft.dryRun);
      if (!mounted) return;
      setState(() { _busy = false; _future = widget.repository.fetchJobs(); });
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _message('$error', error: true);
    }
  }

  Future<void> _restore(DataMigrationJob job) async {
    setState(() => _busy = true);
    try {
      await widget.repository.restore(job.id);
      if (!mounted) return;
      setState(() { _busy = false; _future = widget.repository.fetchJobs(); });
      _message('Restore job created.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _message('$error', error: true);
    }
  }

  void _message(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: error ? Theme.of(context).colorScheme.error : null));
  }
}

class _MigrationCard extends StatelessWidget {
  const _MigrationCard({required this.job, required this.busy, required this.onRestore});
  final DataMigrationJob job;
  final bool busy;
  final VoidCallback? onRestore;

  @override
  Widget build(BuildContext context) {
    final statusColor = job.status == 'FAILED' ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Icon(job.kind == 'IMPORT' ? Icons.file_upload_outlined : Icons.file_download_outlined, color: statusColor), const SizedBox(width: 10), Expanded(child: Text('${job.kind} migration #${job.id}', style: const TextStyle(fontWeight: FontWeight.w800))), Chip(label: Text(job.status))]),
            const SizedBox(height: 8),
            Text(job.dryRun ? 'Validation preview (dry run)' : 'Live migration'),
            if (job.recordCounts.isNotEmpty) Text('Records: ${job.recordCounts}'),
            if (job.checksum.isNotEmpty) Text('Checksum: ${job.checksum}'),
            if (job.errorMessage.isNotEmpty) Text(job.errorMessage, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (onRestore != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(onPressed: busy ? null : onRestore, icon: const Icon(Icons.restore_outlined), label: const Text('Rollback / restore')),
            ],
          ],
        ),
      ),
    );
  }
}

class _MigrationDraft {
  const _MigrationDraft({required this.payload, required this.dryRun});
  final Map<String, dynamic> payload;
  final bool dryRun;
}

class _MigrationFormDialog extends StatefulWidget {
  const _MigrationFormDialog({required this.kind});
  final String kind;
  @override
  State<_MigrationFormDialog> createState() => _MigrationFormDialogState();
}

class _MigrationFormDialogState extends State<_MigrationFormDialog> {
  final _payload = TextEditingController(text: '{}');
  bool _dryRun = true;

  @override
  void dispose() { _payload.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.kind == 'IMPORT' ? 'Import' : 'Export'} migration payload'),
      content: SizedBox(
        width: 640,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: _payload, minLines: 8, maxLines: 16, decoration: const InputDecoration(labelText: 'JSON payload', border: OutlineInputBorder())),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Validation preview / dry run'), value: _dryRun, onChanged: (value) => setState(() => _dryRun = value)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () { try { final decoded = jsonDecode(_payload.text); if (decoded is! Map<String, dynamic>) return; Navigator.pop(context, _MigrationDraft(payload: decoded, dryRun: _dryRun)); } on FormatException { } }, child: const Text('Validate / run')),
      ],
    );
  }
}
