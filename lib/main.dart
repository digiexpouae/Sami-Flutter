import 'package:saami_attendance/config/firebase_config.dart';
import 'package:saami_attendance/screen/scan_qr_page.dart';
import 'package:saami_attendance/utils/strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:saami_attendance/services/background_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final firebaseConfig = FirebaseConfig();
  await firebaseConfig.initializeFirebase();

  // Initialize notifications
  await AwesomeNotifications().initialize(
    null, // null = use default app icon
    [
      NotificationChannel(
        channelKey: 'location_tracking',
        channelName: 'Location Tracking',
        channelDescription: 'Notifications for location tracking',
        defaultColor: const Color(0xFF9D50DD),
        ledColor: const Color(0xFF9D50DD),
        importance: NotificationImportance.Low,
        channelShowBadge: true,
        playSound: false,
        enableVibration: false,
      ),
      NotificationChannel(
        channelKey: 'firebase_notifications',
        channelName: 'Firebase Notifications',
        channelDescription: 'Notifications from Firebase',
        defaultColor: const Color(0xFF9D50DD),
        ledColor: const Color(0xFF9D50DD),
        importance: NotificationImportance.High,
        channelShowBadge: true,
        playSound: true,
        defaultRingtoneType: DefaultRingtoneType.Ringtone,
        enableVibration: true,
        enableLights: true,
        criticalAlerts: true,
      ),
    ],
  );

  if (kDebugMode) {
    print('Initializing background service...');
  }

  // Initialize background service
  try {
    await initializeService();
    if (kDebugMode) {
      print('Background service initialized successfully');
    }
  } catch (e) {
    if (kDebugMode) {
      print('Error initializing background service: $e');
    }
  }

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: mainTitle,
      theme: ThemeData.light().copyWith(
        colorScheme: ColorScheme.fromSwatch().copyWith(
          // change the appbar color
          primary: const Color(0xFF0E67B4),
        ),
      ),
      home: const ScanQrPage(),
    );
  }
}
