import 'package:flutter/material.dart';

import 'app.dart';
import 'core/notifications/push_notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PushNotificationService.initialize();
  runApp(DocFlowApp(initialDeepLink: Uri.base));
}
