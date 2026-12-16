import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/document_models.dart';
import '../data/documents_repository.dart';
import '../data/document_security_models.dart';
import 'document_history_dialog.dart';

class DocumentManagerPage extends StatefulWidget {
  const DocumentManagerPage({
    super.key,
    required this.repository,
    required this.requestId,
    required this.requestNumber,
    required this.canUpload,
  });

  final DocumentsRepository repository;
  final int requestId;
  final String requestNumber;
  final bool canUpload;

  @override
  State<DocumentManagerPage> createState() => _DocumentManagerPageState();
}

class _DocumentManagerPageState extends State<DocumentManagerPage>
    with WidgetsBindingObserver {
  late Future<List<DocumentAttachment>> _attachmentsFuture;
  bool _uploading = false;
  Timer? _backgroundSyncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attachmentsFuture = widget.repository.fetchAttachments(widget.requestId);
    _backgroundSyncTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _retryPendingUploads(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _backgroundSyncTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_retryPendingUploads());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.requestNumber} documents')),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1000),
                child: FutureBuilder<List<DocumentAttachment>>(
                  future: _attachmentsFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return const SizedBox(
                        height: 300,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError && !snapshot.hasData) {
                      return _DocumentError(
                        message: _errorMessage(snapshot.error),
                        onRetry: _reload,
                      );
                    }
                    final attachments =
                        snapshot.data ?? const <DocumentAttachment>[];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _DocumentHeader(
                          count: attachments.length,
                          canUpload: widget.canUpload,
                          uploading: _uploading,
                          onUpload: _pickAndUpload,
                          onRiskAssessment: () => _showRiskAssessment(),
                        ),
                        const SizedBox(height: 20),
                        if (attachments.isEmpty)
                          const _EmptyDocuments()
                        else
                          for (final attachment in attachments) ...[
                            _AttachmentCard(
                              attachment: attachment,
                              canEdit: widget.canUpload,
                              onDownload: () => _download(attachment),
                              onHistory: () => _openHistory(attachment),
                              onCorrect: () => _correctText(attachment),
                              onReprocess: () => _reprocessAi(attachment),
                              onDlpScan: () => _runDlpScan(attachment),
                              onMetadata: () => _refreshMetadata(attachment),
                              onPrivacyScan: () => _runPrivacyScan(attachment),
                              onReview: attachment.aiReviewStatus == 'PENDING'
                                  ? () => _reviewAi(attachment)
                                  : null,
                            ),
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
      ),
    );
  }

  Future<void> _refresh() async {
    final future = widget.repository.fetchAttachments(widget.requestId);
    setState(() {
      _attachmentsFuture = future;
    });
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the error after refresh completes.
    }
  }

  void _reload() {
    setState(() {
      _attachmentsFuture = widget.repository.fetchAttachments(widget.requestId);
    });
  }

  Future<void> _pickAndUpload() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'doc', 'docx'],
    );
    if (files.isEmpty || !mounted) return;

    final file = files.single;
    final bytes = await file.readAsBytes();
    setState(() => _uploading = true);
    try {
      await widget.repository.uploadAttachment(
        requestId: widget.requestId,
        fileName: file.name,
        bytes: bytes,
      );
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _attachmentsFuture = widget.repository.fetchAttachments(
          widget.requestId,
        );
      });
      _showMessage('Document uploaded. Processing has started.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _uploading = false);
      try {
        await widget.repository.queueUpload(
          requestId: widget.requestId,
          fileName: file.name,
          bytes: bytes,
        );
        if (mounted) {
          _showMessage('Upload queued for retry when the connection returns.');
        }
      } catch (_) {
        _showMessage(_errorMessage(error), isError: true);
      }
    }
  }

  Future<void> _retryPendingUploads() async {
    try {
      final processed = await widget.repository.retryPendingUploads();
      if (processed > 0 && mounted) _reload();
    } catch (_) {
      // Background retry remains best effort.
    }
  }

  Future<void> _download(DocumentAttachment attachment) async {
    try {
      final response = await widget.repository.downloadAttachment(
        attachment.id,
      );
      final savedUri = await FilePicker.saveFile(
        fileName: attachment.originalFilename,
        bytes: response.bodyBytes,
        mimeType: _mimeType(attachment.fileType),
      );
      if (!mounted || savedUri == null) return;
      _showMessage('Saved ${attachment.originalFilename}.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(_errorMessage(error), isError: true);
    }
  }

  Future<void> _openHistory(DocumentAttachment attachment) async {
    final restored = await showDialog<bool>(
      context: context,
      builder: (_) => DocumentHistoryDialog(
        repository: widget.repository,
        attachment: attachment,
        canRestore: widget.canUpload,
      ),
    );
    if (restored == true && mounted) _reload();
  }

  Future<void> _correctText(DocumentAttachment attachment) async {
    final correctedText = await showDialog<String>(
      context: context,
      builder: (_) => _CorrectionDialog(),
    );
    if (correctedText == null || correctedText.trim().isEmpty) return;
    try {
      await widget.repository.correctText(
        attachmentId: attachment.id,
        correctedText: correctedText,
      );
      if (!mounted) return;
      _reload();
      _showMessage('OCR text corrected.');
    } catch (error) {
      if (mounted) _showMessage(_errorMessage(error), isError: true);
    }
  }

  Future<void> _reprocessAi(DocumentAttachment attachment) async {
    try {
      await widget.repository.reprocessAi(attachment.id);
      if (!mounted) return;
      _reload();
      _showMessage('AI reprocessing queued.');
    } catch (error) {
      if (mounted) _showMessage(_errorMessage(error), isError: true);
    }
  }

  Future<void> _reviewAi(DocumentAttachment attachment) async {
    final decision = await showDialog<_AiReviewDecision>(
      context: context,
      builder: (_) => const _AiReviewDialog(),
    );
    if (decision == null) return;
    try {
      await widget.repository.reviewAi(
        attachmentId: attachment.id,
        decision: decision.value,
        note: decision.note,
      );
      if (!mounted) return;
      _reload();
      _showMessage('AI review decision saved.');
    } catch (error) {
      if (mounted) _showMessage(_errorMessage(error), isError: true);
    }
  }

  Future<void> _runDlpScan(DocumentAttachment attachment) async {
    try {
      final scan = await widget.repository.runDlpScan(attachment.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) =>
            _DlpScanDialog(filename: attachment.originalFilename, scan: scan),
      );
    } catch (error) {
      if (mounted) _showMessage(_errorMessage(error), isError: true);
    }
  }

  Future<void> _refreshMetadata(DocumentAttachment attachment) async {
    try {
      final metadata = await widget.repository.refreshMetadata(attachment.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _MetadataDialog(
          filename: attachment.originalFilename,
          metadata: metadata,
        ),
      );
    } catch (error) {
      if (mounted) _showMessage(_errorMessage(error), isError: true);
    }
  }

  Future<void> _runPrivacyScan(DocumentAttachment attachment) async {
    try {
      final scan = await widget.repository.runPrivacyScan(attachment.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _PrivacyScanDialog(
          filename: attachment.originalFilename,
          scan: scan,
        ),
      );
    } catch (error) {
      if (mounted) _showMessage(_errorMessage(error), isError: true);
    }
  }

  Future<void> _showRiskAssessment() async {
    try {
      final risk = await widget.repository.recalculateRiskAssessment(
        widget.requestId,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _RiskAssessmentDialog(risk: risk),
      );
    } catch (error) {
      if (mounted) _showMessage(_errorMessage(error), isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }
}

class _DocumentHeader extends StatelessWidget {
  const _DocumentHeader({
    required this.count,
    required this.canUpload,
    required this.uploading,
    required this.onUpload,
    required this.onRiskAssessment,
  });

  final int count;
  final bool canUpload;
  final bool uploading;
  final VoidCallback onUpload;
  final VoidCallback onRiskAssessment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Documents',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (canUpload)
              FilledButton.icon(
                onPressed: uploading ? null : onUpload,
                icon: uploading
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.upload_file_outlined),
                label: Text(uploading ? 'Uploading...' : 'Upload document'),
              ),
            OutlinedButton.icon(
              onPressed: onRiskAssessment,
              icon: const Icon(Icons.assessment_outlined),
              label: const Text('Risk assessment'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Attachments are private to authorized workspace members. OCR, virus scanning, and AI processing run in the background.',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Chip(
          avatar: const Icon(Icons.folder_outlined, size: 18),
          label: Text('$count ${count == 1 ? 'attachment' : 'attachments'}'),
        ),
      ],
    );
  }
}

class _AttachmentCard extends StatelessWidget {
  const _AttachmentCard({
    required this.attachment,
    required this.canEdit,
    required this.onDownload,
    required this.onHistory,
    required this.onCorrect,
    required this.onReprocess,
    required this.onDlpScan,
    required this.onMetadata,
    required this.onPrivacyScan,
    required this.onReview,
  });

  final DocumentAttachment attachment;
  final bool canEdit;
  final VoidCallback onDownload;
  final VoidCallback onHistory;
  final VoidCallback onCorrect;
  final VoidCallback onReprocess;
  final VoidCallback onDlpScan;
  final VoidCallback onMetadata;
  final VoidCallback onPrivacyScan;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final statusColor = _processingColor(context, attachment.processingStatus);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                  foregroundColor: Theme.of(
                    context,
                  ).colorScheme.onPrimaryContainer,
                  child: Icon(_fileIcon(attachment.fileType)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        attachment.originalFilename,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${attachment.fileType.toUpperCase()} • ${_formatBytes(attachment.fileSize)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Secure download',
                  onPressed: attachment.virusScanStatus == 'CLEAN'
                      ? onDownload
                      : null,
                  icon: const Icon(Icons.download_outlined),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onHistory,
                  icon: const Icon(Icons.history_outlined),
                  label: const Text('History'),
                ),
                if (canEdit)
                  OutlinedButton.icon(
                    onPressed: onCorrect,
                    icon: const Icon(Icons.edit_note_outlined),
                    label: const Text('Correct OCR'),
                  ),
                if (canEdit)
                  OutlinedButton.icon(
                    onPressed: onReprocess,
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Reprocess AI'),
                  ),
                OutlinedButton.icon(
                  onPressed: onDlpScan,
                  icon: const Icon(Icons.policy_outlined),
                  label: const Text('Run DLP scan'),
                ),
                OutlinedButton.icon(
                  onPressed: onMetadata,
                  icon: const Icon(Icons.refresh_outlined),
                  label: const Text('Refresh metadata'),
                ),
                OutlinedButton.icon(
                  onPressed: onPrivacyScan,
                  icon: const Icon(Icons.privacy_tip_outlined),
                  label: const Text('Privacy scan'),
                ),
                if (onReview != null)
                  FilledButton.tonalIcon(
                    onPressed: onReview,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: const Text('Review AI'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StatusChip(
                  label:
                      'Processing: ${_humanize(attachment.processingStatus)}',
                  color: statusColor,
                ),
                _StatusChip(
                  label: 'OCR: ${_humanize(attachment.ocrStatus)}',
                  color: _ocrColor(context, attachment.ocrStatus),
                ),
                _StatusChip(
                  label: 'Scan: ${_humanize(attachment.virusScanStatus)}',
                  color: _scanColor(context, attachment.virusScanStatus),
                ),
                if (attachment.aiProcessed)
                  const _StatusChip(label: 'AI processed', color: Colors.green),
              ],
            ),
            if (attachment.processingError.isNotEmpty ||
                attachment.virusScanMessage.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                attachment.processingError.isNotEmpty
                    ? attachment.processingError
                    : attachment.virusScanMessage,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (attachment.aiSummary.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                attachment.aiSummary,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DlpScanDialog extends StatelessWidget {
  const _DlpScanDialog({required this.filename, required this.scan});

  final String filename;
  final DlpScan scan;

  @override
  Widget build(BuildContext context) {
    final hasFindings = scan.findingCount > 0;
    final color = hasFindings
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    return AlertDialog(
      title: Text('DLP scan · $filename'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Chip(
                avatar: Icon(
                  hasFindings
                      ? Icons.warning_amber_outlined
                      : Icons.verified_outlined,
                  color: color,
                ),
                label: Text(
                  '${_humanize(scan.status)} · ${scan.findingCount} finding${scan.findingCount == 1 ? '' : 's'}',
                ),
              ),
              const SizedBox(height: 12),
              if (scan.findings.isEmpty)
                const Text('No privacy findings were reported.')
              else ...[
                const Text(
                  'Findings',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                for (final finding in scan.findings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('• $finding'),
                  ),
              ],
              if (scan.scannedAt != null) ...[
                const SizedBox(height: 8),
                Text('Scanned: ${_formatDate(scan.scannedAt!)}'),
              ],
            ],
          ),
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

class _MetadataDialog extends StatelessWidget {
  const _MetadataDialog({required this.filename, required this.metadata});

  final String filename;
  final DocumentMetadata metadata;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Metadata · $filename'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Document type'),
                subtitle: Text(
                  metadata.documentType.isEmpty ? 'Unclassified' : metadata.documentType,
                ),
                trailing: Text('${(metadata.confidence * 100).round()}%'),
              ),
              if (metadata.source.isNotEmpty) Text('Source: ${metadata.source}'),
              if (metadata.needsReview)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('This metadata needs review.'),
                ),
              const SizedBox(height: 12),
              if (metadata.fields.isEmpty)
                const Text('No extracted fields were returned.')
              else
                for (final entry in metadata.fields.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('${entry.key}: ${entry.value}'),
                  ),
            ],
          ),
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

class _PrivacyScanDialog extends StatelessWidget {
  const _PrivacyScanDialog({required this.filename, required this.scan});

  final String filename;
  final DocumentPrivacyScan scan;

  @override
  Widget build(BuildContext context) {
    final hasFindings = scan.findingCount > 0;
    return AlertDialog(
      title: Text('Privacy scan · $filename'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Chip(
                avatar: Icon(
                  hasFindings ? Icons.warning_amber_outlined : Icons.verified_outlined,
                ),
                label: Text(
                  '${scan.findingCount} finding${scan.findingCount == 1 ? '' : 's'}',
                ),
              ),
              if (scan.piiTypes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('PII types: ${scan.piiTypes.join(', ')}'),
              ],
              const SizedBox(height: 12),
              if (scan.findings.isEmpty)
                const Text('No privacy findings were reported.')
              else
                for (final finding in scan.findings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text('• $finding'),
                  ),
              if (scan.scannedAt != null) ...[
                const SizedBox(height: 8),
                Text('Scanned: ${_formatDate(scan.scannedAt!)}'),
              ],
            ],
          ),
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

class _RiskAssessmentDialog extends StatelessWidget {
  const _RiskAssessmentDialog({required this.risk});

  final RequestRiskAssessment risk;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Request risk assessment'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Chip(label: Text('${risk.level} · ${risk.score.toStringAsFixed(1)}')),
              if (risk.rationale.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(risk.rationale),
              ],
              if (risk.recommendedAction.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Recommended action: ${risk.recommendedAction}'),
              ],
              if (risk.factors.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Risk factors', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                for (final factor in risk.factors)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('• $factor'),
                  ),
              ],
              if (risk.modelVersion.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Model: ${risk.modelVersion}'),
              ],
            ],
          ),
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

class _CorrectionDialog extends StatefulWidget {
  @override
  State<_CorrectionDialog> createState() => _CorrectionDialogState();
}

class _CorrectionDialogState extends State<_CorrectionDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Correct extracted text'),
      content: SizedBox(
        width: 600,
        child: TextField(
          controller: _controller,
          autofocus: true,
          minLines: 8,
          maxLines: 16,
          decoration: const InputDecoration(
            hintText: 'Paste or type the corrected OCR text',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Save correction'),
        ),
      ],
    );
  }
}

class _AiReviewDecision {
  const _AiReviewDecision({required this.value, required this.note});

  final String value;
  final String note;
}

class _AiReviewDialog extends StatefulWidget {
  const _AiReviewDialog();

  @override
  State<_AiReviewDialog> createState() => _AiReviewDialogState();
}

class _AiReviewDialogState extends State<_AiReviewDialog> {
  final _noteController = TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Review AI result'),
      content: TextField(
        controller: _noteController,
        minLines: 3,
        maxLines: 6,
        decoration: const InputDecoration(
          labelText: 'Review note (optional)',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(
            _AiReviewDecision(
              value: 'reject',
              note: _noteController.text.trim(),
            ),
          ),
          child: const Text('Reject'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _AiReviewDecision(
              value: 'approve',
              note: _noteController.text.trim(),
            ),
          ),
          child: const Text('Approve'),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label),
      backgroundColor: color.withValues(alpha: 0.12),
      side: BorderSide(color: color.withValues(alpha: 0.24)),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w700),
    );
  }
}

class _EmptyDocuments extends StatelessWidget {
  const _EmptyDocuments();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.folder_open_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 12),
              Text(
                'No documents attached',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'Upload a PDF, image, DOC, or DOCX file to begin processing.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentError extends StatelessWidget {
  const _DocumentError({required this.message, required this.onRetry});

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

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}

String _mimeType(String fileType) {
  return switch (fileType.toLowerCase()) {
    'pdf' => 'application/pdf',
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'doc' => 'application/msword',
    'docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    _ => 'application/octet-stream',
  };
}

IconData _fileIcon(String fileType) {
  return switch (fileType.toLowerCase()) {
    'jpg' || 'jpeg' || 'png' => Icons.image_outlined,
    'pdf' => Icons.picture_as_pdf_outlined,
    'doc' || 'docx' => Icons.article_outlined,
    _ => Icons.insert_drive_file_outlined,
  };
}

Color _processingColor(BuildContext context, String status) {
  final colors = Theme.of(context).colorScheme;
  return switch (status) {
    'COMPLETED' => Colors.green.shade700,
    'FAILED' => colors.error,
    'PROCESSING' => colors.primary,
    _ => colors.onSurfaceVariant,
  };
}

Color _ocrColor(BuildContext context, String status) {
  final colors = Theme.of(context).colorScheme;
  return switch (status) {
    'SUCCESS' || 'MANUAL_CORRECTED' => Colors.green.shade700,
    'FAILED' || 'LOW_CONFIDENCE' => colors.error,
    'PENDING' => colors.primary,
    _ => colors.onSurfaceVariant,
  };
}

Color _scanColor(BuildContext context, String status) {
  final colors = Theme.of(context).colorScheme;
  return switch (status) {
    'CLEAN' => Colors.green.shade700,
    'INFECTED' || 'ERROR' => colors.error,
    'SCANNING' => colors.primary,
    _ => colors.onSurfaceVariant,
  };
}
