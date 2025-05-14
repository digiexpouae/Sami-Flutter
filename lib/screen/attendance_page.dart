import 'dart:async';

import 'package:saami_attendance/model/attendance.dart';
import 'package:saami_attendance/screen/main_menu_page.dart';
import 'package:saami_attendance/utils/strings.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:local_auth/local_auth.dart';
import 'package:progress_dialog_null_safe/progress_dialog_null_safe.dart';
import 'package:rflutter_alert/rflutter_alert.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_background_service/flutter_background_service.dart';

import '../database/db_helper.dart';
import '../model/settings.dart';
import '../utils/utils.dart';
import '../services/background_service.dart';

class AttendancePage extends StatefulWidget {
  final String? query;
  final String? title;

  const AttendancePage({super.key, this.query, this.title});

  @override
  AttendancePageState createState() => AttendancePageState();
}

class AttendancePageState extends State<AttendancePage> {
  // Progress dialog
  ProgressDialog? pr;

  final LocalAuthentication _localAuthentication = LocalAuthentication();

  // Database
  DbHelper dbHelper = DbHelper();

  // Utils
  Utils utils = Utils();

  // Model settings
  Settings? settings;

  // Global key scaffold
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // String
  String? getUrl,
      getKey,
      getQuery,
      getPath = 'api/attendance/apiSaveAttendance',
      mAccuracy,
      token;

  dynamic getId, _value;
  bool clickButton = false;
  int _attendanceCount = 0;
  final TextEditingController _reasonController = TextEditingController();

  // Geolocation
  Position? _currentPosition;
  late dynamic subscription;
  double setAccuracy = 200.0;

  // Area data
  String? _selectedAreaId, _selectedAreaName;
  String? _selectedAreaLat, _selectedAreaLongt;

  @override
  void initState() {
    super.initState();
    _initLocation();
    getPref();
    _loadAttendanceCount();
    _loadSelectedArea();
    _initProgressDialog();
  }

  Future<void> _initLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Test if location services are enabled.
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      utils.showAlertDialog(
        'Location services are disabled. Please enable the services',
        "warning",
        AlertType.warning,
        _scaffoldKey,
        isAnyButton: true,
      );
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        utils.showAlertDialog(
          'Location permissions are denied',
          "warning",
          AlertType.warning,
          _scaffoldKey,
          isAnyButton: true,
        );
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      utils.showAlertDialog(
        'Location permissions are permanently denied, we cannot request permissions.',
        "warning",
        AlertType.warning,
        _scaffoldKey,
        isAnyButton: true,
      );
      return;
    }

    // Get initial position
    try {
      final position = await Geolocator.getCurrentPosition();
      setState(() {
        _currentPosition = position;
      });
      _getAccuracyFromLatLng(_currentPosition!.accuracy);
    } catch (e) {
      if (kDebugMode) {
        print('Error getting initial position: $e');
      }
    }

    // Start position stream
    subscription = Geolocator.getPositionStream().listen(
      (Position position) {
        if (mounted) {
          setState(() {
            _currentPosition = position;
          });
          _getAccuracyFromLatLng(_currentPosition!.accuracy);
        }
      },
      onError: (e) {
        if (kDebugMode) {
          print('Error from position stream: $e');
        }
      },
    );
  }

  // Get address
  Future<void> _getAccuracyFromLatLng(double accuracy) async {
    final String strAccuracy = accuracy.toStringAsFixed(1);
    if (accuracy > setAccuracy) {
      mAccuracy = '$strAccuracy $attendanceNotAccurate';
    } else {
      mAccuracy = '$strAccuracy $attendanceAccurate';
    }
  }

  // Get settings data
  Future<void> getSettings() async {
    try {
      final getSettings = await dbHelper.getSettings(1);
      if (getSettings != null) {
        if (mounted) {
          setState(() {
            settings = getSettings;
            getUrl = getSettings.url;
            getKey = getSettings.key;
          });
        }

        // Save settings to SharedPreferences
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('url', getSettings.url ?? '');
        await prefs.setString('key', getSettings.key ?? '');

        if (kDebugMode) {
          print('Settings loaded and saved:');
          print('URL: ${getSettings.url}');
          print('Key: ${getSettings.key}');
          print('URL saved to prefs: ${prefs.getString('url')}');
          print('Key saved to prefs: ${prefs.getString('key')}');
        }
      } else {
        if (kDebugMode) {
          print('Settings not found in database');
        }
        if (mounted) {
          utils.showAlertDialog(
            "Settings not found. Please configure settings first.",
            "Error",
            AlertType.error,
            _scaffoldKey,
            isAnyButton: true,
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error loading settings: $e');
      }
      if (mounted) {
        utils.showAlertDialog(
          "Error loading settings: $e",
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
    }
  }

  // Add header here
  Dio contactServerViaDio() {
    final Dio dio = Dio();
    dio.options.headers['content-Type'] = 'application/json';
    dio.options.headers["authorization"] = "Bearer ${token!}";
    return dio;
  }

  // Load jumlah absensi dari SharedPreferences
  Future<void> _loadAttendanceCount() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCount = prefs.getInt('attendance_count');
    final lastDate = prefs.getString('last_attendance_date');
    final today = DateTime.now().toIso8601String().split('T')[0];

    if (kDebugMode) {
      print('Loading attendance count...');
      print('Saved count: $savedCount');
      print('Last date: $lastDate');
      print('Today: $today');
    }

    setState(() {
      _attendanceCount = savedCount ?? 0;
    });

    if (kDebugMode) {
      print('Loaded attendance count: $_attendanceCount');
    }
  }

  // Simpan jumlah absensi ke SharedPreferences
  Future<void> _saveAttendanceCount() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('attendance_count', _attendanceCount);
    if (kDebugMode) {
      print('Saved attendance count: $_attendanceCount');
    }
  }

  // Reset counter absensi setiap hari
  Future<void> _checkAndResetAttendanceCount() async {
    final prefs = await SharedPreferences.getInstance();
    final lastAttendanceDate = prefs.getString('last_attendance_date');
    final today = DateTime.now().toIso8601String().split('T')[0];

    if (kDebugMode) {
      print('Last attendance date: $lastAttendanceDate');
      print('Today: $today');
    }

    if (lastAttendanceDate != today) {
      setState(() {
        _attendanceCount = 0;
      });
      await _saveAttendanceCount();
      await prefs.setString('last_attendance_date', today);
      if (kDebugMode) {
        print('Reset attendance count to 0');
      }
    }
  }

  // Show dialog untuk alasan absensi kedua
  Future<void> _showReasonDialog() async {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Second Attendance Reason'),
          content: TextField(
            controller: _reasonController,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: 'Enter your reason for second attendance...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: const Text('Send'),
              onPressed: () {
                if (_reasonController.text.trim().isNotEmpty) {
                  Navigator.of(context).pop();
                  sendData();
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Please enter your attendance reason'),
                    ),
                  );
                }
              },
            ),
          ],
        );
      },
    );
  }

  // Modify getPref to handle null values properly and load settings
  Future<void> getPref() async {
    try {
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final int? tempId = preferences.getInt("id");
      final String? tempToken = preferences.getString("token");

      if (mounted) {
        setState(() {
          getId = tempId;
          token = tempToken;
        });
      }

      if (kDebugMode) {
        print('Preferences loaded:');
        print('ID: $tempId');
        print('Token: $tempToken');
      }

      if (tempId == null || tempToken == null) {
        if (mounted) {
          utils.showAlertDialog(
            "User data not found. Please login again.",
            "Error",
            AlertType.error,
            _scaffoldKey,
            isAnyButton: true,
          );
        }
        return;
      }

      // Load settings after getting user data
      await getSettings();

      // Validate all required data
      if (getUrl == null || getKey == null || getId == null || _value == null) {
        if (kDebugMode) {
          print('Missing required data:');
          print('URL: $getUrl');
          print('Key: $getKey');
          print('ID: $getId');
          print('Value: $_value');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error getting preferences: $e');
      }
      if (mounted) {
        utils.showAlertDialog(
          "Error loading user data: $e",
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
    }
  }

  // Modify _loadSelectedArea to handle errors and validate data
  Future<void> _loadSelectedArea() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? areaId = prefs.getString('selected_area_id');
      final String? areaName = prefs.getString('selected_area_name');
      final String? areaLat = prefs.getString('selected_area_lat');
      final String? areaLongt = prefs.getString('selected_area_longt');

      if (kDebugMode) {
        print('Loading area data:');
        print('Area ID: $areaId');
        print('Area Name: $areaName');
        print('Area Lat: $areaLat');
        print('Area Longt: $areaLongt');
      }

      if (mounted) {
        setState(() {
          _selectedAreaId = areaId;
          _selectedAreaName = areaName;
          _selectedAreaLat = areaLat;
          _selectedAreaLongt = areaLongt;
          _value = areaId;
        });
      }

      if (areaId == null || areaName == null) {
        if (kDebugMode) {
          print('No area selected');
        }
        if (mounted) {
          utils.showAlertDialog(
            "Please select an area in Settings first",
            "Warning",
            AlertType.warning,
            _scaffoldKey,
            isAnyButton: true,
          );
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error loading area data: $e');
      }
      if (mounted) {
        utils.showAlertDialog(
          "Error loading area data: $e",
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
    }
  }

  // Modify sendData to handle null values properly
  Future<void> sendData() async {
    if (!mounted) return;

    if (_currentPosition == null) {
      utils.showAlertDialog(
        'Waiting for location data. Please try again.',
        "warning",
        AlertType.warning,
        _scaffoldKey,
        isAnyButton: true,
      );
      return;
    }

    if (getUrl == null || getKey == null || getId == null || _value == null) {
      utils.showAlertDialog(
        'Missing required data. Please check your settings.',
        "Error",
        AlertType.error,
        _scaffoldKey,
        isAnyButton: true,
      );
      return;
    }

    await _showProgressDialog();

    try {
      // Get info for attendance
      final dataKey = getKey!;
      final dataQuery = getQuery ?? 'in';

      // Get user data from SharedPreferences
      final SharedPreferences preferences =
          await SharedPreferences.getInstance();
      final String? userName = preferences.getString("name");
      final int? userRole = preferences.getInt("role");

      // Add data to map
      final Map<String, dynamic> body = {
        'key': dataKey,
        'worker_id': getId,
        'q': dataQuery,
        'lat': _currentPosition!.latitude,
        'longt': _currentPosition!.longitude,
        'area_id': _value,
        'user_name': userName ?? '',
        'user_role': userRole ?? 0,
        'reason': (dataQuery == 'in' && _attendanceCount > 0)
            ? _reasonController.text
            : null,
        'is_auto_checkout': dataQuery == 'out' && !clickButton,
      };

      if (kDebugMode) {
        print('Sending attendance data:');
        print(
          'Position: ${_currentPosition!.latitude}, ${_currentPosition!.longitude}',
        );
        print('Area ID: $_value');
        print('Query: $dataQuery');
      }

      // Sending the data to server
      final uri = utils.getRealUrl(getUrl!, getPath);
      final Dio dio = contactServerViaDio();

      final FormData formData = FormData.fromMap(body);
      final response = await dio.post(uri, data: formData);

      final data = response.data;

      if (!mounted) return;

      // Show response from server via snackBar
      if (data['message'] == 'Success!') {
        // Increment attendance count only for check-in
        if (dataQuery == 'in') {
          _attendanceCount++;
          await _saveAttendanceCount();
          // Save URL and Key to SharedPreferences
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('url', getUrl!);
          await prefs.setString('key', getKey!);

          if (kDebugMode) {
            print('Incremented attendance count to: $_attendanceCount');
            print('Saved URL: $getUrl');
            print('Saved Key: $getKey');
          }

          // Initialize background service after successful check-in
          try {
            if (kDebugMode) {
              print('Initializing background service after check-in...');
            }

            // Stop any existing service first
            final service = FlutterBackgroundService();
            service.invoke('stopService');

            // Wait a moment for the service to stop
            await Future.delayed(const Duration(seconds: 1));

            // Initialize and start new service
            await initializeService();
            await service.startService();

            if (kDebugMode) {
              print('Background service initialized and started successfully');
            }
          } catch (e) {
            if (kDebugMode) {
              print('Error initializing background service after check-in: $e');
              print('Error stack trace: ${StackTrace.current}');
            }
          }
        }

        // Set the url and key
        // final Attendance attendance = Attendance(
        //   date: data['date']?.toString() ?? DateTime.now().toString(),
        //   time: data['time']?.toString() ?? DateTime.now().toString(),
        //   location: data['location']?.toString() ?? '',
        //   type: data['query']?.toString() ?? dataQuery,
        // );

        // Insert the settings
        // insertAttendance(attendance);

        // Hide the loading
        if (mounted) {
          subscription.cancel();
          await _hideProgressDialog();
          Alert(
            context: _scaffoldKey.currentContext!,
            type: AlertType.success,
            title: "Success",
            desc: "$attendanceShowAlert-$dataQuery $attendanceSuccessMs",
            buttons: [
              DialogButton(
                onPressed: () {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const MainMenuPage(),
                    ),
                    (Route<dynamic> route) => false,
                  );
                },
                width: 120,
                child: const Text(
                  okText,
                  style: TextStyle(color: Colors.white, fontSize: 20),
                ),
              ),
            ],
          ).show();
        }
      } else {
        if (mounted) {
          await _hideProgressDialog();
          String message =
              data['message']?.toString() ?? 'Unknown error occurred';
          AlertType alertType = AlertType.error;

          if (message == 'outside area') {
            message = outsideArea;
            alertType = AlertType.warning;
          } else if (message == 'location not found') {
            message = locationNotFound;
            alertType = AlertType.warning;
          } else if (message == 'already check-in') {
            message = alreadyCheckIn;
            alertType = AlertType.warning;
          } else if (message == 'check-in first') {
            message = checkInFirst;
            alertType = AlertType.warning;
          } else if (message == 'Error! Something Went Wrong!') {
            message = attendanceErrorServer;
          }

          utils.showAlertDialog(
            message,
            alertType == AlertType.warning ? "Warning" : "Error",
            alertType,
            _scaffoldKey,
            isAnyButton: true,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        await _hideProgressDialog();
        utils.showAlertDialog(
          "Error: $e",
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
    }
  }

  Future<void> insertAttendance(Attendance object) async {
    await dbHelper.newAttendances(object);
  }

  // To check if any type of biometric authentication
  // hardware is available.
  Future<bool> _isBiometricAvailable() async {
    bool isAvailable = false;
    try {
      isAvailable = await _localAuthentication.canCheckBiometrics;
      if (isAvailable) {
        // Check if device has enrolled biometrics
        final hasEnrolledBiometrics =
            await _localAuthentication.isDeviceSupported();
        if (!hasEnrolledBiometrics) {
          if (kDebugMode) {
            print('No enrolled biometrics found');
          }
          return false;
        }
      }
    } on PlatformException catch (e) {
      if (kDebugMode) {
        print('Biometric check error: $e');
      }
    }

    if (!mounted) return isAvailable;
    return isAvailable;
  }

  // To retrieve the list of biometric types
  // (if available).
  Future<List<BiometricType>> _getListOfBiometricTypes() async {
    List<BiometricType> availableBiometrics = [];
    try {
      availableBiometrics = await _localAuthentication.getAvailableBiometrics();
      if (kDebugMode) {
        print('Available biometrics: $availableBiometrics');
      }
    } on PlatformException catch (e) {
      if (kDebugMode) {
        print('Get biometrics error: $e');
      }
    }

    if (!mounted) return availableBiometrics;
    return availableBiometrics;
  }

  // Modify _authenticateUser to remove geofence service
  Future<void> _authenticateUser() async {
    // Check if fingerprint is enabled in settings
    final prefs = await SharedPreferences.getInstance();
    final fingerprintEnabled = prefs.getBool('fingerprint_enabled') ?? true;
    if (!fingerprintEnabled) {
      sendData();
      return;
    }

    // Check biometric availability first
    final isAvailable = await _isBiometricAvailable();
    if (!isAvailable) {
      if (mounted) {
        utils.showAlertDialog(
          notSupportFingerprint,
          "warning",
          AlertType.warning,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
      return;
    }

    // Get available biometric types
    final biometricTypes = await _getListOfBiometricTypes();
    if (biometricTypes.isEmpty) {
      if (mounted) {
        utils.showAlertDialog(
          emptyFingerprint,
          "warning",
          AlertType.warning,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
      return;
    }

    // If fingerprint is enabled and available, proceed with authentication
    bool isAuthenticated = false;
    try {
      isAuthenticated = await _localAuthentication.authenticate(
        localizedReason: "Authenticate to attending",
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
        ),
      );
    } on PlatformException catch (e) {
      if (kDebugMode) {
        print('Authentication error: $e');
      }
      if (mounted) {
        await _hideProgressDialog();
        utils.showAlertDialog(
          "Authentication failed: ${e.message}",
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
      return;
    }

    if (!mounted) return;

    if (isAuthenticated) {
      sendData();
    }
  }

  // Show snackBar
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> getSnackBar(
    String messageSnackBar,
  ) {
    return ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(messageSnackBar)));
  }

  void _initProgressDialog() {
    if (mounted) {
      pr = ProgressDialog(
        context,
        isDismissible: false,
        type: ProgressDialogType.normal,
      );
      pr?.style(
        message: attendanceSending,
        borderRadius: 10.0,
        backgroundColor: Colors.white,
        progressWidget: const CircularProgressIndicator(),
        elevation: 10.0,
        padding: const EdgeInsets.all(10.0),
        insetAnimCurve: Curves.easeInOut,
        progress: 0.0,
        maxProgress: 100.0,
        progressTextStyle: const TextStyle(
          color: Colors.black,
          fontSize: 13.0,
          fontWeight: FontWeight.w400,
        ),
        messageTextStyle: const TextStyle(
          color: Colors.black,
          fontSize: 19.0,
          fontWeight: FontWeight.w600,
        ),
      );
    }
  }

  Future<void> _hideProgressDialog() async {
    if (pr != null && mounted) {
      try {
        if (pr?.isShowing() ?? false) {
          await pr?.hide();
        }
      } catch (e) {
        if (kDebugMode) {
          print('Error hiding progress dialog: $e');
        }
      }
    }
  }

  Future<void> _showProgressDialog() async {
    if (pr != null && mounted) {
      try {
        if (!(pr?.isShowing() ?? false)) {
          await pr?.show();
        }
      } catch (e) {
        if (kDebugMode) {
          print('Error showing progress dialog: $e');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Init the query
    getQuery = widget.query;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F4F8),
      key: _scaffoldKey,
      appBar: AppBar(
        title: Text(widget.title!),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Selected Area',
                      style: GoogleFonts.quicksand(
                        fontSize: 16.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (_selectedAreaName != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Area: $_selectedAreaName',
                            style: const TextStyle(
                              color: Color(0xFF003D84),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (_selectedAreaLat != null &&
                              _selectedAreaLongt != null)
                            Text(
                              'Location: $_selectedAreaLat, $_selectedAreaLongt',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      )
                    else
                      const Text(
                        'No area selected. Please go to Settings to select an area.',
                        style: TextStyle(color: Colors.red),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              margin: const EdgeInsets.all(20.0),
              width: double.infinity,
              height: 60.0,
              child: ElevatedButton(
                onPressed: () async {
                  await _checkAndResetAttendanceCount();

                  if (kDebugMode) {
                    print('Current attendance count: $_attendanceCount');
                    print('Current query: $getQuery');
                  }

                  if (!mounted) return;

                  // Check if area is selected
                  if (_selectedAreaId == null) {
                    utils.showAlertDialog(
                      "Please select an area in Settings first",
                      "Warning",
                      AlertType.warning,
                      _scaffoldKey,
                      isAnyButton: true,
                    );
                    return;
                  }

                  if (_value == null) {
                    utils.showAlertDialog(
                      selectArea,
                      "warning",
                      AlertType.warning,
                      _scaffoldKey,
                      isAnyButton: true,
                    );
                    return;
                  }

                  // Check attendance count only for check-in
                  if (getQuery == 'in' && _attendanceCount > 0) {
                    if (kDebugMode) {
                      print(
                        'Showing reason dialog for check-in with count: $_attendanceCount',
                      );
                    }
                    await _showReasonDialog();
                    return;
                  }

                  // Ambil pengaturan fingerprint
                  final prefs = await SharedPreferences.getInstance();
                  final fingerprintEnabled =
                      prefs.getBool('fingerprint_enabled') ?? true;
                  if (!fingerprintEnabled) {
                    await sendData();
                    return;
                  }

                  // Hanya jika fingerprint aktif, cek perangkat & autentikasi
                  if (await _isBiometricAvailable()) {
                    await _getListOfBiometricTypes();
                    await _authenticateUser();
                  } else {
                    utils.showAlertDialog(
                      notSupportFingerprint,
                      "warning",
                      AlertType.warning,
                      _scaffoldKey,
                      isAnyButton: true,
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003D84),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18.0),
                  ),
                ),
                child: Text(
                  buttonScanAttend + getQuery!,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
            Text(
              '$attendanceButtonInfo-$getQuery.',
              style: GoogleFonts.quicksand(color: Colors.grey, fontSize: 12.0),
            ),
            const SizedBox(
              height: 20.0,
            ),
            Text(
              '$attendanceAccurateInfo $mAccuracy $attendanceOnGps',
              style: GoogleFonts.quicksand(
                color: Colors.grey[800],
                fontSize: 14.0,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _reasonController.dispose();
    try {
      // Only stop background service if we're not checking in
      if (getQuery != 'in') {
        final service = FlutterBackgroundService();
        service.invoke('stopService');
        if (kDebugMode) {
          print('Stopping background service on dispose');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error stopping background service: $e');
      }
    }
    _hideProgressDialog();
    super.dispose();
  }
}
