import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../data/documents_repository.dart';
import 'ai_review_queue_page.dart';
import 'document_manager_page.dart';
import '../../requests/data/request_models.dart';
import '../../requests/data/requests_repository.dart';

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({
    super.key,
    required this.requestsRepository,
    required this.documentsRepository,
    this.currentUserId,
    this.canReviewAi = false,
  });

  final RequestsRepository requestsRepository;
  final DocumentsRepository documentsRepository;
  final int? currentUserId;
  final bool canReviewAi;

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  late Future<RequestPage> _requestsFuture;

  @override
  void initState() {
    super.initState();
    _requestsFuture = widget.requestsRepository.fetchRequests();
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
              child: FutureBuilder<RequestPage>(
                future: _requestsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 300,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _DocumentsLandingError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final requests =
                      snapshot.data?.results ??
                      const <ApprovalRequestSummary>[];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Documents',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Choose an approval request to view private attachments and processing status.',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (widget.canReviewAi) ...[
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: _openAiReviewQueue,
                            icon: const Icon(Icons.fact_check_outlined),
                            label: const Text('Open AI review queue'),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (requests.isEmpty)
                        const _NoDocumentRequests()
                      else
                        for (final request in requests) ...[
                          _RequestDocumentCard(
                            request: request,
                            onOpen: () => _openDocuments(request),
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
    );
  }

  Future<void> _refresh() async {
    final future = widget.requestsRepository.fetchRequests();
    setState(() {
      _requestsFuture = future;
    });
    try {
      await future;
    } catch (_) {
      // FutureBuilder renders the error after refresh completes.
    }
  }

  void _reload() {
    setState(() {
      _requestsFuture = widget.requestsRepository.fetchRequests();
    });
  }

  Future<void> _openAiReviewQueue() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            AIReviewQueuePage(repository: widget.documentsRepository),
      ),
    );
  }

  Future<void> _openDocuments(ApprovalRequestSummary request) async {
    try {
      final detail = await widget.requestsRepository.fetchRequest(request.id);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => DocumentManagerPage(
            repository: widget.documentsRepository,
            requestId: request.id,
            requestNumber: request.requestNumber,
            canUpload:
                detail.status == 'DRAFT' &&
                detail.createdById == widget.currentUserId,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

class _RequestDocumentCard extends StatelessWidget {
  const _RequestDocumentCard({required this.request, required this.onOpen});

  final ApprovalRequestSummary request;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final details = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.requestNumber,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  request.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text('Status: ${_humanize(request.status)}'),
              ],
            );
            final button = OutlinedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.folder_open_outlined),
              label: const Text('Manage documents'),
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

class _NoDocumentRequests extends StatelessWidget {
  const _NoDocumentRequests();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: Text(
            'No requests are available for document management.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

class _DocumentsLandingError extends StatelessWidget {
  const _DocumentsLandingError({required this.message, required this.onRetry});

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

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
