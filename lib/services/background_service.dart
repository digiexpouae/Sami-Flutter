/// Background service for tracking user location and providing notifications
/// based on geofencing with a specific reference point.
///
/// Features:
/// - Tracks user location every 10 seconds
/// - Calculates distance from reference point (-8.058835, 111.928830)
/// - Provides notifications when user is inside or outside the 200-meter radius
/// - Displays current distance in foreground service notification
/// - Auto check-out when user is outside the 200-meter radius
///
/// Notifications will show:
/// - "You are within the 200-meter radius from the reference point" when inside radius
/// - "You are outside the 200-meter radius from the reference point" when outside radius
library;

import 'dart:async';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/widgets.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../utils/utils.dart';

// Geofence coordinates
const double radiusMeters = 500.0;

Future<void> initializeService() async {
  final service = FlutterBackgroundService();

  if (kDebugMode) {
    print('Initializing background service...');
  }

  // Check location permissions first
  final locationPermission = await Geolocator.checkPermission();
  if (locationPermission == LocationPermission.denied ||
      locationPermission == LocationPermission.deniedForever) {
    if (kDebugMode) {
      print('Location permission denied, cannot start background service');
    }
    return;
  }

  // Get settings from SharedPreferences
  final prefs = await SharedPreferences.getInstance();
  final url = prefs.getString('url');
  final key = prefs.getString('key');
  final isCheckedOut = prefs.getBool('is_checked_out') ?? false;

  if (kDebugMode) {
    print('Service initialization - Settings:');
    print('URL exists: ${url != null}');
    print('Key exists: ${key != null}');
    print('isCheckedOut: $isCheckedOut');
  }

  if (url == null || key == null) {
    if (kDebugMode) {
      print('Missing required settings for service initialization');
    }
    return;
  }

  if (kDebugMode) {
    print('AwesomeNotifications initialized');
  }

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onStart,
      isForegroundMode: true,
      notificationChannelId: 'location_tracking',
      initialNotificationTitle: 'Location Tracking',
      initialNotificationContent: 'Tracking your location',
      foregroundServiceNotificationId: 888,
    ),
    iosConfiguration: IosConfiguration(
      onForeground: onStart,
      onBackground: onIosBackground,
    ),
  );

  if (kDebugMode) {
    print('Background service configured');
  }

  try {
    // Start the service immediately
    await service.startService();
    if (kDebugMode) {
      print('Background service started');
    }
  } catch (e) {
    if (kDebugMode) {
      print('Error starting background service: $e');
    }
  }
}

@pragma('vm:entry-point')
Future<bool> onIosBackground(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kDebugMode) {
    print('iOS background service started');
  }
  return true;
}

@pragma('vm:entry-point')
Future<void> onStart(ServiceInstance service) async {
  WidgetsFlutterBinding.ensureInitialized();

  final prefs = await SharedPreferences.getInstance();
  final bool isCheckedOut = prefs.getBool('is_checked_out') ?? false;

  if (kDebugMode) {
    print('Background service started');
    print('Initial isCheckedOut status: $isCheckedOut');
  }

  if (service is AndroidServiceInstance) {
    service.setAsForegroundService();
    service.setForegroundNotificationInfo(
      title: 'Location Tracking',
      content: 'Initializing location tracking...',
    );
  }

  service.on('stopService').listen((event) {
    service.stopSelf();
    if (kDebugMode) {
      print('Service stopped');
    }
  });

  // Check immediately on start
  await checkGeofenceStatus(service, prefs);

  // Then check periodically
  Timer.periodic(const Duration(seconds: 30), (timer) async {
    if (kDebugMode) {
      print('Periodic check triggered');
    }
    await checkGeofenceStatus(service, prefs);
  });
}

Future<void> checkGeofenceStatus(
  ServiceInstance service,
  SharedPreferences prefs,
) async {
  try {
    // Get saved area data
    final selectedAreaLat = prefs.getString('selected_area_lat');
    final selectedAreaLongt = prefs.getString('selected_area_longt');
    final token = prefs.getString('token');
    final workerId = prefs.getInt('id');
    final getUrl = prefs.getString('url');
    final getKey = prefs.getString('key');
    final areaId = prefs.getString('selected_area_id');
    final bool isCheckedOut = prefs.getBool('is_checked_out') ?? false;

    if (kDebugMode) {
      print('Checking geofence status:');
      print('isCheckedOut: $isCheckedOut');
      print('selectedAreaLat: $selectedAreaLat');
      print('selectedAreaLongt: $selectedAreaLongt');
      print('token exists: ${token != null}');
      print('workerId: $workerId');
      print('URL: $getUrl');
      print('Key: $getKey');
      print('Area ID: $areaId');
    }

    // Skip if already checked out or missing data
    if (isCheckedOut) {
      if (kDebugMode) {
        print('Already checked out, skipping check');
      }
      return;
    }

    if (selectedAreaLat == null ||
        selectedAreaLongt == null ||
        token == null ||
        workerId == null ||
        getUrl == null ||
        getKey == null ||
        areaId == null) {
      if (kDebugMode) {
        print('Missing required data for geofence check:');
        if (selectedAreaLat == null) print('- selectedAreaLat is null');
        if (selectedAreaLongt == null) print('- selectedAreaLongt is null');
        if (token == null) print('- token is null');
        if (workerId == null) print('- workerId is null');
        if (getUrl == null) print('- getUrl is null');
        if (getKey == null) print('- getKey is null');
        if (areaId == null) print('- areaId is null');
      }
      return;
    }

    // Get current position with high accuracy
    final position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
      forceAndroidLocationManager: true,
    );

    if (kDebugMode) {
      print(
        'Got current position: ${position.latitude}, ${position.longitude}',
      );
    }

    // Safely parse coordinates
    double areaLat, areaLongt;
    try {
      areaLat = double.parse(selectedAreaLat);
      areaLongt = double.parse(selectedAreaLongt);
    } catch (e) {
      if (kDebugMode) {
        print('Error parsing coordinates: $e');
      }
      return;
    }

    // Calculate distance from reference point
    final distance = Geolocator.distanceBetween(
      areaLat,
      areaLongt,
      position.latitude,
      position.longitude,
    );

    if (kDebugMode) {
      print('Distance from area: $distance meters');
      print('Radius limit: $radiusMeters meters');
    }

    // Check if user is inside or outside the radius
    final isInsideRadius = distance <= radiusMeters;

    if (kDebugMode) {
      print('Is inside radius: $isInsideRadius');
    }

    // Update foreground service notification
    if (service is AndroidServiceInstance) {
      service.setForegroundNotificationInfo(
        title: 'Location Tracking',
        content:
            'Distance from area: ${distance.toStringAsFixed(2)}m (${isInsideRadius ? "Inside" : "Outside"} radius)',
      );
    }

    // Auto check-out if outside radius
    if (!isInsideRadius) {
      if (kDebugMode) {
        print('Distance > 200m, attempting auto check-out');
      }

      try {
        // Send check-out request
        final dio = Dio();
        dio.options.headers['content-Type'] = 'application/json';
        dio.options.headers["authorization"] = "Bearer $token";

        final utils = Utils();
        final uri =
            utils.getRealUrl(getUrl, 'api/attendance/apiSaveAttendance');

        if (kDebugMode) {
          print('Preparing check-out request:');
          print('URL: $uri');
          print('Token: ${token.substring(0, 10)}...');
        }

        final formData = FormData.fromMap({
          'key': getKey,
          'worker_id': workerId,
          'q': 'out',
          'lat': position.latitude,
          'longt': position.longitude,
          'area_id': areaId,
          'is_auto_checkout': true,
        });

        if (kDebugMode) {
          print('Check-out request data:');
          print('Worker ID: $workerId');
          print('Position: ${position.latitude}, ${position.longitude}');
          print('Area ID: $areaId');
          print('URL: $getUrl');
          print('Key: $getKey');
        }

        if (kDebugMode) {
          print('Sending check-out request...');
        }

        final response = await dio.post(uri, data: formData);

        if (kDebugMode) {
          print('Server response received:');
          print('Status code: ${response.statusCode}');
          print('Response data: ${response.data}');
        }

        if (response.data['message'] == 'Success!') {
          await prefs.setBool('is_checked_out', true);

          if (kDebugMode) {
            print('Auto check-out successful');
          }

          // Send notification for successful check-out
          await AwesomeNotifications().createNotification(
            content: NotificationContent(
              id: 1,
              channelKey: 'location_tracking',
              title: 'Auto Check-out',
              body:
                  'You have been automatically checked out because you left the radius',
              icon: 'resource://drawable/ic_notification',
            ),
          );
        } else {
          if (kDebugMode) {
            print('Auto check-out failed: ${response.data['message']}');
          }
        }
      } catch (e) {
        if (kDebugMode) {
          print('Error during auto check-out: $e');
          print('Error stack trace: ${StackTrace.current}');
        }
      }
    }
  } catch (e) {
    if (kDebugMode) {
      print('Error in background service: $e');
      print('Error stack trace: ${StackTrace.current}');
    }
  }
}
