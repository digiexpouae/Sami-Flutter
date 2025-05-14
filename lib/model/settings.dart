import 'dart:convert';

String settingsToJson(Settings data) {
  final dyn = data.toJson();
  return json.encode(dyn);
}

class Settings {
  int? id;
  String? url;
  String? key;

  Settings({
    this.id,
    this.url,
    this.key,
  });

  factory Settings.fromJson(Map<String, dynamic> json) => Settings(
        id: int.parse(json["id"].toString()),
        key: json["key"].toString(),
        url: json["url"].toString(),
      );

  Map<String, dynamic> toJson() => {
        "id": id,
        "url": url,
        "key": key,
      };

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'url': url,
      'key': key,
    };
  }

  factory Settings.fromMap(Map<String, dynamic> map) {
    return Settings(
      id: map['id'],
      url: map['url'],
      key: map['key'],
    );
  }
}
