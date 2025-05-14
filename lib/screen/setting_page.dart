import 'dart:async';
import 'dart:convert';

import 'package:saami_attendance/database/db_helper.dart';
import 'package:saami_attendance/model/settings.dart';
import 'package:saami_attendance/screen/main_menu_page.dart';
import 'package:saami_attendance/utils/strings.dart';
import 'package:barcode_scan2/barcode_scan2.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:progress_dialog_null_safe/progress_dialog_null_safe.dart';
import 'package:rflutter_alert/rflutter_alert.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_background_service/flutter_background_service.dart';

import '../utils/utils.dart';
import '../services/background_service.dart';

class SettingPage extends StatefulWidget {
  const SettingPage({super.key});

  @override
  SettingPageState createState() => SettingPageState();
}

class SettingPageState extends State<SettingPage> {
  DbHelper dbHelper = DbHelper();
  Utils utils = Utils();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  String _barcode = "";
  late Settings settings;
  bool _fingerprintEnabled = true;

  // Progress dialog
  late ProgressDialog pr;

  // Area data
  List? dataArea = [];
  String? _selectedAreaId, _selectedAreaName;
  String? _selectedAreaLat, _selectedAreaLongt;
  String? getUrl, getKey, token;
  String getPathArea = 'api/area/index';

  @override
  void initState() {
    super.initState();
    _loadFingerprintStatus();
    _loadSettings();
    _loadSelectedArea();
  }

  Future<void> _loadSettings() async {
    final currentSettings = await dbHelper.getSettings(1);
    if (currentSettings != null) {
      setState(() {
        settings = currentSettings;
        getUrl = currentSettings.url;
        getKey = currentSettings.key;
      });

      // Get token from SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      token = prefs.getString('token');

      // Only call getAreaApi if we have both URL and token
      if (getUrl != null && token != null) {
        getAreaApi();
      } else {
        if (kDebugMode) {
          print('Cannot load areas: URL or token is missing');
          print('URL: $getUrl');
          print('Token: $token');
        }
      }
    } else {
      if (kDebugMode) {
        print('Settings not found in database');
      }
    }
  }

  Future<void> _loadFingerprintStatus() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _fingerprintEnabled = prefs.getBool('fingerprint_enabled') ?? true;
    });
  }

  Future<void> _loadSelectedArea() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      setState(() {
        _selectedAreaId = prefs.getString('selected_area_id');
        _selectedAreaName = prefs.getString('selected_area_name');
        _selectedAreaLat = prefs.getString('selected_area_lat');
        _selectedAreaLongt = prefs.getString('selected_area_longt');
      });

      if (kDebugMode) {
        print('Loaded area data:');
        print('Area ID: $_selectedAreaId');
        print('Area Name: $_selectedAreaName');
        print('Area Lat: $_selectedAreaLat');
        print('Area Longt: $_selectedAreaLongt');
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error loading area data: $e');
      }
    }
  }

  Future<void> _saveSelectedArea(
    String areaId,
    String areaName,
    Map<String, dynamic>? location,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('selected_area_id', areaId);
      await prefs.setString('selected_area_name', areaName);
      if (location != null) {
        // Ensure coordinates are saved as strings in the correct format
        final lat = location['lat']?.toString() ?? '';
        final longt = location['longt']?.toString() ?? '';

        // Validate that coordinates are valid numbers
        if (lat.isNotEmpty && longt.isNotEmpty) {
          try {
            // Try to parse to ensure they are valid numbers
            double.parse(lat);
            double.parse(longt);

            await prefs.setString('selected_area_lat', lat);
            await prefs.setString('selected_area_longt', longt);

            if (kDebugMode) {
              print('Saved valid coordinates: $lat, $longt');
            }
          } catch (e) {
            if (kDebugMode) {
              print('Invalid coordinates format: $lat, $longt');
            }
          }
        }
      }

      if (kDebugMode) {
        print('Saved area data:');
        print('Area ID: $areaId');
        print('Area Name: $areaName');
        print('Location: $location');
      }

      // Stop any existing background service
      final service = FlutterBackgroundService();
      service.invoke('stopService');

      // Wait a moment for the service to stop
      await Future.delayed(const Duration(seconds: 1));

      // Initialize and start new background service
      await initializeService();

      if (kDebugMode) {
        print('Background service initialized after area selection');
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error saving area data: $e');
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

  Future<void> _toggleFingerprint(bool value) async {
    setState(() {
      _fingerprintEnabled = value;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('fingerprint_enabled', value);
  }

  Future<void> scan() async {
    try {
      final barcode = await BarcodeScanner.scan();
      // The value of Qr Code
      // Return the json data
      // We need replaceAll because Json from web use single-quote ({' '}) not double-quote ({" "})
      final newJsonData = barcode.rawContent.replaceAll("'", '"');
      final data = jsonDecode(newJsonData);

      if (data['url'] != null && data['key'] != null) {
        // Decode the json data form QR
        final getUrl = data['url'].toString();
        final getKey = data['key'].toString();

        // Set the url and key, fingerprintEnabled sudah tidak digunakan
        settings = Settings(
          id: 1,
          url: getUrl,
          key: getKey,
        );

        // Save URL and key to SharedPreferences
        SharedPreferences.getInstance().then((prefs) {
          prefs.setString('url', getUrl);
          prefs.setString('key', getKey);
          if (kDebugMode) {
            print('Saved URL and key to SharedPreferences:');
            print('URL: $getUrl');
            print('Key: $getKey');
          }
        });

        // Update the settings
        updateSettings(settings);
      } else {
        utils.showAlertDialog(
          formatBarcodeWrong,
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
    } on PlatformException catch (e) {
      if (e.code == BarcodeScanner.cameraAccessDenied) {
        _barcode = cameraPermission;
        utils.showAlertDialog(
          _barcode,
          "Warning",
          AlertType.warning,
          _scaffoldKey,
          isAnyButton: true,
        );
      } else {
        _barcode = '$barcodeUnknownError $e';
        utils.showAlertDialog(
          _barcode,
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: true,
        );
      }
    } catch (e) {
      _barcode = '$barcodeUnknownError : $e';
      if (kDebugMode) {
        print(_barcode);
      }
    }
  }

  // Insert the URL and KEY
  Future<void> updateSettings(Settings object) async {
    await dbHelper.updateSettings(object);
    goToMainMenu();
  }

  void goToMainMenu() {
    Navigator.of(context).pop();
  }

  Future<void> getAreaApi() async {
    try {
      if (getUrl == null || token == null) {
        if (kDebugMode) {
          print('URL or token is null');
          print('URL: $getUrl');
          print('Token: $token');
        }
        return;
      }

      if (mounted) {
        await pr.show();
      }

      final uri = utils.getRealUrl(getUrl!, getPathArea);
      if (kDebugMode) {
        print('Calling API: $uri');
      }

      final Dio dio = contactServerViaDio();
      final response = await dio.get(uri);

      final data = response.data;

      if (kDebugMode) {
        print('API Response: $data');
      }

      if (data['message'] == 'success' && data['area'] != null) {
        if (mounted) {
          final List<dynamic> rawAreas = data['area'];
          final List<Map<String, dynamic>> processedAreas =
              rawAreas.map((area) {
            return {
              'id': area['id'],
              'name': area['name'],
              'location': area['location'],
            };
          }).toList();

          setState(() {
            dataArea = processedAreas;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            dataArea = [
              {
                "id": 0,
                "name": "No Data Area",
                "location": null,
              },
            ];
          });
        }
      }

      if (mounted) {
        await pr.hide();
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error getting area data: $e');
      }
      if (mounted) {
        await pr.hide();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Show progress
    pr = ProgressDialog(context, type: ProgressDialogType.normal);
    // Style progress
    pr.style(
      message: "Loading...",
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

    return Scaffold(
      backgroundColor: const Color(0xFFF1F4F8),
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text(settingTitle),
      ),
      body: Container(
        margin: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Card(
              child: ListTile(
                title: const Text('Fingerprint Authentication'),
                subtitle: Text(
                  _fingerprintEnabled ? 'Enabled' : 'Disabled',
                  style: TextStyle(
                    color: _fingerprintEnabled ? Colors.green : Colors.red,
                  ),
                ),
                trailing: Switch(
                  value: _fingerprintEnabled,
                  onChanged: _toggleFingerprint,
                  activeColor: const Color(0xFF003D84),
                  activeTrackColor: const Color(0xFF003D84).withAlpha(128),
                  inactiveThumbColor: Colors.grey[400],
                  inactiveTrackColor: Colors.grey[300],
                  trackOutlineColor: WidgetStateProperty.all(Colors.grey[400]),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Select Area',
                      style: GoogleFonts.quicksand(
                        fontSize: 16.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (dataArea != null && dataArea!.isNotEmpty)
                      DropdownButtonFormField<String>(
                        value: _selectedAreaId,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                        hint: const Text('Select an area'),
                        items: dataArea!.map((item) {
                          return DropdownMenuItem(
                            value: item['id'].toString(),
                            child: Text(item['name'].toString()),
                          );
                        }).toList(),
                        onChanged: (String? newValue) async {
                          if (newValue != null) {
                            final selectedArea = dataArea!.firstWhere(
                              (item) => item['id'].toString() == newValue,
                              orElse: () => {
                                "id": 0,
                                "name": "No Data Area",
                                "location": null,
                              },
                            );

                            if (kDebugMode) {
                              print('Selected area:');
                              print('ID: ${selectedArea['id']}');
                              print('Name: ${selectedArea['name']}');
                              print('Location: ${selectedArea['location']}');
                            }

                            setState(() {
                              _selectedAreaId = selectedArea['id'].toString();
                              _selectedAreaName =
                                  selectedArea['name'].toString();
                              if (selectedArea['location'] != null) {
                                _selectedAreaLat =
                                    selectedArea['location']['lat']?.toString();
                                _selectedAreaLongt = selectedArea['location']
                                        ['longt']
                                    ?.toString();
                              }
                            });

                            await _saveSelectedArea(
                              selectedArea['id'].toString(),
                              selectedArea['name'].toString(),
                              selectedArea['location'],
                            );
                          }
                        },
                      )
                    else
                      const Text('No areas available'),
                    if (_selectedAreaName != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Selected: $_selectedAreaName',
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
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reinput link and Key',
                      style: GoogleFonts.quicksand(
                        fontSize: 16.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => scan(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF003D84),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18.0),
                          ),
                        ),
                        child: const Text(
                          buttonScan,
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10.0),
            Text(
              settingInfo,
              style: GoogleFonts.quicksand(color: Colors.grey, fontSize: 12.0),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            // Tombol Save
            Container(
              width: double.infinity,
              height: 50,
              margin: const EdgeInsets.symmetric(horizontal: 20),
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const MainMenuPage(),
                    ),
                    (Route<dynamic> route) => false,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF003D84),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18.0),
                  ),
                ),
                child: const Text(
                  'Save',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
