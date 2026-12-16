import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import '../data/request_models.dart';
import '../data/requests_repository.dart';

class ShareLinksDialog extends StatefulWidget {
  const ShareLinksDialog({
    super.key,
    required this.repository,
    required this.requestId,
  });

  final RequestsRepository repository;
  final int requestId;

  @override
  State<ShareLinksDialog> createState() => _ShareLinksDialogState();
}

class _ShareLinksDialogState extends State<ShareLinksDialog> {
  late Future<List<RequestShareLink>> _future;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.fetchShareLinks(widget.requestId);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Public share links'),
      content: SizedBox(
        width: 720,
        height: 520,
        child: FutureBuilder<List<RequestShareLink>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError && !snapshot.hasData) {
              return Center(child: Text('${snapshot.error}'));
            }
            final links = snapshot.data ?? const <RequestShareLink>[];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _creating ? null : _create,
                    icon: _creating
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_link_outlined),
                    label: const Text('Create link'),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: links.isEmpty
                      ? const Center(
                          child: Text('No share links have been created.'),
                        )
                      : ListView.separated(
                          itemCount: links.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (context, index) =>
                              _ShareLinkTile(
                                link: links[index],
                                onCopy: _copy,
                                onRevoke: links[index].isActive
                                    ? () => _revoke(links[index])
                                    : null,
                              ),
                        ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Future<void> _create() async {
    final values = await showDialog<_ShareLinkDraft>(
      context: context,
      builder: (_) => const _ShareLinkFormDialog(),
    );
    if (values == null) return;
    setState(() => _creating = true);
    try {
      await widget.repository.createShareLink(
        requestId: widget.requestId,
        title: values.title,
        expiresInDays: values.expiresInDays,
        allowSummaryView: values.allowSummaryView,
        allowArchiveDownload: values.allowArchiveDownload,
      );
      if (!mounted) return;
      setState(() {
        _creating = false;
        _future = widget.repository.fetchShareLinks(widget.requestId);
      });
      _message('Share link created.');
    } catch (error) {
      if (!mounted) return;
      setState(() => _creating = false);
      _message('$error', error: true);
    }
  }

  Future<void> _revoke(RequestShareLink link) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revoke share link?'),
        content: Text('Anyone using “${link.title}” will lose access.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.revokeShareLink(
        requestId: widget.requestId,
        linkId: link.id,
      );
      if (!mounted) return;
      setState(() => _future = widget.repository.fetchShareLinks(widget.requestId));
      _message('Share link revoked.');
    } catch (error) {
      if (mounted) _message('$error', error: true);
    }
  }

  void _copy(String value) {
    Clipboard.setData(ClipboardData(text: value));
    _message('Link copied to clipboard.');
  }

  void _message(String message, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: error ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }
}

class _ShareLinkTile extends StatelessWidget {
  const _ShareLinkTile({
    required this.link,
    required this.onCopy,
    required this.onRevoke,
  });

  final RequestShareLink link;
  final ValueChanged<String> onCopy;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final state = !link.isActive
        ? 'Revoked'
        : link.isExpired
        ? 'Expired'
        : 'Active';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(link.isValid ? Icons.link_outlined : Icons.link_off_outlined),
      title: Text(link.title),
      subtitle: Text(
        '$state · ${link.accessCount} access${link.accessCount == 1 ? '' : 'es'}${link.expiresAt == null ? '' : ' · expires ${_formatDate(link.expiresAt!)}'}',
      ),
      trailing: Wrap(
        spacing: 2,
        children: [
          if (link.allowSummaryView)
            IconButton(
              tooltip: 'Copy public summary link',
              onPressed: () => onCopy(link.summaryUrl),
              icon: const Icon(Icons.summarize_outlined),
            ),
          if (link.archiveUrl != null)
            IconButton(
              tooltip: 'Copy archive link',
              onPressed: () => onCopy(link.archiveUrl!),
              icon: const Icon(Icons.archive_outlined),
            ),
          if (onRevoke != null)
            IconButton(
              tooltip: 'Revoke link',
              onPressed: onRevoke,
              icon: const Icon(Icons.link_off_outlined),
            ),
        ],
      ),
    );
  }
}

class _ShareLinkDraft {
  const _ShareLinkDraft({
    required this.title,
    required this.expiresInDays,
    required this.allowSummaryView,
    required this.allowArchiveDownload,
  });

  final String title;
  final int expiresInDays;
  final bool allowSummaryView;
  final bool allowArchiveDownload;
}

class _ShareLinkFormDialog extends StatefulWidget {
  const _ShareLinkFormDialog();

  @override
  State<_ShareLinkFormDialog> createState() => _ShareLinkFormDialogState();
}

class _ShareLinkFormDialogState extends State<_ShareLinkFormDialog> {
  final _titleController = TextEditingController();
  int _expiresInDays = 7;
  bool _allowSummaryView = true;
  bool _allowArchiveDownload = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create public share link'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Link title',
                hintText: 'External review',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: _expiresInDays,
              decoration: const InputDecoration(labelText: 'Expires after'),
              items: [1, 3, 7, 14, 30]
                  .map((days) => DropdownMenuItem(value: days, child: Text('$days days')))
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => _expiresInDays = value);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Public summary'),
              value: _allowSummaryView,
              onChanged: (value) => setState(() => _allowSummaryView = value),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Archive download'),
              value: _allowArchiveDownload,
              onChanged: (value) => setState(() => _allowArchiveDownload = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _ShareLinkDraft(
              title: _titleController.text.trim(),
              expiresInDays: _expiresInDays,
              allowSummaryView: _allowSummaryView,
              allowArchiveDownload: _allowArchiveDownload,
            ),
          ),
          child: const Text('Create'),
        ),
      ],
    );
  }
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}
