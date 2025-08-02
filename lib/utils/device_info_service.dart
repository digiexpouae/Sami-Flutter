import 'dart:io';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/foundation.dart';

class DeviceInfoService {
  const DeviceInfoService._();

  static Future<Map<String, String>> getDeviceInfo() async {
    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    final PackageInfo packageInfo = await PackageInfo.fromPlatform();

    final Map<String, String> deviceData = {};

    try {
      if (Platform.isAndroid) {
        final AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
        deviceData['device_id'] = androidInfo.id;
        deviceData['device_name'] = '${androidInfo.brand} ${androidInfo.model}';
        deviceData['device_model'] = androidInfo.model;
        deviceData['platform'] = 'android';
        deviceData['app_version'] = packageInfo.version;
      } else if (Platform.isIOS) {
        final IosDeviceInfo iosInfo = await deviceInfo.iosInfo;
        deviceData['device_id'] = iosInfo.identifierForVendor ?? '';
        deviceData['device_name'] = iosInfo.name;
        deviceData['device_model'] = iosInfo.model;
        deviceData['platform'] = 'ios';
        deviceData['app_version'] = packageInfo.version;
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error getting device info: $e');
      }
    }

    return deviceData;
  }
}
