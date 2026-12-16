import 'package:flutter/material.dart';

import '../data/approval_models.dart';
import '../data/approvals_repository.dart';

class ReminderHistoryDialog extends StatefulWidget {
  const ReminderHistoryDialog({super.key, required this.repository});

  final ApprovalsRepository repository;

  @override
  State<ReminderHistoryDialog> createState() => _ReminderHistoryDialogState();
}

class _ReminderHistoryDialogState extends State<ReminderHistoryDialog> {
  late Future<ApprovalReminderPage> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.repository.fetchReminderHistory();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Approval reminder history'),
      content: SizedBox(
        width: 720,
        height: 520,
        child: FutureBuilder<ApprovalReminderPage>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting &&
                !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError && !snapshot.hasData) {
              return Center(child: Text('${snapshot.error}'));
            }
            final reminders = snapshot.data?.results ?? const <ApprovalReminder>[];
            if (reminders.isEmpty) {
              return const Center(child: Text('No approval reminders have been sent.'));
            }
            return ListView.separated(
              itemCount: reminders.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, index) {
                final reminder = reminders[index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    child: Icon(Icons.notifications_active_outlined),
                  ),
                  title: Text(
                    '${reminder.requestNumber} · Step ${reminder.stepOrder}',
                  ),
                  subtitle: Text(
                    [
                      if (reminder.sentTo != null) 'To ${reminder.sentTo}',
                      if (reminder.sentBy != null) 'By ${reminder.sentBy}',
                      if (reminder.message.isNotEmpty) reminder.message,
                      if (reminder.createdAt != null)
                        _formatDateTime(reminder.createdAt!),
                    ].join(' · '),
                  ),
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
}

String _formatDateTime(DateTime value) {
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}
