import 'package:flutter/material.dart';

import '../data/collaboration_models.dart';
import '../data/collaboration_repository.dart';

class CollaborationCard extends StatefulWidget {
  const CollaborationCard({
    super.key,
    required this.repository,
    required this.requestId,
  });

  final CollaborationRepository repository;
  final int requestId;

  @override
  State<CollaborationCard> createState() => _CollaborationCardState();
}

class _CollaborationCardState extends State<CollaborationCard> {
  late Future<_CollaborationData> _dataFuture;
  final _commentController = TextEditingController();
  bool _posting = false;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<_CollaborationData> _loadData() async {
    final timelineFuture = widget.repository.fetchTimeline(widget.requestId);
    final discussionFuture = widget.repository.fetchDiscussion(
      widget.requestId,
    );
    final auditFuture = widget.repository
        .fetchAudit(widget.requestId)
        .catchError((_) => const <AuditEntry>[]);
    final values = await Future.wait<Object?>([
      timelineFuture,
      discussionFuture,
      auditFuture,
    ]);
    return _CollaborationData(
      timeline: values[0] as List<TimelineItem>,
      discussion: values[1] as List<DiscussionComment>,
      audit: values[2] as List<AuditEntry>,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
        child: FutureBuilder<_CollaborationData>(
          future: _dataFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError && !snapshot.hasData) {
              return _ErrorState(
                message: snapshot.error.toString(),
                onRetry: _reload,
              );
            }
            final data = snapshot.data;
            if (data == null) return const SizedBox.shrink();
            return DefaultTabController(
              length: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Collaboration',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const TabBar(
                    isScrollable: true,
                    tabs: [
                      Tab(text: 'Timeline'),
                      Tab(text: 'Discussion'),
                      Tab(text: 'Audit'),
                    ],
                  ),
                  SizedBox(
                    height: 390,
                    child: TabBarView(
                      children: [
                        _TimelineList(items: data.timeline),
                        _DiscussionPanel(
                          comments: data.discussion,
                          controller: _commentController,
                          posting: _posting,
                          onPost: _postComment,
                        ),
                        _AuditList(entries: data.audit),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  void _reload() => setState(() => _dataFuture = _loadData());

  Future<void> _postComment() async {
    final message = _commentController.text.trim();
    if (message.isEmpty || _posting) return;
    setState(() => _posting = true);
    try {
      await widget.repository.addComment(
        requestId: widget.requestId,
        message: message,
      );
      _commentController.clear();
      if (mounted) {
        setState(() {
          _posting = false;
          _dataFuture = _loadData();
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _posting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not post comment: $error')));
    }
  }
}

class _CollaborationData {
  const _CollaborationData({
    required this.timeline,
    required this.discussion,
    required this.audit,
  });

  final List<TimelineItem> timeline;
  final List<DiscussionComment> discussion;
  final List<AuditEntry> audit;
}

class _TimelineList extends StatelessWidget {
  const _TimelineList({required this.items});

  final List<TimelineItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyTab(message: 'No timeline events yet.');
    }
    return ListView.separated(
      padding: const EdgeInsets.only(top: 12),
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final item = items[index];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(child: Icon(Icons.bolt_outlined)),
          title: Text(item.title),
          subtitle: Text(
            [
              if (item.actor != null) item.actor!,
              if (item.description.isNotEmpty) item.description,
              if (item.timestamp != null) _formatDate(item.timestamp!),
            ].join(' • '),
          ),
        );
      },
    );
  }
}

class _DiscussionPanel extends StatelessWidget {
  const _DiscussionPanel({
    required this.comments,
    required this.controller,
    required this.posting,
    required this.onPost,
  });

  final List<DiscussionComment> comments;
  final TextEditingController controller;
  final bool posting;
  final VoidCallback onPost;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: comments.isEmpty
              ? const _EmptyTab(message: 'No discussion comments yet.')
              : ListView.separated(
                  padding: const EdgeInsets.only(top: 12),
                  itemCount: comments.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final comment = comments[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const CircleAvatar(
                        child: Icon(Icons.person_outline),
                      ),
                      title: Text(comment.author ?? 'Workspace member'),
                      subtitle: Text(comment.message),
                      trailing: comment.mentionedUsers.isEmpty
                          ? null
                          : Tooltip(
                              message: comment.mentionedUsers
                                  .map((user) => '@$user')
                                  .join(', '),
                              child: const Icon(Icons.alternate_email),
                            ),
                    );
                  },
                ),
        ),
        TextField(
          controller: controller,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'Add a comment or mention @username',
            suffixIcon: IconButton(
              onPressed: posting ? null : onPost,
              icon: posting
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_outlined),
              tooltip: 'Post comment',
            ),
          ),
          onSubmitted: (_) => onPost(),
        ),
      ],
    );
  }
}

class _AuditList extends StatelessWidget {
  const _AuditList({required this.entries});

  final List<AuditEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const _EmptyTab(message: 'Audit history is unavailable or empty.');
    }
    return ListView.separated(
      padding: const EdgeInsets.only(top: 12),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final entry = entries[index];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(child: Icon(Icons.history)),
          title: Text(entry.action),
          subtitle: Text(
            [
              entry.message,
              if (entry.actor != null) entry.actor!,
              if (entry.createdAt != null) _formatDate(entry.createdAt!),
            ].join(' • '),
          ),
        );
      },
    );
  }
}

class _EmptyTab extends StatelessWidget {
  const _EmptyTab({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(child: Text(message, textAlign: TextAlign.center));
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}
