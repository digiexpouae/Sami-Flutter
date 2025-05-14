import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
// import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

class FirebaseMessagingService {
  Future<void> initialize() async {
    await Firebase.initializeApp();

    // Request permission for iOS
    await FirebaseMessaging.instance.requestPermission();

    // Get FCM token
    final String? token = await FirebaseMessaging.instance.getToken();
    if (kDebugMode) {
      print('FCM Token: $token');
    }
    if (token != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('fcm_token', token);
    }

    // Handle background messages
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      if (kDebugMode) {
        print('Got a message whilst in the foreground!');
        print('Message data: ${message.data}');
      }

      // Check if user is admin (role = 1)
      final prefs = await SharedPreferences.getInstance();
      final int? userRole = prefs.getInt('role');

      if (message.notification != null && userRole == 1) {
        if (kDebugMode) {
          print(
            'Message also contained a notification: ${message.notification}',
          );
        }
        showNotification(
          message.notification!.title!,
          message.notification!.body!,
        );
      }
    });

    // Handle when app is opened from notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) async {
      if (kDebugMode) {
        print('A new onMessageOpenedApp event was published!');
      }

      // Check if user is admin (role = 1)
      final prefs = await SharedPreferences.getInstance();
      final int? userRole = prefs.getInt('role');

      if (userRole == 1) {
        // Handle the message and navigate to appropriate screen
      }
    });
  }

  Future<void> showNotification(String title, String body) async {
    await AwesomeNotifications().createNotification(
      content: NotificationContent(
        id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
        channelKey: 'firebase_notifications',
        title: title,
        body: body,
      ),
    );
  }

  Future<String?> getFcmToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('fcm_token');
  }
}

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  if (kDebugMode) {
    print('Handling a background message: ${message.messageId}');
  }
}
