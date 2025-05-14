import 'dart:convert';

String attendanceToJson(List<Attendance> data) =>
    json.encode(List<dynamic>.from(data.map((x) => x.toJson())));

class User {
  int? id;
  String? name;

  User({
    this.id,
    this.name,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as int?,
      name: json['name']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        "id": id,
        "name": name,
      };
}

class Attendance {
  int? id;
  int? workerId;
  String? date;
  String? dateOut;
  String? inTime;
  String? outTime;
  String? workHour;
  String? overTime;
  String? lateTime;
  String? earlyOutTime;
  int? inLocationId;
  int? outLocationId;
  String? reason;
  User? user;

  Attendance({
    this.id,
    this.workerId,
    this.date,
    this.dateOut,
    this.inTime,
    this.outTime,
    this.workHour,
    this.overTime,
    this.lateTime,
    this.earlyOutTime,
    this.inLocationId,
    this.outLocationId,
    this.reason,
    this.user,
  });

  factory Attendance.fromJson(Map<String, dynamic> json) {
    return Attendance(
      id: json['id'] as int?,
      workerId: json['worker_id'] as int?,
      date: json['date']?.toString(),
      dateOut: json['date_out']?.toString(),
      inTime: json['in_time']?.toString(),
      outTime: json['out_time']?.toString(),
      workHour: json['work_hour']?.toString(),
      overTime: json['over_time']?.toString(),
      lateTime: json['late_time']?.toString(),
      earlyOutTime: json['early_out_time']?.toString(),
      inLocationId: json['in_location_id'] as int?,
      outLocationId: json['out_location_id'] as int?,
      reason: json['reason']?.toString(),
      user: json['user'] != null ? User.fromJson(json['user']) : null,
    );
  }

  Map<String, dynamic> toJson() => {
        "id": id,
        "worker_id": workerId,
        "date": date,
        "date_out": dateOut,
        "in_time": inTime,
        "out_time": outTime,
        "work_hour": workHour,
        "over_time": overTime,
        "late_time": lateTime,
        "early_out_time": earlyOutTime,
        "in_location_id": inLocationId,
        "out_location_id": outLocationId,
        "reason": reason,
        "user": user?.toJson(),
      };
}
