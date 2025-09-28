import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceInfoService {
  const DeviceInfoService._();

  static Future<Map<String, String>> getDeviceInfo() async {
    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    final Map<String, String> deviceData = {};

    try {
      // Get package info first
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      deviceData['app_version'] = packageInfo.version;

      // Try to get stored device ID first
      final prefs = await SharedPreferences.getInstance();
      final String? storedDeviceId = prefs.getString('device_id');

      if (Platform.isAndroid) {
        try {
          final AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;

          // Create a more stable device ID using multiple identifiers
          final String deviceId = storedDeviceId ??
              _generateStableDeviceId(
                androidInfo.id,
                androidInfo.brand,
                androidInfo.model,
                androidInfo.manufacturer,
                androidInfo.product,
                androidInfo.device,
                androidInfo.fingerprint,
              );

          // Store the device ID for future use
          if (storedDeviceId == null) {
            await prefs.setString('device_id', deviceId);
          }

          deviceData['device_id'] = deviceId;
          deviceData['device_name'] =
              '${androidInfo.brand} ${androidInfo.model}';
          deviceData['device_model'] = androidInfo.model;
          deviceData['platform'] = 'android';
        } catch (e) {
          if (kDebugMode) {
            print('Error getting Android device info: $e');
          }
          // Use stored device ID or generate fallback
          final String deviceId = storedDeviceId ??
              'android_${DateTime.now().millisecondsSinceEpoch}';
          if (storedDeviceId == null) {
            await prefs.setString('device_id', deviceId);
          }

          deviceData['device_id'] = deviceId;
          deviceData['device_name'] = 'Android Device';
          deviceData['device_model'] = 'Unknown';
          deviceData['platform'] = 'android';
        }
      } else if (Platform.isIOS) {
        try {
          final IosDeviceInfo iosInfo = await deviceInfo.iosInfo;

          // Create a more stable device ID using multiple identifiers
          final String deviceId = storedDeviceId ??
              _generateStableDeviceId(
                iosInfo.identifierForVendor,
                iosInfo.name,
                iosInfo.model,
                iosInfo.systemName,
                iosInfo.systemVersion,
                iosInfo.localizedModel,
                iosInfo.utsname.machine,
              );

          // Store the device ID for future use
          if (storedDeviceId == null) {
            await prefs.setString('device_id', deviceId);
          }

          deviceData['device_id'] = deviceId;
          deviceData['device_name'] = iosInfo.name;
          deviceData['device_model'] = iosInfo.model;
          deviceData['platform'] = 'ios';
        } catch (e) {
          if (kDebugMode) {
            print('Error getting iOS device info: $e');
          }
          // Use stored device ID or generate fallback
          final String deviceId =
              storedDeviceId ?? 'ios_${DateTime.now().millisecondsSinceEpoch}';
          if (storedDeviceId == null) {
            await prefs.setString('device_id', deviceId);
          }

          deviceData['device_id'] = deviceId;
          deviceData['device_name'] = 'iOS Device';
          deviceData['device_model'] = 'Unknown';
          deviceData['platform'] = 'ios';
        }
      } else {
        // Fallback for other platforms
        final String deviceId = storedDeviceId ??
            'unknown_${DateTime.now().millisecondsSinceEpoch}';
        if (storedDeviceId == null) {
          await prefs.setString('device_id', deviceId);
        }

        deviceData['device_id'] = deviceId;
        deviceData['device_name'] = 'Unknown Device';
        deviceData['device_model'] = 'Unknown';
        deviceData['platform'] = 'unknown';
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error getting device info: $e');
      }
      // Try to get stored device ID as last resort
      try {
        final prefs = await SharedPreferences.getInstance();
        final String? storedDeviceId = prefs.getString('device_id');

        if (storedDeviceId != null) {
          deviceData['device_id'] = storedDeviceId;
        } else {
          deviceData['device_id'] =
              'fallback_${DateTime.now().millisecondsSinceEpoch}';
          await prefs.setString('device_id', deviceData['device_id']!);
        }
      } catch (prefError) {
        deviceData['device_id'] =
            'fallback_${DateTime.now().millisecondsSinceEpoch}';
      }

      deviceData['device_name'] = 'Unknown Device';
      deviceData['device_model'] = 'Unknown';
      deviceData['platform'] = 'unknown';
      deviceData['app_version'] = '1.0.0';
    }

    if (kDebugMode) {
      print('Device info result: $deviceData');
    }

    return deviceData;
  }

  /// Generate a stable device ID using multiple device identifiers
  static String _generateStableDeviceId(
    String? id,
    String? brand,
    String? model,
    String? manufacturer,
    String? product,
    String? device,
    String? fingerprint,
  ) {
    // Combine multiple identifiers to create a more stable ID
    final List<String> identifiers = [
      id ?? '',
      brand ?? '',
      model ?? '',
      manufacturer ?? '',
      product ?? '',
      device ?? '',
      fingerprint ?? '',
    ].where((id) => id.isNotEmpty).toList();

    if (identifiers.isEmpty) {
      return 'device_${DateTime.now().millisecondsSinceEpoch}';
    }

    // Create a hash from the combined identifiers
    final String combined = identifiers.join('_');
    final int hash = combined.hashCode;

    // Ensure positive hash and convert to hex
    final String hashHex =
        (hash.abs() % 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');

    return 'device_$hashHex';
  }

  /// Clear stored device ID (useful for testing or device reset)
  static Future<void> clearStoredDeviceId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('device_id');
    } catch (e) {
      if (kDebugMode) {
        print('Error clearing stored device ID: $e');
      }
    }
  }
}
