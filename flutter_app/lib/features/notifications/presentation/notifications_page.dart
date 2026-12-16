import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/navigation/deep_link_router.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../requests/data/requests_repository.dart';
import '../../requests/presentation/requests_page.dart';
import '../data/notification_models.dart';
import '../data/notifications_repository.dart';
import 'delivery_history_dialog.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.repository});

  final NotificationsRepository repository;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  static const _notificationTypes = <String>[
    'REQUEST_ASSIGNED',
    'REQUEST_APPROVED',
    'REQUEST_REJECTED',
    'REQUEST_COMMENTED',
    'DOCUMENT_UPLOADED',
    'WORKFLOW_UPDATED',
    'SLA_REMINDER',
    'SLA_OVERDUE',
    'SLA_ESCALATED',
    'APPROVAL_REMINDER',
    'BULK_ACTION',
    'INFO',
  ];

  late Future<NotificationPage> _notificationsFuture;
  Timer? _pollingTimer;
  late final VoidCallback _pushListener;
  DateTime? _latestCreatedAt;
  String _status = 'all';
  String? _notificationType;
  int? _unreadCount;
  bool _markingAllRead = false;
  bool _loadingMore = false;
  final Set<int> _readingIds = <int>{};

  @override
  void initState() {
    super.initState();
    _notificationsFuture = _loadNotifications();
    _pollingTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _pollForUpdates(),
    );
    _pushListener = _handlePushNotification;
    PushNotificationService.latest.addListener(_pushListener);
    if (PushNotificationService.latest.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handlePushNotification();
      });
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    PushNotificationService.latest.removeListener(_pushListener);
    super.dispose();
  }

  void _handlePushNotification() {
    final push = PushNotificationService.latest.value;
    if (!mounted || push == null) return;
    _reload();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          push.body.isEmpty ? push.title : '${push.title}: ${push.body}',
        ),
      ),
    );
    final targetUrl = push.data['target_url'] ?? push.data['targetUrl'];
    if (targetUrl is String && targetUrl.isNotEmpty) {
      _openDeepLink(Uri.tryParse(targetUrl));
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
              child: FutureBuilder<NotificationPage>(
                future: _notificationsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 320,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _NotificationsError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }

                  final page =
                      snapshot.data ??
                      const NotificationPage(
                        count: 0,
                        unreadCount: 0,
                        next: null,
                        previous: null,
                        results: <AppNotification>[],
                      );
                  _unreadCount ??= page.unreadCount;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _NotificationsHeader(
                        unreadCount: _unreadCount ?? page.unreadCount,
                        onMarkAllRead: _markingAllRead || page.unreadCount == 0
                            ? null
                            : _markAllRead,
                        onOpenPreferences: _openPreferences,
                        onOpenDeliveryHistory: _openDeliveryHistory,
                      ),
                      const SizedBox(height: 20),
                      _NotificationFilters(
                        status: _status,
                        notificationType: _notificationType,
                        notificationTypes: _notificationTypes,
                        onStatusChanged: _changeStatus,
                        onTypeChanged: _changeType,
                      ),
                      const SizedBox(height: 18),
                      if (page.results.isEmpty)
                        const _EmptyNotifications()
                      else
                        for (final notification in page.results) ...[
                          _NotificationCard(
                            notification: notification,
                            reading: _readingIds.contains(notification.id),
                            onMarkRead: notification.isRead
                                ? null
                                : () => _markRead(notification),
                            onOpen: () => _openNotification(notification),
                          ),
                          const SizedBox(height: 12),
                        ],
                      if (page.hasNext)
                        Align(
                          alignment: Alignment.center,
                          child: OutlinedButton.icon(
                            onPressed: _loadingMore ? null : _loadMore,
                            icon: _loadingMore
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.expand_more),
                            label: Text(
                              _loadingMore ? 'Loading...' : 'Load more',
                            ),
                          ),
                        ),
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

  Future<NotificationPage> _loadNotifications({int page = 1}) async {
    final result = await widget.repository.fetchNotifications(
      status: _status,
      notificationType: _notificationType,
      page: page,
    );
    if (result.results.isNotEmpty) {
      final dates = result.results
          .map((notification) => notification.createdAt)
          .whereType<DateTime>();
      if (dates.isNotEmpty) {
        _latestCreatedAt = dates.reduce((a, b) => a.isAfter(b) ? a : b);
      }
    }
    _unreadCount = result.unreadCount;
    return result;
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final current = await _notificationsFuture;
    if (!current.hasNext) return;
    setState(() => _loadingMore = true);
    try {
      final next = await widget.repository.fetchNotifications(
        status: _status,
        notificationType: _notificationType,
        page: current.nextPage,
      );
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _notificationsFuture = Future.value(current.append(next));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      _showError(error);
    }
  }

  Future<void> _refresh() async {
    final future = _loadNotifications();
    setState(() {
      _notificationsFuture = future;
    });
    try {
      await future;
    } catch (_) {
      // FutureBuilder displays the API error after refresh completes.
    }
  }

  void _reload() {
    setState(() {
      _notificationsFuture = _loadNotifications();
    });
  }

  void _changeStatus(String status) {
    if (_status == status) return;
    setState(() {
      _status = status;
      _unreadCount = null;
      _notificationsFuture = _loadNotifications();
    });
  }

  void _changeType(String? type) {
    if (_notificationType == type) return;
    setState(() {
      _notificationType = type;
      _unreadCount = null;
      _notificationsFuture = _loadNotifications();
    });
  }

  Future<void> _pollForUpdates() async {
    if (!mounted) return;
    try {
      final updates = await widget.repository.fetchUpdates(
        since: _latestCreatedAt,
      );
      if (!mounted) return;
      if (updates.unreadCount != _unreadCount) {
        setState(() => _unreadCount = updates.unreadCount);
      }
      if (updates.latestCreatedAt != null &&
          (_latestCreatedAt == null ||
              updates.latestCreatedAt!.isAfter(_latestCreatedAt!))) {
        _latestCreatedAt = updates.latestCreatedAt;
      }
      if (updates.hasNew) _reload();
    } catch (_) {
      // Polling is best effort; the next interval or manual refresh retries.
    }
  }

  Future<void> _markRead(AppNotification notification) async {
    if (_readingIds.contains(notification.id)) return;
    setState(() => _readingIds.add(notification.id));
    try {
      await widget.repository.markRead(notification.id);
      if (!mounted) return;
      setState(() {
        _readingIds.remove(notification.id);
        if ((_unreadCount ?? 0) > 0) _unreadCount = (_unreadCount ?? 1) - 1;
      });
      _reload();
    } catch (error) {
      if (!mounted) return;
      setState(() => _readingIds.remove(notification.id));
      _showError(error);
    }
  }

  Future<void> _markAllRead() async {
    setState(() => _markingAllRead = true);
    try {
      await widget.repository.markAllRead();
      if (!mounted) return;
      setState(() => _markingAllRead = false);
      _reload();
    } catch (error) {
      if (!mounted) return;
      setState(() => _markingAllRead = false);
      _showError(error);
    }
  }

  Future<void> _openPreferences() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            NotificationPreferencesPage(repository: widget.repository),
      ),
    );
  }

  Future<void> _openDeliveryHistory() async {
    await showDialog<void>(
      context: context,
      builder: (_) => DeliveryHistoryDialog(repository: widget.repository),
    );
  }

  Future<void> _openNotification(AppNotification notification) async {
    if (!notification.isRead) await _markRead(notification);
    if (!mounted || notification.targetUrl.isEmpty) return;
    await _openDeepLink(Uri.tryParse(notification.targetUrl));
  }

  Future<void> _openDeepLink(Uri? uri) async {
    if (uri == null || !mounted) return;
    final target = DeepLinkTarget.parse(uri);
    if (target == null) return;
    final requestsRepository = RequestsRepository(
      apiClient: widget.repository.apiClient,
      token: widget.repository.token,
    );
    try {
      final request = await requestsRepository.fetchRequest(target.requestId);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => RequestDetailPage(
            repository: requestsRepository,
            requestId: request.id,
            requestNumber: request.requestNumber,
          ),
        ),
      );
    } catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_errorMessage(error)),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

class _NotificationsHeader extends StatelessWidget {
  const _NotificationsHeader({
    required this.unreadCount,
    required this.onMarkAllRead,
    required this.onOpenPreferences,
    required this.onOpenDeliveryHistory,
  });

  final int unreadCount;
  final VoidCallback? onMarkAllRead;
  final VoidCallback onOpenPreferences;
  final VoidCallback onOpenDeliveryHistory;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final actions = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: onOpenPreferences,
              icon: const Icon(Icons.tune),
              label: const Text('Preferences'),
            ),
            OutlinedButton.icon(
              onPressed: onOpenDeliveryHistory,
              icon: const Icon(Icons.outbox_outlined),
              label: const Text('Delivery history'),
            ),
            FilledButton.tonalIcon(
              onPressed: onMarkAllRead,
              icon: const Icon(Icons.done_all),
              label: const Text('Mark all read'),
            ),
          ],
        );
        final title = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Notifications',
              style: Theme.of(
                context,
              ).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Stay up to date with request, approval, document, and SLA activity.',
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Chip(
              avatar: const Icon(Icons.notifications_active_outlined, size: 18),
              label: Text('$unreadCount unread'),
            ),
          ],
        );
        if (constraints.maxWidth < 640) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 16), actions],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: title),
            actions,
          ],
        );
      },
    );
  }
}

class _NotificationFilters extends StatelessWidget {
  const _NotificationFilters({
    required this.status,
    required this.notificationType,
    required this.notificationTypes,
    required this.onStatusChanged,
    required this.onTypeChanged,
  });

  final String status;
  final String? notificationType;
  final List<String> notificationTypes;
  final ValueChanged<String> onStatusChanged;
  final ValueChanged<String?> onTypeChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final statusDropdown = DropdownButtonFormField<String>(
              initialValue: status,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Read status'),
              items: const [
                DropdownMenuItem(
                  value: 'all',
                  child: Text('All notifications'),
                ),
                DropdownMenuItem(value: 'unread', child: Text('Unread only')),
                DropdownMenuItem(value: 'read', child: Text('Read only')),
              ],
              onChanged: (value) {
                if (value != null) onStatusChanged(value);
              },
            );
            final typeDropdown = DropdownButtonFormField<String?>(
              initialValue: notificationType,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Notification type'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All types'),
                ),
                for (final type in notificationTypes)
                  DropdownMenuItem<String?>(
                    value: type,
                    child: Text(_humanize(type)),
                  ),
              ],
              onChanged: onTypeChanged,
            );
            if (constraints.maxWidth < 600) {
              return Column(
                children: [
                  statusDropdown,
                  const SizedBox(height: 12),
                  typeDropdown,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: statusDropdown),
                const SizedBox(width: 12),
                Expanded(child: typeDropdown),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.reading,
    required this.onMarkRead,
    required this.onOpen,
  });

  final AppNotification notification;
  final bool reading;
  final VoidCallback? onMarkRead;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: notification.isRead ? null : colors.primaryContainer.withAlpha(90),
      child: InkWell(
        onTap: notification.targetUrl.isEmpty ? null : onOpen,
        child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final details = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  notification.isRead
                      ? Icons.notifications_none_outlined
                      : Icons.notifications_active_outlined,
                  color: notification.isRead
                      ? colors.onSurfaceVariant
                      : colors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notification.title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(notification.message),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          Text(
                            _humanize(notification.notificationType),
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: colors.primary),
                          ),
                          if (notification.actorName != null)
                            Text('By ${notification.actorName}'),
                          if (notification.createdAt != null)
                            Text(_formatDate(context, notification.createdAt!)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
            final action = onMarkRead == null
                ? Chip(
                    avatar: const Icon(Icons.done, size: 16),
                    label: const Text('Read'),
                  )
                : TextButton.icon(
                    onPressed: reading ? null : onMarkRead,
                    icon: reading
                        ? const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.done),
                    label: const Text('Mark read'),
                  );
            if (constraints.maxWidth < 620) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [details, const SizedBox(height: 10), action],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: details),
                const SizedBox(width: 12),
                action,
              ],
            );
          },
        ),
        ),
      ),
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.notifications_none_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              const Text('No notifications match the selected filters.'),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationsError extends StatelessWidget {
  const _NotificationsError({required this.message, required this.onRetry});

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

class NotificationPreferencesPage extends StatefulWidget {
  const NotificationPreferencesPage({super.key, required this.repository});

  final NotificationsRepository repository;

  @override
  State<NotificationPreferencesPage> createState() =>
      _NotificationPreferencesPageState();
}

class _NotificationPreferencesPageState
    extends State<NotificationPreferencesPage> {
  late Future<NotificationPreferences> _preferencesFuture;
  final Set<String> _saving = <String>{};

  @override
  void initState() {
    super.initState();
    _preferencesFuture = widget.repository.fetchPreferences();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification preferences')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: FutureBuilder<NotificationPreferences>(
                future: _preferencesFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const SizedBox(
                      height: 260,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError && !snapshot.hasData) {
                    return _NotificationsError(
                      message: _errorMessage(snapshot.error),
                      onRetry: _reload,
                    );
                  }
                  final preferences =
                      snapshot.data ??
                      const NotificationPreferences(values: <String, bool>{});
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Choose how DocFlow delivers activity updates.',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 16),
                      _PreferenceSection(
                        title: 'Delivery',
                        preferences: preferences,
                        saving: _saving,
                        fields: const [
                          _PreferenceField(
                            'in_app_enabled',
                            'In-app notifications',
                          ),
                          _PreferenceField(
                            'email_enabled',
                            'Email notifications',
                          ),
                          _PreferenceField(
                            'daily_summary_email',
                            'Daily summary email',
                          ),
                        ],
                        onChanged: _changePreference,
                      ),
                      const SizedBox(height: 14),
                      _PreferenceSection(
                        title: 'Activity categories',
                        preferences: preferences,
                        saving: _saving,
                        fields: const [
                          _PreferenceField(
                            'watched_request_in_app',
                            'Watched requests in app',
                          ),
                          _PreferenceField(
                            'watched_request_email',
                            'Watched requests by email',
                          ),
                          _PreferenceField(
                            'comments_in_app',
                            'Comments in app',
                          ),
                          _PreferenceField(
                            'comments_email',
                            'Comments by email',
                          ),
                          _PreferenceField(
                            'approvals_in_app',
                            'Approvals in app',
                          ),
                          _PreferenceField(
                            'approvals_email',
                            'Approvals by email',
                          ),
                          _PreferenceField(
                            'documents_in_app',
                            'Documents in app',
                          ),
                          _PreferenceField(
                            'documents_email',
                            'Documents by email',
                          ),
                          _PreferenceField('ai_in_app', 'AI processing in app'),
                          _PreferenceField(
                            'ai_email',
                            'AI processing by email',
                          ),
                          _PreferenceField(
                            'reminders_in_app',
                            'Reminders in app',
                          ),
                          _PreferenceField(
                            'reminders_email',
                            'Reminders by email',
                          ),
                          _PreferenceField(
                            'certificates_in_app',
                            'Certificates in app',
                          ),
                          _PreferenceField(
                            'certificates_email',
                            'Certificates by email',
                          ),
                        ],
                        onChanged: _changePreference,
                      ),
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

  void _reload() {
    setState(() {
      _preferencesFuture = widget.repository.fetchPreferences();
    });
  }

  Future<void> _changePreference(String key, bool value) async {
    if (_saving.contains(key)) return;
    setState(() => _saving.add(key));
    try {
      final preferences = await widget.repository.updatePreferences({
        key: value,
      });
      if (!mounted) return;
      setState(() {
        _saving.remove(key);
        _preferencesFuture = Future.value(preferences);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving.remove(key));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_errorMessage(error)),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

class _PreferenceField {
  const _PreferenceField(this.key, this.label);

  final String key;
  final String label;
}

class _PreferenceSection extends StatelessWidget {
  const _PreferenceSection({
    required this.title,
    required this.preferences,
    required this.saving,
    required this.fields,
    required this.onChanged,
  });

  final String title;
  final NotificationPreferences preferences;
  final Set<String> saving;
  final List<_PreferenceField> fields;
  final Future<void> Function(String key, bool value) onChanged;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
              child: Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            for (final field in fields)
              SwitchListTile.adaptive(
                title: Text(field.label),
                value: preferences.get(field.key),
                onChanged: saving.contains(field.key)
                    ? null
                    : (value) => onChanged(field.key, value),
                secondary: saving.contains(field.key)
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : null,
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

String _formatDate(BuildContext context, DateTime date) {
  final local = date.toLocal();
  return MaterialLocalizations.of(context).formatShortDate(local);
}

String _errorMessage(Object? error) {
  if (error is ApiException) return error.message;
  return 'Check that the Django API is running and try again.';
}
