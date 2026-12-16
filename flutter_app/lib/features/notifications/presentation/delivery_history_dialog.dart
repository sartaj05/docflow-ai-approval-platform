import 'package:flutter/material.dart';

import '../data/notification_models.dart';
import '../data/notifications_repository.dart';

class DeliveryHistoryDialog extends StatefulWidget {
  const DeliveryHistoryDialog({super.key, required this.repository});

  final NotificationsRepository repository;

  @override
  State<DeliveryHistoryDialog> createState() => _DeliveryHistoryDialogState();
}

class _DeliveryHistoryDialogState extends State<DeliveryHistoryDialog> {
  late Future<NotificationDeliveryPage> _future;
  final Set<int> _retrying = <int>{};

  @override
  void initState() {
    super.initState();
    _future = widget.repository.fetchDeliveryHistory();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Notification delivery history'),
      content: SizedBox(
        width: 760,
        height: 520,
        child: FutureBuilder<NotificationDeliveryPage>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError && !snapshot.hasData) {
              return Center(child: Text('${snapshot.error}'));
            }
            final deliveries = snapshot.data?.results ??
                const <NotificationDelivery>[];
            if (deliveries.isEmpty) {
              return const Center(child: Text('No notification deliveries recorded.'));
            }
            return ListView.separated(
              itemCount: deliveries.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final delivery = deliveries[index];
                final failed = delivery.status.toUpperCase() == 'FAILED';
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    failed ? Icons.error_outline : Icons.mark_email_read_outlined,
                    color: failed ? Theme.of(context).colorScheme.error : null,
                  ),
                  title: Text(delivery.subject),
                  subtitle: Text(
                    '${delivery.channel} · ${delivery.status} · ${delivery.recipientEmail}${delivery.error.isEmpty ? '' : '\n${delivery.error}'}',
                  ),
                  isThreeLine: delivery.error.isNotEmpty,
                  trailing: delivery.canRetry
                      ? IconButton(
                          tooltip: 'Retry delivery',
                          onPressed: _retrying.contains(delivery.id)
                              ? null
                              : () => _retry(delivery),
                          icon: _retrying.contains(delivery.id)
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.refresh_outlined),
                        )
                      : null,
                );
              },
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

  Future<void> _retry(NotificationDelivery delivery) async {
    setState(() => _retrying.add(delivery.id));
    try {
      await widget.repository.retryDelivery(delivery.id);
      if (!mounted) return;
      setState(() {
        _retrying.remove(delivery.id);
        _future = widget.repository.fetchDeliveryHistory();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _retrying.remove(delivery.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$error'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}
