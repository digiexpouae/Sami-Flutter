import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saami_attendance/utils/device_info_service.dart';

class LogoutService {
  const LogoutService._();

  static Future<void> logout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('token');
      final url = prefs.getString('url');

      if (token != null && url != null) {
        final deviceInfo = await DeviceInfoService.getDeviceInfo();

        final Dio dio = Dio();
        await dio.post(
          '$url/api/logout',
          data: {
            'device_id': deviceInfo['device_id'],
          },
          options: Options(
            headers: {
              'Authorization': 'Bearer $token',
            },
          ),
        );
      }
    } catch (e) {
      // Handle error silently
      if (kDebugMode) {
        print('Logout error: $e');
      }
    }
  }
}
