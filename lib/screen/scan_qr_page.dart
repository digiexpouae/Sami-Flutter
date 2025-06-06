import 'dart:async';
import 'dart:convert';

import 'package:saami_attendance/database/db_helper.dart';
import 'package:saami_attendance/model/settings.dart';
import 'package:saami_attendance/screen/login_page.dart';
import 'package:saami_attendance/utils/strings.dart';
import 'package:barcode_scan2/barcode_scan2.dart' as barcode_scan2;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
// import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
// import 'package:image_picker/image_picker.dart';
import 'package:rflutter_alert/rflutter_alert.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/utils.dart';

class ScanQrPage extends StatefulWidget {
  const ScanQrPage({super.key});

  @override
  ScanQrPageState createState() => ScanQrPageState();
}

class ScanQrPageState extends State<ScanQrPage> {
  DbHelper dbHelper = DbHelper();
  Utils utils = Utils();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  String _barcode = "";
  late Settings settings;
  String _isAlreadyDoSettings = 'loading';
  // final ImagePicker _picker = ImagePicker();
  // final BarcodeScanner _barcodeScanner = BarcodeScanner(
  //   formats: [BarcodeFormat.qrCode],
  // );

  Future<void> scanFromCamera() async {
    try {
      final barcode = await barcode_scan2.BarcodeScanner.scan();
      processBarcode(barcode.rawContent);
      // const barcode =
      //     "{'url':'https://admin.saamitradestar.com', 'key':'jGJ7fsHVNlTDUWGVVBmTRZeBNiIqeZgozcC6Uy7C'}";
      // processBarcode(barcode);
    } on PlatformException catch (e) {
      setState(() {
        _isAlreadyDoSettings = 'no';
      });
      if (e.code == barcode_scan2.BarcodeScanner.cameraAccessDenied) {
        _barcode = barcodePermissionCamClose;
        utils.showAlertDialog(
          _barcode,
          "Warning",
          AlertType.warning,
          _scaffoldKey,
          isAnyButton: false,
        );
      } else {
        _barcode = '$barcodeUnknownError $e';
        utils.showAlertDialog(
          _barcode,
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: false,
        );
      }
    } catch (e) {
      _barcode = '$barcodeUnknownError : $e';
      if (kDebugMode) {
        print(_barcode);
      }
    }
  }

  // Future<void> scanFromGallery() async {
  //   try {
  //     final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
  //     if (image == null) return;

  //     final inputImage = InputImage.fromFilePath(image.path);
  //     final List<Barcode> barcodes =
  //         await _barcodeScanner.processImage(inputImage);

  //     if (barcodes.isNotEmpty) {
  //       for (final barcode in barcodes) {
  //         if (barcode.rawValue != null) {
  //           processBarcode(barcode.rawValue!);
  //           break;
  //         }
  //       }
  //     } else {
  //       utils.showAlertDialog(
  //         "No QR code found in the image",
  //         "Warning",
  //         AlertType.warning,
  //         _scaffoldKey,
  //         isAnyButton: false,
  //       );
  //     }
  //   } catch (e) {
  //     _barcode = '$barcodeUnknownError : $e';
  //     if (kDebugMode) {
  //       print(_barcode);
  //     }
  //     utils.showAlertDialog(
  //       _barcode,
  //       "Error",
  //       AlertType.error,
  //       _scaffoldKey,
  //       isAnyButton: false,
  //     );
  //   }
  // }

  void processBarcode(String rawContent) {
    try {
      // Replace single quotes with double quotes for JSON parsing
      final newJsonData = rawContent.replaceAll("'", '"');
      final data = jsonDecode(newJsonData);

      // Check the type of barcode
      if (data['url'] != null && data['key'] != null) {
        // Decode the json data form QR
        final getUrl = data['url'].toString();
        final getKey = data['key'].toString();

        // Set the url and key
        settings = Settings(url: getUrl, key: getKey);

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

        // Insert the settings
        insertSettings(settings);
      } else {
        utils.showAlertDialog(
          formatBarcodeWrong,
          "Error",
          AlertType.error,
          _scaffoldKey,
          isAnyButton: false,
        );
      }
    } catch (e) {
      utils.showAlertDialog(
        "Invalid QR code format",
        "Error",
        AlertType.error,
        _scaffoldKey,
        isAnyButton: false,
      );
    }
  }

  // Insert the URL and KEY
  Future<void> insertSettings(Settings object) async {
    await dbHelper.newSettings(object);
    setState(() {
      _isAlreadyDoSettings = 'yes';
      goToLoginPage();
    });
    return;
  }

  Future<void> getSettings() async {
    final checking = await dbHelper.countSettings();
    checking! > 0 ? _isAlreadyDoSettings = 'yes' : _isAlreadyDoSettings = 'no';
    setState(() {});
    if (mounted) {
      goToLoginPage();
    }
    return;
  }

  // Init for the first time
  @override
  void initState() {
    super.initState();
    splashScreen();
  }

  // Show splash scree with time duration
  Future<Timer> splashScreen() async {
    const duration = Duration(seconds: 1);
    return Timer(duration, () {
      getSettings();
    });
  }

  // Got to main menu after scanning the QR or if user scanned the QR.
  void goToLoginPage() {
    if (_isAlreadyDoSettings == 'yes') {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const LoginPage()),
      );
    }
    return;
  }

  @override
  Widget build(BuildContext context) {
    // Check if user already do settings
    if (_isAlreadyDoSettings == 'no') {
      return MaterialApp(
        home: Scaffold(
          // backgroundColor: const Color(0xFF0E67B4),
          key: _scaffoldKey,
          body: Container(
            margin: const EdgeInsets.all(40.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                const Image(
                  image: AssetImage('images/logo_color.png'),
                ),
                const SizedBox(
                  height: 10.0,
                ),
                Text(
                  settingWelcomeTitle,
                  style: GoogleFonts.quicksand(
                    fontSize: 20.0,
                    fontWeight: FontWeight.bold,
                    color: const Color.fromARGB(255, 47, 41, 41),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(
                  height: 20.0,
                ),
                Text(
                  settingDesc,
                  style: GoogleFonts.quicksand(
                    fontSize: 12.0,
                    color: const Color.fromARGB(255, 47, 41, 41),
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(
                  height: 40.0,
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () => scanFromCamera(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF003D84),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18.0),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.camera_alt, color: Colors.white),
                      label: const Text(
                        "Scan QR",
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                    // const SizedBox(width: 10),
                    // ElevatedButton.icon(
                    //   onPressed: () => scanFromGallery(),
                    //   style: ElevatedButton.styleFrom(
                    //     backgroundColor: const Color(0xFF003D84),
                    //     shape: RoundedRectangleBorder(
                    //       borderRadius: BorderRadius.circular(18.0),
                    //     ),
                    //     padding: const EdgeInsets.symmetric(
                    //       horizontal: 20,
                    //       vertical: 12,
                    //     ),
                    //   ),
                    //   icon: const Icon(Icons.image, color: Colors.white),
                    //   label: const Text(
                    //     "From Gallery",
                    //     style: TextStyle(color: Colors.white),
                    //   ),
                    // ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: const Color.fromARGB(255, 255, 255, 255),
      child: const Center(
        child: Image(
          image: AssetImage('images/logo_color.png'),
        ),
      ),
    );
  }

  // @override
  // void dispose() {
  //   _barcodeScanner.close();
  //   super.dispose();
  // }
}
