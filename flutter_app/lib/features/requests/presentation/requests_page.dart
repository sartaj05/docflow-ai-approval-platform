import 'dart:async';

import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../../../core/network/api_client.dart';
import '../../documents/data/documents_repository.dart';
import '../../documents/presentation/document_manager_page.dart';
import '../../collaboration/data/collaboration_repository.dart';
import '../../collaboration/presentation/collaboration_card.dart';
import '../data/request_models.dart';
import '../data/requests_repository.dart';
import 'request_form_page.dart';
import 'share_links_dialog.dart';
import 'offline_drafts_dialog.dart';
import 'watch_card.dart';

class RequestsPage extends StatefulWidget {
  const RequestsPage({super.key, required this.repository, this.currentUserId});

  final RequestsRepository repository;
  final int? currentUserId;

  @override
  State<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<RequestsPage>
    with WidgetsBindingObserver {
  late Future<RequestPage> _requestsFuture;
  bool _loadingMore = false;
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _requestsFuture = widget.repository.fetchRequests();
    _syncTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => widget.repository.syncPendingMutations(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.repository.syncPendingMutations());
    }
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
              child: _RequestsContent(
                future: _requestsFuture,
                onRetry: _setRequestsFuture,
                onOpen: _openDetail,
                onCreate: _openCreate,
                loadingMore: _loadingMore,
                onLoadMore: _loadMore,
                onOpenDrafts: _openOfflineDrafts,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _refresh() async {
    final future = widget.repository.fetchRequests();
    setState(() {
      _requestsFuture = future;
    });
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the request error state after the refresh ends.
    }
  }

  void _setRequestsFuture() {
    setState(() {
      _requestsFuture = widget.repository.fetchRequests();
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final current = await _requestsFuture;
    if (!current.hasNext) return;
    setState(() => _loadingMore = true);
    try {
      final next = await widget.repository.fetchRequests(
        page: current.nextPage,
      );
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _requestsFuture = Future.value(current.append(next));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_errorMessage(error))));
    }
  }

  Future<void> _openCreate() async {
    final created = await Navigator.of(context).push<ApprovalRequestDetail>(
      MaterialPageRoute<ApprovalRequestDetail>(
        builder: (_) => RequestFormPage(repository: widget.repository),
      ),
    );
    if (created != null && mounted) _setRequestsFuture();
  }

  Future<void> _openOfflineDrafts() async {
    await showDialog<void>(
      context: context,
      builder: (_) => OfflineDraftsDialog(
        repository: widget.repository,
        onOpen: (draft) async {
          Navigator.of(context).pop();
          await Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => RequestFormPage(
                repository: widget.repository,
                initialDraft: draft,
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openDetail(ApprovalRequestSummary request) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RequestDetailPage(
          repository: widget.repository,
          requestId: request.id,
          requestNumber: request.requestNumber,
          currentUserId: widget.currentUserId,
        ),
      ),
    );
  }
}

class _RequestsContent extends StatelessWidget {
  const _RequestsContent({
    required this.future,
    required this.onRetry,
    required this.onOpen,
    required this.onCreate,
    required this.loadingMore,
    required this.onLoadMore,
    required this.onOpenDrafts,
  });

  final Future<RequestPage> future;
  final VoidCallback onRetry;
  final ValueChanged<ApprovalRequestSummary> onOpen;
  final VoidCallback onCreate;
  final bool loadingMore;
  final VoidCallback onLoadMore;
  final VoidCallback onOpenDrafts;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<RequestPage>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const SizedBox(
            height: 320,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError && !snapshot.hasData) {
          return _RequestError(
            message: _errorMessage(snapshot.error),
            onRetry: onRetry,
          );
        }

        final page = snapshot.data;
        if (page == null || page.results.isEmpty) {
          return _EmptyRequests(onCreate: onCreate, onOpenDrafts: onOpenDrafts);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _RequestsHeader(
              count: page.count,
              onCreate: onCreate,
              onOpenDrafts: onOpenDrafts,
            ),
            const SizedBox(height: 20),
            for (final request in page.results) ...[
              _RequestCard(request: request, onTap: () => onOpen(request)),
              const SizedBox(height: 12),
            ],
            if (page.hasNext)
              Align(
                alignment: Alignment.center,
                child: OutlinedButton.icon(
                  onPressed: loadingMore ? null : onLoadMore,
                  icon: loadingMore
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.expand_more),
                  label: Text(loadingMore ? 'Loading...' : 'Load more'),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RequestsHeader extends StatelessWidget {
  const _RequestsHeader({
    required this.count,
    required this.onCreate,
    required this.onOpenDrafts,
  });

  final int count;
  final VoidCallback onCreate;
  final VoidCallback onOpenDrafts;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Requests',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Approval requests visible in your organization workspace.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onOpenDrafts,
                  icon: const Icon(Icons.cloud_off_outlined),
                  label: const Text('Offline drafts'),
                ),
                FilledButton.icon(
                  onPressed: onCreate,
                  icon: const Icon(Icons.add),
                  label: const Text('New request'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        Chip(
          avatar: const Icon(Icons.description_outlined, size: 18),
          label: Text('$count total ${count == 1 ? 'request' : 'requests'}'),
        ),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.onTap});

  final ApprovalRequestSummary request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.requestNumber,
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          request.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _RequestChip(
                    label: _humanize(request.status),
                    color: _statusColor(context, request.status),
                  ),
                  _RequestChip(
                    label: _humanize(request.priority),
                    color: _priorityColor(context, request.priority),
                  ),
                  if (request.riskLevel != null)
                    _RequestChip(
                      label: 'Risk: ${_humanize(request.riskLevel!)}',
                      color: _riskColor(context, request.riskLevel!),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  _RequestMeta(
                    icon: Icons.category_outlined,
                    label: _humanize(request.category),
                  ),
                  if (request.departmentName != null)
                    _RequestMeta(
                      icon: Icons.business_outlined,
                      label: request.departmentName!,
                    ),
                  _RequestMeta(
                    icon: Icons.calendar_today_outlined,
                    label: 'Created ${_formatDate(context, request.createdAt)}',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RequestDetailPage extends StatefulWidget {
  const RequestDetailPage({
    super.key,
    required this.repository,
    required this.requestId,
    this.requestNumber,
    this.currentUserId,
  });

  final RequestsRepository repository;
  final int requestId;
  final String? requestNumber;
  final int? currentUserId;

  @override
  State<RequestDetailPage> createState() => _RequestDetailPageState();
}

class _RequestDetailPageState extends State<RequestDetailPage> {
  late Future<ApprovalRequestDetail> _requestFuture;
  late final DocumentsRepository _documentsRepository;
  late final CollaborationRepository _collaborationRepository;
  String? _actionError;
  bool _actionInProgress = false;
  bool _certificateDownloading = false;

  @override
  void initState() {
    super.initState();
    _requestFuture = widget.repository.fetchRequest(widget.requestId);
    _documentsRepository = DocumentsRepository(
      apiClient: widget.repository.apiClient,
      token: widget.repository.token,
    );
    _collaborationRepository = CollaborationRepository(
      apiClient: widget.repository.apiClient,
      token: widget.repository.token,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.requestNumber ?? 'Request details')),
      body: FutureBuilder<ApprovalRequestDetail>(
        future: _requestFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError && !snapshot.hasData) {
            return _RequestError(
              message: _errorMessage(snapshot.error),
              onRetry: () => setState(() {
                _requestFuture = widget.repository.fetchRequest(
                  widget.requestId,
                );
              }),
            );
          }
          final request = snapshot.data;
          if (request == null) {
            return const Center(child: Text('Request was not found.'));
          }
          final canManage =
              request.createdById != null &&
              request.createdById == widget.currentUserId;
          return _RequestDetailContent(
            request: request,
            canManage: canManage,
            actionError: _actionError,
            actionInProgress: _actionInProgress,
            onEdit: () => _editRequest(request),
            onSubmit: () => _runAction(
              action: () => widget.repository.submitRequest(request.id),
            ),
            onCancel: () => _runAction(
              action: () => widget.repository.cancelRequest(request.id),
            ),
            onOpenDocuments: () => _openDocuments(request, canManage),
            onOpenShareLinks: () => _openShareLinks(request),
            onDownloadCertificate: () => _downloadCertificate(request),
            certificateDownloading: _certificateDownloading,
            watchRepository: widget.repository,
            currentUserId: widget.currentUserId,
            collaborationRepository: _collaborationRepository,
          );
        },
      ),
    );
  }

  Future<void> _openDocuments(
    ApprovalRequestDetail request,
    bool canManage,
  ) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DocumentManagerPage(
          repository: _documentsRepository,
          requestId: request.id,
          requestNumber: request.requestNumber,
          canUpload: canManage && request.status == 'DRAFT',
        ),
      ),
    );
  }

  Future<void> _downloadCertificate(ApprovalRequestDetail request) async {
    setState(() => _certificateDownloading = true);
    try {
      final response = await widget.repository.downloadCertificate(request.id);
      final savedUri = await FilePicker.saveFile(
        fileName: '${request.requestNumber}_certificate.pdf',
        bytes: response.bodyBytes,
        mimeType: 'application/pdf',
      );
      if (!mounted) return;
      setState(() => _certificateDownloading = false);
      if (savedUri != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved ${request.requestNumber}_certificate.pdf.'),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _certificateDownloading = false);
      setState(() => _actionError = _errorMessage(error));
    }
  }

  Future<void> _openShareLinks(ApprovalRequestDetail request) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ShareLinksDialog(
        repository: widget.repository,
        requestId: request.id,
      ),
    );
  }

  Future<void> _editRequest(ApprovalRequestDetail request) async {
    final updated = await Navigator.of(context).push<ApprovalRequestDetail>(
      MaterialPageRoute<ApprovalRequestDetail>(
        builder: (_) => RequestFormPage(
          repository: widget.repository,
          initialRequest: request,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _actionError = null;
        _requestFuture = Future.value(updated);
      });
    }
  }

  Future<void> _runAction({
    required Future<ApprovalRequestDetail> Function() action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm action'),
        content: const Text('Continue with this request action?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _actionError = null;
      _actionInProgress = true;
    });
    try {
      final updated = await action();
      if (!mounted) return;
      setState(() {
        _actionInProgress = false;
        _requestFuture = Future.value(updated);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _actionInProgress = false;
        _actionError = _errorMessage(error);
      });
    }
  }
}

class _RequestDetailContent extends StatelessWidget {
  const _RequestDetailContent({
    required this.request,
    required this.canManage,
    required this.actionError,
    required this.actionInProgress,
    required this.onEdit,
    required this.onSubmit,
    required this.onCancel,
    required this.onOpenDocuments,
    required this.onOpenShareLinks,
    required this.onDownloadCertificate,
    required this.certificateDownloading,
    required this.watchRepository,
    required this.currentUserId,
    required this.collaborationRepository,
  });

  final ApprovalRequestDetail request;
  final bool canManage;
  final String? actionError;
  final bool actionInProgress;
  final VoidCallback onEdit;
  final VoidCallback onSubmit;
  final VoidCallback onCancel;
  final VoidCallback onOpenDocuments;
  final VoidCallback onOpenShareLinks;
  final VoidCallback onDownloadCertificate;
  final bool certificateDownloading;
  final RequestsRepository watchRepository;
  final int? currentUserId;
  final CollaborationRepository collaborationRepository;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailSummaryCard(request: request),
                if (canManage) ...[
                  const SizedBox(height: 16),
                  _RequestActionPanel(
                    request: request,
                    error: actionError,
                    inProgress: actionInProgress,
                    onEdit: onEdit,
                    onSubmit: onSubmit,
                    onCancel: onCancel,
                  ),
                ],
                const SizedBox(height: 16),
                _DocumentsAccessCard(onOpen: onOpenDocuments),
                if (request.status == 'APPROVED') ...[
                  const SizedBox(height: 16),
                  _ShareLinksAccessCard(onOpen: onOpenShareLinks),
                  const SizedBox(height: 16),
                  _CertificateCard(
                    repository: watchRepository,
                    requestId: request.id,
                    onDownload: onDownloadCertificate,
                    downloading: certificateDownloading,
                  ),
                  const SizedBox(height: 16),
                  _SignatureCard(
                    repository: watchRepository,
                    requestId: request.id,
                    currentUserId: currentUserId,
                  ),
                  const SizedBox(height: 16),
                  _ExternalSignatureCard(
                    repository: watchRepository,
                    requestId: request.id,
                  ),
                ],
                const SizedBox(height: 16),
                RequestWatchCard(
                  repository: watchRepository,
                  requestId: request.id,
                  currentUserId: currentUserId,
                ),
                const SizedBox(height: 16),
                CollaborationCard(
                  repository: collaborationRepository,
                  requestId: request.id,
                ),
                const SizedBox(height: 16),
                _DetailSection(
                  title: 'Description',
                  icon: Icons.notes_outlined,
                  child: Text(
                    request.description.isEmpty
                        ? 'No description provided.'
                        : request.description,
                  ),
                ),
                if (request.riskNotes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _DetailSection(
                    title: 'Risk notes',
                    icon: Icons.warning_amber_outlined,
                    child: Text(request.riskNotes),
                  ),
                ],
                if (request.aiSummary.isNotEmpty ||
                    request.aiCategory.isNotEmpty ||
                    request.aiExtractedData.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _AiSection(request: request),
                ],
                const SizedBox(height: 16),
                _DetailSection(
                  title: 'Request metadata',
                  icon: Icons.info_outline,
                  child: Column(
                    children: [
                      _DetailRow(
                        label: 'Created',
                        value: _formatDateTime(context, request.createdAt),
                      ),
                      _DetailRow(
                        label: 'Updated',
                        value: _formatDateTime(context, request.updatedAt),
                      ),
                      _DetailRow(
                        label: 'Submitted',
                        value: _formatDateTime(context, request.submittedAt),
                      ),
                      _DetailRow(
                        label: 'Workflow',
                        value: request.workflowName ?? 'Not assigned',
                      ),
                      _DetailRow(
                        label: 'Workflow version',
                        value: request.workflowVersion == 0
                            ? 'Not versioned'
                            : '${request.workflowVersion}',
                      ),
                      _DetailRow(
                        label: 'Current step',
                        value: '${request.currentStep}',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DocumentsAccessCard extends StatelessWidget {
  const _DocumentsAccessCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final details = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                  foregroundColor: Theme.of(
                    context,
                  ).colorScheme.onPrimaryContainer,
                  child: const Icon(Icons.folder_open_outlined),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Documents',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Upload, monitor OCR/AI processing, and securely download attachments.',
                      ),
                    ],
                  ),
                ),
              ],
            );
            final button = OutlinedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Open'),
            );
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  details,
                  const SizedBox(height: 14),
                  Align(alignment: Alignment.centerRight, child: button),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: details),
                const SizedBox(width: 12),
                button,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShareLinksAccessCard extends StatelessWidget {
  const _ShareLinksAccessCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final details = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                  foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                  child: const Icon(Icons.public_outlined),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Public sharing', style: TextStyle(fontWeight: FontWeight.w800)),
                      SizedBox(height: 4),
                      Text('Create expiring summary links and optional archive downloads.'),
                    ],
                  ),
                ),
              ],
            );
            final button = OutlinedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.link_outlined),
              label: const Text('Manage links'),
            );
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  details,
                  const SizedBox(height: 14),
                  Align(alignment: Alignment.centerRight, child: button),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: details),
                const SizedBox(width: 12),
                button,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CertificateCard extends StatefulWidget {
  const _CertificateCard({
    required this.repository,
    required this.requestId,
    required this.onDownload,
    required this.downloading,
  });

  final RequestsRepository repository;
  final int requestId;
  final VoidCallback onDownload;
  final bool downloading;

  @override
  State<_CertificateCard> createState() => _CertificateCardState();
}

class _CertificateCardState extends State<_CertificateCard> {
  late Future<ApprovalCertificate> _certificateFuture;

  @override
  void initState() {
    super.initState();
    _certificateFuture = widget.repository.fetchCertificate(widget.requestId);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: FutureBuilder<ApprovalCertificate>(
          future: _certificateFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return Text(_errorMessage(snapshot.error));
            }
            final certificate = snapshot.data;
            if (certificate == null) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      certificate.isValid
                          ? Icons.verified_outlined
                          : Icons.warning_amber_outlined,
                      color: certificate.isValid
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Approval certificate',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _DetailRow(label: 'Signed by', value: certificate.signedBy),
                _DetailRow(label: 'Role', value: certificate.signedByRole),
                _DetailRow(
                  label: 'Verification code',
                  value: certificate.verificationCode,
                ),
                const SizedBox(height: 8),
                Text(
                  'Certificate hash',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 4),
                SelectableText(
                  certificate.certificateHash,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: widget.downloading ? null : widget.onDownload,
                    icon: widget.downloading
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(
                      widget.downloading
                          ? 'Preparing...'
                          : 'Download certificate',
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SignatureCard extends StatefulWidget {
  const _SignatureCard({
    required this.repository,
    required this.requestId,
    required this.currentUserId,
  });

  final RequestsRepository repository;
  final int requestId;
  final int? currentUserId;

  @override
  State<_SignatureCard> createState() => _SignatureCardState();
}

class _SignatureCardState extends State<_SignatureCard> {
  late Future<ElectronicSignature> _signatureFuture;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _signatureFuture = widget.repository.fetchSignature(widget.requestId);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: FutureBuilder<ElectronicSignature>(
          future: _signatureFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return Text(_errorMessage(snapshot.error));
            }
            final signature = snapshot.data;
            if (signature == null) return const SizedBox.shrink();
            final canSign =
                signature.status == 'PENDING' &&
                signature.signerId == widget.currentUserId;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _signatureIcon(signature.status),
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Electronic signature',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Chip(label: Text(_humanize(signature.status))),
                  ],
                ),
                const SizedBox(height: 10),
                if (signature.status == 'NOT_REQUESTED')
                  const Text('Request an electronic signature after approval.'),
                if (signature.signer != null)
                  _DetailRow(label: 'Signer', value: signature.signer!),
                if (signature.requestedAt != null)
                  _DetailRow(
                    label: 'Requested',
                    value: _formatDateTime(context, signature.requestedAt),
                  ),
                if (signature.signedAt != null)
                  _DetailRow(
                    label: 'Signed',
                    value: _formatDateTime(context, signature.signedAt),
                  ),
                if (signature.declineReason.isNotEmpty)
                  _DetailRow(
                    label: 'Decline reason',
                    value: signature.declineReason,
                  ),
                if (signature.signatureHash.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Signature hash',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    signature.signatureHash,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (signature.status == 'NOT_REQUESTED')
                      FilledButton.tonalIcon(
                        onPressed: _busy ? null : _requestSignature,
                        icon: _busy
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_outlined),
                        label: const Text('Request signature'),
                      ),
                    if (canSign) ...[
                      FilledButton.icon(
                        onPressed: _busy ? null : _sign,
                        icon: const Icon(Icons.draw_outlined),
                        label: const Text('Sign electronically'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _decline,
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text('Decline'),
                      ),
                    ],
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  void _reload() {
    setState(
      () =>
          _signatureFuture = widget.repository.fetchSignature(widget.requestId),
    );
  }

  Future<void> _requestSignature() async {
    await _runAction(
      () => widget.repository.requestSignature(widget.requestId),
      successMessage: 'Electronic signature requested.',
    );
  }

  Future<void> _sign() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign electronically?'),
        content: const Text(
          'I agree to sign this approval electronically and confirm that this action represents my approval.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I consent and sign'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runAction(
      () => widget.repository.signRequest(widget.requestId),
      successMessage: 'Electronic signature completed.',
    );
  }

  Future<void> _decline() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _SignatureDeclineDialog(),
    );
    if (reason == null || reason.trim().isEmpty || !mounted) return;
    await _runAction(
      () => widget.repository.declineSignature(
        widget.requestId,
        reason: reason.trim(),
      ),
      successMessage: 'Electronic signature declined.',
    );
  }

  Future<void> _runAction(
    Future<ElectronicSignature> Function() action, {
    required String successMessage,
  }) async {
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      setState(() => _busy = false);
      _reload();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(successMessage)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

class _SignatureDeclineDialog extends StatefulWidget {
  const _SignatureDeclineDialog();

  @override
  State<_SignatureDeclineDialog> createState() =>
      _SignatureDeclineDialogState();
}

class _SignatureDeclineDialogState extends State<_SignatureDeclineDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Decline signature'),
      content: TextField(
        controller: _controller,
        minLines: 3,
        maxLines: 6,
        decoration: const InputDecoration(
          labelText: 'Reason',
          border: OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Decline'),
        ),
      ],
    );
  }
}

class _ExternalSignatureCard extends StatefulWidget {
  const _ExternalSignatureCard({
    required this.repository,
    required this.requestId,
  });

  final RequestsRepository repository;
  final int requestId;

  @override
  State<_ExternalSignatureCard> createState() => _ExternalSignatureCardState();
}

class _ExternalSignatureCardState extends State<_ExternalSignatureCard> {
  late Future<ExternalSignatureEnvelope?> _envelopeFuture;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _envelopeFuture = widget.repository.fetchSignatureEnvelope(
      widget.requestId,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: FutureBuilder<ExternalSignatureEnvelope?>(
          future: _envelopeFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LinearProgressIndicator();
            }
            if (snapshot.hasError) {
              return Text(_errorMessage(snapshot.error));
            }
            final envelope = snapshot.data;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.cloud_upload_outlined,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'External signature provider',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (envelope != null)
                      Chip(label: Text(_humanize(envelope.status))),
                  ],
                ),
                const SizedBox(height: 10),
                if (envelope == null) ...[
                  const Text(
                    'No external provider envelope has been sent for this request.',
                  ),
                  const SizedBox(height: 14),
                ] else ...[
                  _DetailRow(label: 'Provider', value: envelope.provider),
                  _DetailRow(label: 'External ID', value: envelope.externalId),
                  if (envelope.signingUrl.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Signing URL',
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 4),
                    SelectableText(envelope.signingUrl),
                  ],
                  const SizedBox(height: 14),
                ],
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _sendEnvelope,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_outlined),
                  label: Text(
                    envelope == null ? 'Send to provider' : 'Send again',
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _sendEnvelope() async {
    final providerId = await _showProviderIdDialog();
    if (providerId == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final envelope = await widget.repository.sendSignatureEnvelope(
        requestId: widget.requestId,
        providerConfigId: providerId,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _envelopeFuture = Future.value(envelope);
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Signature envelope sent.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<int?> _showProviderIdDialog() async {
    final controller = TextEditingController();
    final result = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Choose signature provider'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Provider configuration ID',
            helperText: 'Use the ID shown in Enterprise > External signatures.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              if (value != null && value > 0) Navigator.pop(context, value);
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }
}

IconData _signatureIcon(String status) {
  return switch (status) {
    'SIGNED' => Icons.verified_outlined,
    'DECLINED' || 'EXPIRED' => Icons.cancel_outlined,
    'PENDING' => Icons.draw_outlined,
    _ => Icons.edit_document,
  };
}

class _RequestActionPanel extends StatelessWidget {
  const _RequestActionPanel({
    required this.request,
    required this.error,
    required this.inProgress,
    required this.onEdit,
    required this.onSubmit,
    required this.onCancel,
  });

  final ApprovalRequestDetail request;
  final String? error;
  final bool inProgress;
  final VoidCallback onEdit;
  final VoidCallback onSubmit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final isDraft = request.status == 'DRAFT';
    final canCancel = const {
      'DRAFT',
      'SUBMITTED',
      'IN_REVIEW',
    }.contains(request.status);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Request actions',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (isDraft)
                  OutlinedButton.icon(
                    onPressed: inProgress ? null : onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit draft'),
                  ),
                if (isDraft)
                  FilledButton.icon(
                    onPressed: inProgress ? null : onSubmit,
                    icon: inProgress
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_outlined),
                    label: const Text('Submit for approval'),
                  ),
                if (canCancel)
                  OutlinedButton.icon(
                    onPressed: inProgress ? null : onCancel,
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Cancel request'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailSummaryCard extends StatelessWidget {
  const _DetailSummaryCard({required this.request});

  final ApprovalRequestDetail request;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              request.requestNumber,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              request.title,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _RequestChip(
                  label: _humanize(request.status),
                  color: _statusColor(context, request.status),
                ),
                _RequestChip(
                  label: _humanize(request.priority),
                  color: _priorityColor(context, request.priority),
                ),
                if (request.riskLevel != null)
                  _RequestChip(
                    label: 'Risk: ${_humanize(request.riskLevel!)}',
                    color: _riskColor(context, request.riskLevel!),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AiSection extends StatelessWidget {
  const _AiSection({required this.request});

  final ApprovalRequestDetail request;

  @override
  Widget build(BuildContext context) {
    return _DetailSection(
      title: 'AI analysis',
      icon: Icons.auto_awesome_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (request.aiCategory.isNotEmpty)
            _DetailRow(label: 'Category', value: request.aiCategory),
          if (request.aiSummary.isNotEmpty) ...[
            if (request.aiCategory.isNotEmpty) const Divider(height: 20),
            Text(request.aiSummary),
          ],
          if (request.aiExtractedData.isNotEmpty) ...[
            if (request.aiSummary.isNotEmpty) const Divider(height: 20),
            for (final entry in request.aiExtractedData.entries)
              _DetailRow(label: entry.key, value: '${entry.value}'),
          ],
        ],
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({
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
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 145,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Text(value.isEmpty ? '—' : value)),
        ],
      ),
    );
  }
}

class _RequestChip extends StatelessWidget {
  const _RequestChip({required this.label, required this.color});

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

class _RequestMeta extends StatelessWidget {
  const _RequestMeta({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}

class _EmptyRequests extends StatelessWidget {
  const _EmptyRequests({required this.onCreate, required this.onOpenDrafts});

  final VoidCallback onCreate;
  final VoidCallback onOpenDrafts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RequestsHeader(
          count: 0,
          onCreate: onCreate,
          onOpenDrafts: onOpenDrafts,
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    Icons.inbox_outlined,
                    size: 48,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No requests found',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Requests created in your workspace will appear here.',
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RequestError extends StatelessWidget {
  const _RequestError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 44,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              'Could not load requests',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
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

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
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

String _formatDate(BuildContext context, DateTime? value) {
  if (value == null) return 'unknown date';
  return MaterialLocalizations.of(context).formatMediumDate(value.toLocal());
}

String _formatDateTime(BuildContext context, DateTime? value) {
  if (value == null) return 'Not available';
  final local = value.toLocal();
  final date = MaterialLocalizations.of(context).formatMediumDate(local);
  final time = MaterialLocalizations.of(
    context,
  ).formatTimeOfDay(TimeOfDay.fromDateTime(local));
  return '$date, $time';
}

Color _statusColor(BuildContext context, String status) {
  final colors = Theme.of(context).colorScheme;
  return switch (status) {
    'APPROVED' => Colors.green.shade700,
    'REJECTED' || 'CANCELLED' => colors.error,
    'IN_REVIEW' || 'SUBMITTED' => colors.primary,
    _ => colors.onSurfaceVariant,
  };
}

Color _priorityColor(BuildContext context, String priority) {
  final colors = Theme.of(context).colorScheme;
  return switch (priority) {
    'URGENT' => colors.error,
    'HIGH' => Colors.deepOrange.shade700,
    'LOW' => colors.onSurfaceVariant,
    _ => colors.primary,
  };
}

Color _riskColor(BuildContext context, String risk) {
  final colors = Theme.of(context).colorScheme;
  return switch (risk) {
    'HIGH' => colors.error,
    'MEDIUM' => Colors.deepOrange.shade700,
    _ => Colors.green.shade700,
  };
}
