import 'package:saami_attendance/database/db_helper.dart';
import 'package:saami_attendance/screen/main_menu_page.dart';
import 'package:saami_attendance/services/firebase_messaging_service.dart';
import 'package:saami_attendance/services/logout_service.dart';
import 'package:saami_attendance/utils/strings.dart';
import 'package:saami_attendance/utils/device_info_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:progress_dialog_null_safe/progress_dialog_null_safe.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  LoginPageState createState() => LoginPageState();
}

enum LoginStatus { notSignIn, signIn, doubleCheck }

class LoginPageState extends State<LoginPage> {
  LoginStatus _loginStatus = LoginStatus.notSignIn;
  String? email, pass, isLogged, getUrl, getKey;
  String statusLogged = 'logged';
  String getPath = '/api/login';
  final _key = GlobalKey<FormState>();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _secureText = true;

  // Progress dialog
  late ProgressDialog pr;

  // Database
  DbHelper dbHelper = DbHelper();

  @override
  void initState() {
    getSettings();
    super.initState();
    // Initialize ProgressDialog once
    pr = ProgressDialog(context, type: ProgressDialogType.normal);
    // Style progress
    pr.style(
      message: loginCheckingProgress,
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
    // First init
    // Check is user is logged, or not
  }

  // Function show or not the password
  void showHide() {
    setState(() {
      _secureText = !_secureText;
    });
    return;
  }

  // Check if all data is ok, will submit the form via API
  void check() {
    final form = _key.currentState!;
    if (kDebugMode) {
      print(form.validate());
    }
    if (form.validate()) {
      form.save();
      login('clickButton');
    }
    return;
  }

  // Get settings data
  Future<void> getSettings() async {
    final getSettings = await dbHelper.getSettings(1);
    setState(() {
      getUrl = getSettings?.url;
      getKey = getSettings?.key;

      getPref();
    });
  }

  // Function communicate with the server via API
  Future<void> login(String fromWhere) async {
    final urlLogin = getUrl! + getPath;

    // Show progress dialog only if widget is still mounted
    if (fromWhere == 'clickButton' && mounted) {
      await pr.show();
    }

    final Dio dio = Dio();

    // Add timeout configuration
    dio.options.connectTimeout = const Duration(seconds: 30);
    dio.options.receiveTimeout = const Duration(seconds: 30);

    try {
      // Get device info - using improved DeviceInfoService
      // to generate consistent device ID
      final deviceInfo = await DeviceInfoService.getDeviceInfo();

      if (kDebugMode) {
        print('Device info: $deviceInfo');
      }

      final FormData formData = FormData.fromMap({
        "email": email,
        "password": pass,
        "device_id": deviceInfo['device_id'],
        "device_name": deviceInfo['device_name'],
        "device_model": deviceInfo['device_model'],
        "platform": deviceInfo['platform'],
        "app_version": deviceInfo['app_version'],
      });

      if (kDebugMode) {
        print('Attempting login to: $urlLogin');
        print('Email: $email');
      }

      final response = await dio.post(urlLogin, data: formData);

      // Return the json data
      final dynamic data = response.data;

      if (kDebugMode) {
        print('Login response: $data');
      }

      // Get the message data from json
      final message = data['message'].toString();

      // Check if success
      if (message == "success") {
        final token = data['token'].toString();
        final role = int.parse(data['user']['role'].toString());
        isLogged = statusLogged;
        final email = data['user']['email'].toString();
        final userId = int.parse(data['user']['id'].toString());

        // Get FCM token and send to server only for admin (role = 1)
        if (role == 1) {
          final fcmToken = await FirebaseMessagingService().getFcmToken();
          if (fcmToken != null) {
            try {
              final response = await dio.post(
                '$getUrl/api/fcm-token',
                data: {
                  'fcm_token': fcmToken,
                  'user_id': userId,
                },
                options: Options(
                  headers: {
                    'Authorization': 'Bearer $token',
                  },
                ),
              );
              if (kDebugMode) {
                print('FCM Token updated: ${response.data}');
              }
            } catch (e) {
              if (kDebugMode) {
                print('Error updating FCM token: $e');
              }
              // Don't fail login if FCM token update fails
            }
          }
        }

        if (mounted) {
          setState(() {
            _loginStatus = LoginStatus.signIn;
            savePref(isLogged, email, pass, userId, token, role);
          });
        }
      } else if (data['message'] == 'deactivated') {
        if (mounted) {
          setState(() {
            getSnackBar(
              "Your account is deactivated. Please contact your administrator.",
            );
            _loginStatus = LoginStatus.notSignIn;
            removePref();
          });
        }
        // Call logout service to properly logout from server
        await LogoutService.logout();
      }
      // Device management error messages - aligned with ApiAuthController.php
      // Note: 'device_in_use' message removed from controller due to new logic
      // All messages from ApiAuthController.php are handled below:
      // - device_limit_exceeded
      // - device_id_required
      // - token_creation_failed
      // - server_error
      // - Unauthorised
      else if (data['message'] == 'device_limit_exceeded') {
        if (mounted) {
          setState(() {
            getSnackBar(
              data['error'] ??
                  "This account is already logged in on another device. Please logout from the current device first before logging in on a new device.",
            );
            _loginStatus = LoginStatus.notSignIn;
            removePref();
          });
        }
        // Call logout service to properly logout from server
        await LogoutService.logout();
      } else if (data['message'] == 'device_id_required') {
        if (mounted) {
          setState(() {
            getSnackBar(
              data['error'] ??
                  "Device ID is required for login. Please ensure your device information is properly configured.",
            );
            _loginStatus = LoginStatus.notSignIn;
            removePref();
          });
        }
        // Call logout service to properly logout from server
        await LogoutService.logout();
      } else if (data['message'] == 'token_creation_failed') {
        if (mounted) {
          setState(() {
            getSnackBar(
              data['error'] ??
                  "Failed to create authentication token. Please try again.",
            );
            _loginStatus = LoginStatus.notSignIn;
            removePref();
          });
        }
        // Call logout service to properly logout from server
        await LogoutService.logout();
      } else if (data['message'] == 'server_error') {
        if (mounted) {
          setState(() {
            getSnackBar(
              data['error'] ?? "Server error occurred. Please try again later.",
            );
            _loginStatus = LoginStatus.notSignIn;
            removePref();
          });
        }
        // Call logout service to properly logout from server
        await LogoutService.logout();
      } else if (data['message'] == 'Unauthorised') {
        if (mounted) {
          setState(() {
            getSnackBar("Invalid email or password. Please try again.");
            _loginStatus = LoginStatus.notSignIn;
            removePref();
          });
        }
        // Call logout service to properly logout from server when session expired
        await LogoutService.logout();
      } else {
        // Password and email wrong
        if (fromWhere == 'clickButton') {
          if (mounted) {
            setState(() {
              getSnackBar(loginFailed);
            });
          }
        } else {
          // Before correct email and password, but maybe user change the email and password
          if (mounted) {
            setState(() {
              getSnackBar(loginDoubleCheck);
              _loginStatus = LoginStatus.notSignIn;
              removePref();
            });
          }
          // Call logout service to properly logout from server when credentials changed
          await LogoutService.logout();
        }
      }
    } on DioException catch (e) {
      if (kDebugMode) {
        print('DioException during login: $e');
        print('Error type: ${e.type}');
        print('Error message: ${e.message}');
        print('Error response: ${e.response?.data}');
      }

      String errorMessage = "An error occurred during login. Please try again.";

      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        errorMessage =
            "Connection timeout. Please check your internet connection and try again.";
      } else if (e.type == DioExceptionType.connectionError) {
        errorMessage =
            "No internet connection. Please check your network and try again.";
      } else if (e.response?.statusCode == 500) {
        errorMessage = "Server error. Please try again later.";
      } else if (e.response?.statusCode == 404) {
        errorMessage = "Login service not found. Please check your settings.";
      } else if (e.response?.statusCode == 200) {
        errorMessage = "Session expired. Please login again.";
      }

      if (mounted) {
        setState(() {
          getSnackBar(errorMessage);
          _loginStatus = LoginStatus.notSignIn;
          removePref();
        });
      }
      // Call logout service to properly logout from server when session expired
      await LogoutService.logout();
    } catch (e) {
      if (kDebugMode) {
        print('General error during login: $e');
      }
      if (mounted) {
        setState(() {
          getSnackBar("An error occurred during login. Please try again.");
          _loginStatus = LoginStatus.notSignIn;
          removePref();
        });
      }
      // Call logout service to properly logout from server on general errors
      await LogoutService.logout();
    }

    // Hide the loading dialog only if widget is still mounted
    if (mounted && fromWhere == 'clickButton') {
      await pr.hide();
    }

    return;
  }

  Future<void> removePref() async {
    final preferences = await SharedPreferences.getInstance();
    preferences.remove("status");
    preferences.remove("email");
    preferences.remove("password");
    preferences.remove("id");
    preferences.remove("token");
    preferences.remove("role");
    return;
  }

  // Show snackBar
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> getSnackBar(
    String messageSnackBar,
  ) {
    return ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(messageSnackBar)));
  }

  // Save the data from json data
  Future<void> savePref(
    String? getStatus,
    String? getEmployeeId,
    String? getPassword,
    int? getUserId,
    String? token,
    int? getRole,
  ) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    setState(() {
      preferences.setString("status", getStatus!);
      preferences.setString("email", getEmployeeId!);
      preferences.setString("password", getPassword!);
      preferences.setInt("id", getUserId!);
      preferences.setString("token", token!);
      preferences.setInt("role", getRole!);
    });
    return;
  }

  // Check is there any data at Shared Preferences, is any data, means user logged
  Future<void> getPref() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    setState(() {
      final getStatusSp = preferences.getString("status");
      final getEmail = preferences.getString("email");
      final getPassword = preferences.getString("password");

      if (getStatusSp == statusLogged) {
        _loginStatus = LoginStatus.doubleCheck;
        // if user already login, will check again, if there is any change on web server
        // Like change the role, or the status
        email = getEmail;
        pass = getPassword;
        login('doubleCheck');
      } else {
        _loginStatus = LoginStatus.notSignIn;
      }
    });
    return;
  }

  @override
  // ignore: missing_return
  Widget build(BuildContext context) {
    // Show progress
    // pr = ProgressDialog(context, type: ProgressDialogType.normal); // This line is removed
    // Style progress
    // pr.style( // This block is removed
    //   message: loginCheckingProgress,
    //   borderRadius: 10.0,
    //   backgroundColor: Colors.white,
    //   progressWidget: const CircularProgressIndicator(),
    //   elevation: 10.0,
    //   padding: const EdgeInsets.all(10.0),
    //   insetAnimCurve: Curves.easeInOut,
    //   progress: 0.0,
    //   maxProgress: 100.0,
    //   progressTextStyle: const TextStyle(
    //     color: Colors.black,
    //     fontSize: 13.0,
    //     fontWeight: FontWeight.w400,
    //   ),
    //   messageTextStyle: const TextStyle(
    //     color: Colors.black,
    //     fontSize: 19.0,
    //     fontWeight: FontWeight.w600,
    //   ),
    // );

    switch (_loginStatus) {
      case LoginStatus.notSignIn:
        return Scaffold(
          key: _scaffoldKey,
          // backgroundColor: const Color(0xFF0E67B4),
          body: SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 100.0),
                      child: const Image(
                        image: AssetImage('images/logo_trans.png'),
                      ),
                    ),
                    const SizedBox(
                      height: 20.0,
                    ),
                    Text(
                      loginSubtitle,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.quicksand(
                        color: const Color.fromARGB(255, 47, 41, 41),
                        fontSize: 15.0,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(20.0, 0.0, 20.0, 0.0),
                    child: Form(
                      key: _key,
                      child: ListView(
                        padding: const EdgeInsets.all(16.0),
                        children: <Widget>[
                          inputLogin(
                            isEmail: true,
                            email,
                            loginLabelEmail,
                            loginEmptyEmail,
                          ),
                          const SizedBox(height: 20),
                          inputLogin(
                            pass,
                            loginLabelPassword,
                            loginEmptyPassword,
                            isEmail: false,
                          ),
                          Container(
                            margin: const EdgeInsets.only(top: 20.0),
                            width: double.infinity,
                            height: 60,
                            child: ElevatedButton(
                              onPressed: () {
                                _key.currentState!.save();
                                FocusScope.of(context)
                                    .requestFocus(FocusNode());
                                check();
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF003D84),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18.0),
                                  side: const BorderSide(
                                    color: Color.fromARGB(255, 47, 41, 41),
                                  ),
                                ),
                              ),
                              child: const Text(
                                loginButton,
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                          const SizedBox(
                            height: 10.0,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      case LoginStatus.signIn:
        return const MainMenuPage();
      case LoginStatus.doubleCheck:
        return Scaffold(
          // backgroundColor: Colors.blue,
          key: _scaffoldKey,
          body: Container(
            color: const Color.fromARGB(255, 255, 255, 255),
            child: const Center(
              child: Image(
                image: AssetImage('images/logo_color.png'),
              ),
            ),
          ),
        );
    }
  }

  TextFormField inputLogin(
    String? value,
    String label,
    String messageError, {
    required bool isEmail,
  }) {
    return TextFormField(
      style: GoogleFonts.quicksand(color: Colors.black),
      validator: (e) {
        if (e!.isEmpty) {
          if (isEmail) return "Email cannot be empty.";
          if (!isEmail) return "Password cannot be empty.";
        }
        return null;
      },
      onSaved: (e) {
        if (isEmail) email = e;
        if (!isEmail) pass = e;
      },
      obscureText: !isEmail && _secureText,
      decoration: InputDecoration(
        labelText: label,
        hintStyle:
            GoogleFonts.quicksand(color: const Color.fromARGB(255, 47, 41, 41)),
        labelStyle: const TextStyle(color: Color.fromARGB(255, 47, 41, 41)),
        suffixIcon: !isEmail
            ? IconButton(
                onPressed: showHide,
                color: const Color.fromARGB(255, 47, 41, 41),
                icon:
                    Icon(_secureText ? Icons.visibility_off : Icons.visibility),
              )
            : null,
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(
            color: Color.fromARGB(255, 47, 41, 41),
            width: 2.0,
          ),
          borderRadius: BorderRadius.circular(25.0),
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(
            color: Color(0xFFDBE2E7),
            width: 2,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        errorStyle: const TextStyle(color: Color.fromARGB(255, 255, 122, 133)),
      ),
    );
  }
}
