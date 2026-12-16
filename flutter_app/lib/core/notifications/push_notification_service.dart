import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

class PushNotification {
  const PushNotification({
    required this.title,
    required this.body,
    required this.data,
  });

  final String title;
  final String body;
  final Map<String, dynamic> data;

  factory PushNotification.fromMessage(RemoteMessage message) {
    return PushNotification(
      title: message.notification?.title ?? 'DocFlow notification',
      body: message.notification?.body ?? '',
      data: message.data,
    );
  }
}

class PushNotificationService {
  PushNotificationService._();

  static FirebaseMessaging? _messaging;
  static final ValueNotifier<PushNotification?> latest =
      ValueNotifier<PushNotification?>(null);

  static Future<void> initialize() async {
    try {
      await Firebase.initializeApp();
      final messaging = FirebaseMessaging.instance;
      _messaging = messaging;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      FirebaseMessaging.onMessage.listen((message) {
        latest.value = PushNotification.fromMessage(message);
      });
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        latest.value = PushNotification.fromMessage(message);
      });
      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        latest.value = PushNotification.fromMessage(initialMessage);
      }
      await messaging.getToken();
    } on FirebaseException catch (error) {
      debugPrint('Push notifications are not configured: ${error.message}');
    } catch (error) {
      debugPrint('Push notifications are unavailable: $error');
    }
  }

  static Future<String?> getToken() async {
    try {
      return await (_messaging ?? FirebaseMessaging.instance).getToken();
    } catch (_) {
      return null;
    }
  }
}
