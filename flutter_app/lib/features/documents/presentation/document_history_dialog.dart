import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../data/document_models.dart';
import '../data/documents_repository.dart';

class DocumentHistoryDialog extends StatefulWidget {
  const DocumentHistoryDialog({
    super.key,
    required this.repository,
    required this.attachment,
    required this.canRestore,
  });

  final DocumentsRepository repository;
  final DocumentAttachment attachment;
  final bool canRestore;

  @override
  State<DocumentHistoryDialog> createState() => _DocumentHistoryDialogState();
}

class _DocumentHistoryDialogState extends State<DocumentHistoryDialog> {
  late Future<_DocumentHistoryData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_DocumentHistoryData> _load() async {
    final versionsFuture = widget.repository.fetchVersions(
      widget.attachment.id,
    );
    final aiHistoryFuture = widget.repository
        .fetchAiHistory(widget.attachment.id)
        .catchError(
          (_) => const AIProcessingHistoryPage(count: 0, results: []),
        );
    final values = await Future.wait<Object?>([
      versionsFuture,
      aiHistoryFuture,
    ]);
    return _DocumentHistoryData(
      versions: values[0] as DocumentVersionHistory,
      aiHistory: values[1] as AIProcessingHistoryPage,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('History: ${widget.attachment.originalFilename}'),
      content: SizedBox(
        width: 720,
        height: 520,
        child: FutureBuilder<_DocumentHistoryData>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError && !snapshot.hasData) {
              return Center(child: Text(snapshot.error.toString()));
            }
            final data = snapshot.data;
            if (data == null) return const SizedBox.shrink();
            return ListView(
              children: [
                _VersionSection(
                  history: data.versions,
                  canRestore: widget.canRestore,
                  onDownload: _downloadVersion,
                  onRestore: _restoreVersion,
                  onCompare: _compareVersion,
                ),
                const SizedBox(height: 16),
                _AiHistorySection(history: data.aiHistory),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Future<void> _downloadVersion(DocumentVersion version) async {
    try {
      final response = await widget.repository.downloadVersion(
        attachmentId: widget.attachment.id,
        versionId: version.id,
      );
      await FilePicker.saveFile(
        fileName: version.filename,
        bytes: response.bodyBytes,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not download version: $error')),
      );
    }
  }

  Future<void> _restoreVersion(DocumentVersion version) async {
    try {
      await widget.repository.restoreVersion(
        attachmentId: widget.attachment.id,
        versionId: version.id,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not restore version: $error')),
      );
    }
  }

  Future<void> _compareVersion(DocumentVersion version) async {
    try {
      final comparison = await widget.repository.compareVersion(
        attachmentId: widget.attachment.id,
        versionId: version.id,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _VersionComparisonDialog(comparison: comparison),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not compare version: $error')),
      );
    }
  }
}

class _DocumentHistoryData {
  const _DocumentHistoryData({required this.versions, required this.aiHistory});

  final DocumentVersionHistory versions;
  final AIProcessingHistoryPage aiHistory;
}

class _VersionSection extends StatelessWidget {
  const _VersionSection({
    required this.history,
    required this.canRestore,
    required this.onDownload,
    required this.onRestore,
    required this.onCompare,
  });

  final DocumentVersionHistory history;
  final bool canRestore;
  final ValueChanged<DocumentVersion> onDownload;
  final ValueChanged<DocumentVersion> onRestore;
  final ValueChanged<DocumentVersion> onCompare;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Document versions',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text('Current version: ${history.currentVersionNumber}'),
            const SizedBox(height: 8),
            if (history.versions.isEmpty)
              const Text('No historical versions recorded.')
            else
              for (final version in history.versions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Text('${version.versionNumber}'),
                  ),
                  title: Text(version.filename),
                  subtitle: Text(
                    [
                      if (version.changedBy != null) version.changedBy!,
                      if (version.changeNote.isNotEmpty) version.changeNote,
                      if (version.createdAt != null)
                        _formatDate(version.createdAt!),
                    ].join(' • '),
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        tooltip: 'Compare with current',
                        onPressed: () => onCompare(version),
                        icon: const Icon(Icons.compare_arrows_outlined),
                      ),
                      IconButton(
                        tooltip: 'Download version',
                        onPressed: () => onDownload(version),
                        icon: const Icon(Icons.download_outlined),
                      ),
                      if (canRestore)
                        IconButton(
                          tooltip: 'Restore version',
                          onPressed: () => onRestore(version),
                          icon: const Icon(Icons.restore_outlined),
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

class _VersionComparisonDialog extends StatelessWidget {
  const _VersionComparisonDialog({required this.comparison});

  final DocumentVersionComparison comparison;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Compare version ${comparison.versionNumber}'),
      content: SizedBox(
        width: 760,
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Previous: ${comparison.previousTextLength} characters · Current: ${comparison.currentTextLength} characters',
            ),
            if (comparison.diffTruncated)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('The diff is truncated to the first 2,000 lines.'),
              ),
            const SizedBox(height: 12),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    comparison.diff.isEmpty
                        ? 'No text differences found.'
                        : comparison.diff.join('\n'),
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _AiHistorySection extends StatelessWidget {
  const _AiHistorySection({required this.history});

  final AIProcessingHistoryPage history;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'AI review history',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (history.results.isEmpty)
              const Text('No AI processing runs recorded.')
            else
              for (final run in history.results)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    run.success
                        ? Icons.check_circle_outline
                        : Icons.error_outline,
                    color: run.success ? Colors.green : Colors.red,
                  ),
                  title: Text(
                    run.aiCategory.isEmpty
                        ? 'AI processing run'
                        : run.aiCategory,
                  ),
                  subtitle: Text(
                    [
                      if (run.aiSummary.isNotEmpty) run.aiSummary,
                      if (run.riskLevel != null) 'Risk: ${run.riskLevel}',
                      if (run.createdAt != null) _formatDate(run.createdAt!),
                    ].join(' • '),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}
