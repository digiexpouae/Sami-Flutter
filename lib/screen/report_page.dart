import 'package:saami_attendance/model/attendance.dart';
import 'package:saami_attendance/model/location.dart';
import 'package:saami_attendance/utils/strings.dart';
import 'package:saami_attendance/utils/utils.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:rflutter_alert/rflutter_alert.dart';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  ReportPageState createState() => ReportPageState();
}

class ReportPageState extends State<ReportPage> {
  static const String _apiEndpoint = '/api/report/attendance';
  static const String _locationEndpoint = '/api/area/index';
  List<Attendance>? attendances;
  List<Location>? locations;
  Location? selectedLocation;
  String? dateFromVal, dateToVal;
  int? totalData = 0;
  String? userRole;
  int? userId;
  bool isLoading = false;
  String? token;
  String? getUrl;
  String? getKey;
  TextEditingController nameFilter = TextEditingController();

  /// Global key scaffold
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  TextEditingController dateFrom = TextEditingController();
  TextEditingController dateTo = TextEditingController();

  String formatTimeTo12Hour(String? time24) {
    if (time24 == null || time24.isEmpty) return '';
    try {
      final time = time24.split(':');
      if (time.length < 2) return time24;

      int hour = int.parse(time[0]);
      final minute = time[1];
      final period = hour >= 12 ? 'PM' : 'AM';

      if (hour > 12) hour -= 12;
      if (hour == 0) hour = 12;

      return '$hour:$minute $period';
    } catch (e) {
      return time24;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  // Add header here
  Dio contactServerViaDio() {
    final Dio dio = Dio();
    dio.options.headers['content-Type'] = 'application/json';
    dio.options.headers["authorization"] = "Bearer ${token!}";
    return dio;
  }

  Future<void> _loadLocations() async {
    if (getUrl == null || token == null) return;

    try {
      if (kDebugMode) {
        print('${getUrl!}$_locationEndpoint');
      }
      final dio = contactServerViaDio();
      final response = await dio.get('${getUrl!}$_locationEndpoint');

      if (response.statusCode == 200) {
        if (kDebugMode) {
          print('Area API Response: ${response.data}');
        }

        // Check if response has area data
        if (response.data != null && response.data['area'] != null) {
          final data = response.data['area'];
          if (data is List) {
            setState(() {
              locations = data.map((json) => Location.fromJson(json)).toList();
            });
            if (kDebugMode) {
              print('Loaded ${locations?.length} locations');
              if (locations?.isNotEmpty == true) {
                print('First location: ${locations?.first.name}');
              }
            }
          } else {
            if (kDebugMode) {
              print('Area data is not a list: $data');
            }
          }
        } else {
          if (kDebugMode) {
            print('No area data in response or area is null');
          }
        }
      } else {
        if (kDebugMode) {
          print('Error status code: ${response.statusCode}');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error loading locations: $e');
      }
    }
  }

  Future<void> _loadUserData() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      userRole = prefs.getInt('role')?.toString() ?? '0';
      userId = prefs.getInt('id');
      token = prefs.getString('token');
      getUrl = prefs.getString('url');
      getKey = prefs.getString('key');
    });
    if (kDebugMode) {
      print('User Role: $userRole, User ID: $userId');
    }
    await _loadLocations();
    getData();
  }

  // Init filter by date
  DateTime selectedDateFrom = DateTime.now();
  DateTime selectedDateTo = DateTime.now();

  Future<void> _selectTheFrom(BuildContext context) async {
    final picked = await Utils().selectDate(
      context,
      selectedDateFrom,
      DateTime(1980),
      selectedDateFrom,
    );
    if (picked != null && picked != selectedDateFrom) {
      setState(() {
        dateFrom.text = DateFormat('yyyy-MM-dd').format(picked);
        dateFromVal = DateFormat('yyyy-MM-dd').format(picked);
        dateToVal = null;
      });
    }
    return;
  }

  Future<void> _selectTheTo(BuildContext context) async {
    if (dateFromVal == null) {
      setState(() {
        Utils().showAlertDialog(
          reportFilterDateFromInputEmpty,
          "info",
          AlertType.info,
          _scaffoldKey,
          isAnyButton: true,
        );
      });
      return;
    }

    final picked = await Utils().selectDate(
      context,
      DateTime.parse(dateFromVal!),
      DateTime.parse(dateFromVal!),
      selectedDateTo,
    );
    if (picked != null && picked != selectedDateTo) {
      setState(() {
        dateTo.text = DateFormat('yyyy-MM-dd').format(picked);
        dateToVal = DateFormat('yyyy-MM-dd').format(picked);
        _getDataFilterByDate();
      });
    }
    return;
  }

  Future<void> getData() async {
    if (getUrl == null || token == null) {
      Utils().showAlertDialog(
        "Missing required data. Please check your settings.",
        "Error",
        AlertType.error,
        _scaffoldKey,
        isAnyButton: true,
      );
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final dio = contactServerViaDio();
      final url = '${getUrl!}$_apiEndpoint';
      if (kDebugMode) {
        print('Fetching data from: $url');
        print('With token: ${token!.substring(0, 10)}...');
        print('User role: $userRole, User ID: $userId');
        print('Name filter: ${nameFilter.text}');
        print('Location filter: ${selectedLocation?.id}');
      }

      final queryParams = {
        if (userRole.toString() != '1') 'id_user': userId,
        if ((userRole.toString() == '1' || userId == 1) &&
            nameFilter.text.isNotEmpty)
          'user_name': nameFilter.text,
        if (selectedLocation != null) 'location_id': selectedLocation!.id,
      };
      if (kDebugMode) {
        print('Query parameters: $queryParams');
      }

      final response = await dio.get(
        url,
        queryParameters: queryParams,
      );

      if (response.statusCode == 200) {
        final data = response.data['data'] as List;
        setState(() {
          attendances = data.map((json) => Attendance.fromJson(json)).toList();
          totalData = attendances?.length ?? 0;
          isLoading = false;
        });
      } else {
        throw Exception('Failed to load data: ${response.statusCode}');
      }
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      if (kDebugMode) {
        print('Error fetching data: $e');
      }
      Utils().showAlertDialog(
        'Failed to load data: $e',
        "error",
        AlertType.error,
        _scaffoldKey,
        isAnyButton: true,
      );
    }
  }

  Future<void> _getDataFilterByDate() async {
    if (getUrl == null || token == null) {
      Utils().showAlertDialog(
        "Missing required data. Please check your settings.",
        "Error",
        AlertType.error,
        _scaffoldKey,
        isAnyButton: true,
      );
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final dio = contactServerViaDio();
      final url = '${getUrl!}$_apiEndpoint';
      if (kDebugMode) {
        print('Fetching filtered data from: $url');
        print('With token: ${token!.substring(0, 10)}...');
        print('Date range: $dateFromVal to $dateToVal');
        print('User role: $userRole, User ID: $userId');
        print('Name filter: ${nameFilter.text}');
        print('Location filter: ${selectedLocation?.id}');
      }

      final queryParams = {
        'start_date': dateFromVal,
        'end_date': dateToVal,
        if (userRole.toString() != '1') 'id_user': userId,
        if ((userRole.toString() == '1' || userId == 1) &&
            nameFilter.text.isNotEmpty)
          'user_name': nameFilter.text,
        if ((userRole.toString() == '1' || userId == 1) &&
            selectedLocation != null)
          'location_id': selectedLocation!.id,
      };
      if (kDebugMode) {
        print('Query parameters: $queryParams');
      }

      final response = await dio.get(
        url,
        queryParameters: queryParams,
      );

      if (response.statusCode == 200) {
        final data = response.data['data'] as List;
        setState(() {
          attendances = data.map((json) => Attendance.fromJson(json)).toList();
          totalData = attendances?.length ?? 0;
          isLoading = false;
        });
      } else {
        throw Exception('Failed to load data: ${response.statusCode}');
      }
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      if (kDebugMode) {
        print('Error fetching filtered data: $e');
      }
      Utils().showAlertDialog(
        'Failed to load data: $e',
        "error",
        AlertType.error,
        _scaffoldKey,
        isAnyButton: true,
      );
    }
  }

  // Text form for filter by date
  InkWell buildInkWellDate(
    BuildContext context,
    TextEditingController dateCtl, {
    required bool isDateFrom,
  }) {
    return InkWell(
      onTap: () {
        FocusScope.of(context).requestFocus(FocusNode());
        isDateFrom ? _selectTheFrom(context) : _selectTheTo(context);
      },
      child: IgnorePointer(
        child: TextFormField(
          style: GoogleFonts.quicksand(color: Colors.white),
          controller: dateCtl,
          decoration: InputDecoration(
            labelText: isDateFrom ? 'Date From' : 'Date To',
            labelStyle: const TextStyle(color: Colors.white),
            prefixIcon: const Icon(
              Icons.calendar_today,
              color: Colors.white,
            ),
            fillColor: Colors.white,
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(25.0),
              borderSide: const BorderSide(
                color: Colors.blue,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(25.0),
              borderSide: const BorderSide(
                color: Colors.white,
                width: 2.0,
              ),
            ),
          ),
          validator: (e) {
            if (e!.isEmpty) {
              return "Date is required";
            }
            return null;
          },
          onSaved: (e) {
            if (isDateFrom) dateFromVal = e;
            if (!isDateFrom) dateToVal = e;
          },
        ),
      ),
    );
  }

  SingleChildScrollView dataTable(List<Attendance> attendances) {
    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor: WidgetStateProperty.all(const Color(0xFF0E67B4)),
          headingTextStyle: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
          dataRowColor: WidgetStateProperty.resolveWith<Color?>(
            (Set<WidgetState> states) {
              if (states.contains(WidgetState.selected)) {
                return Colors.blue.withValues(alpha: 51); // 20% opacity
              }
              return null;
            },
          ),
          columns: const [
            DataColumn(
              label: Text(
                'Name',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Date In',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Date Out',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Check In',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Check Out',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Work Hours',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Overtime',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Late',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Early Out',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'In Location',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Out Location',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            DataColumn(
              label: Text(
                'Reason',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
          rows: attendances
              .asMap()
              .entries
              .map(
                (entry) => DataRow(
                  color: WidgetStateProperty.resolveWith<Color?>(
                    (Set<WidgetState> states) {
                      return entry.key % 2 == 0
                          ? Colors.grey[100]
                          : Colors.white;
                    },
                  ),
                  cells: [
                    DataCell(Text(entry.value.user?.name ?? '-')),
                    DataCell(Text(entry.value.date ?? '-')),
                    DataCell(Text(entry.value.dateOut ?? '-')),
                    DataCell(Text(formatTimeTo12Hour(entry.value.inTime))),
                    DataCell(Text(formatTimeTo12Hour(entry.value.outTime))),
                    DataCell(Text(entry.value.workHour ?? '-')),
                    DataCell(Text(entry.value.overTime ?? '-')),
                    DataCell(Text(entry.value.lateTime ?? '-')),
                    DataCell(Text(entry.value.earlyOutTime ?? '-')),
                    DataCell(Text(_getLocationName(entry.value.inLocationId))),
                    DataCell(Text(_getLocationName(entry.value.outLocationId))),
                    DataCell(Text(entry.value.reason ?? 'No Data')),
                  ],
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  String _getLocationName(int? locationId) {
    if (locationId == null) return '-';
    final location = locations?.firstWhere(
      (loc) => loc.id == locationId.toString(),
      orElse: () => Location(),
    );
    return location?.name ?? '-';
  }

  Expanded list() {
    if (isLoading) {
      return const Expanded(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (attendances == null || attendances!.isEmpty) {
      return const Expanded(
        child: Center(child: Text(reportNoData)),
      );
    }

    return Expanded(
      child: dataTable(attendances!),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text(reportTitle),
      ),
      body: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0E67B4),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  topRight: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                  bottomRight: Radius.circular(12),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.grey.withAlpha(153),
                    spreadRadius: 5,
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(15.0),
                child: Column(
                  children: [
                    Text(
                      "Filter Data",
                      style: GoogleFonts.quicksand(
                        color: Colors.white,
                        fontSize: 16.0,
                      ),
                    ),
                    const SizedBox(height: 20),
                    buildInkWellDate(context, dateFrom, isDateFrom: true),
                    const SizedBox(height: 10),
                    buildInkWellDate(context, dateTo, isDateFrom: false),
                    if (userRole.toString() == '1' || userId == 1) ...[
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 2.0),
                          borderRadius: BorderRadius.circular(25.0),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<Location>(
                            isExpanded: true,
                            dropdownColor: const Color(0xFF0E67B4),
                            hint: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16.0),
                              child: Text(
                                'Select Location',
                                style:
                                    GoogleFonts.quicksand(color: Colors.white),
                              ),
                            ),
                            value: selectedLocation,
                            items: locations?.map((Location location) {
                                  return DropdownMenuItem<Location>(
                                    value: location,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16.0,
                                      ),
                                      child: Text(
                                        location.name ?? '',
                                        style: GoogleFonts.quicksand(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList() ??
                                [],
                            onChanged: (Location? newValue) {
                              setState(() {
                                selectedLocation = newValue;
                              });
                              if (dateFromVal != null && dateToVal != null) {
                                _getDataFilterByDate();
                              } else {
                                getData();
                              }
                            },
                          ),
                        ),
                      ),
                    ],
                    if (userRole.toString() == '1' || userId == 1) ...[
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: nameFilter,
                        style: GoogleFonts.quicksand(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Search by Name',
                          labelStyle: const TextStyle(color: Colors.white),
                          prefixIcon: const Icon(
                            Icons.search,
                            color: Colors.white,
                          ),
                          fillColor: Colors.white,
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(25.0),
                            borderSide: const BorderSide(
                              color: Colors.blue,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(25.0),
                            borderSide: const BorderSide(
                              color: Colors.white,
                              width: 2.0,
                            ),
                          ),
                        ),
                        onChanged: (value) {
                          if (dateFromVal != null && dateToVal != null) {
                            _getDataFilterByDate();
                          } else {
                            getData();
                          }
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              "Total Data: ",
                              style: GoogleFonts.quicksand(
                                color: Colors.white,
                                fontSize: 16.0,
                              ),
                            ),
                            Text(
                              totalData.toString(),
                              style: GoogleFonts.quicksand(
                                color: Colors.white,
                                fontSize: 16.0,
                              ),
                            ),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              dateFrom.clear();
                              dateTo.clear();
                              dateFromVal = null;
                              dateToVal = null;
                              selectedLocation = null;
                              nameFilter.clear();
                            });
                            getData();
                          },
                          icon: const Icon(
                            Icons.refresh,
                            color: Colors.white,
                          ),
                          label: Text(
                            'Reset Filter',
                            style: GoogleFonts.quicksand(
                              color: Colors.white,
                              fontSize: 14.0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            list(),
          ],
        ),
      ),
    );
  }
}
