import 'package:flutter/material.dart';

import '../data/request_models.dart';
import '../data/requests_repository.dart';

class OfflineDraftsDialog extends StatefulWidget {
  const OfflineDraftsDialog({
    super.key,
    required this.repository,
    required this.onOpen,
  });

  final RequestsRepository repository;
  final ValueChanged<OfflineRequestDraft> onOpen;

  @override
  State<OfflineDraftsDialog> createState() => _OfflineDraftsDialogState();
}

class _OfflineDraftsDialogState extends State<OfflineDraftsDialog> {
  late Future<List<OfflineRequestDraft>> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.fetchOfflineDrafts();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Offline request drafts'),
      content: SizedBox(
        width: 620,
        height: 420,
        child: FutureBuilder<List<OfflineRequestDraft>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final drafts = snapshot.data ?? const <OfflineRequestDraft>[];
            if (drafts.isEmpty) {
              return const Center(child: Text('No offline drafts saved on this device.'));
            }
            return ListView.separated(
              itemCount: drafts.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final draft = drafts[index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.cloud_off_outlined),
                  title: Text(draft.title),
                  subtitle: Text('${draft.category} · ${draft.priority} · saved ${_formatDate(draft.savedAt)}'),
                  onTap: () => widget.onOpen(draft),
                  trailing: IconButton(
                    tooltip: 'Delete draft',
                    onPressed: () async {
                      await widget.repository.deleteOfflineDraft(draft.id);
                      if (mounted) setState(() => _future = widget.repository.fetchOfflineDrafts());
                    },
                    icon: const Icon(Icons.delete_outline),
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}
