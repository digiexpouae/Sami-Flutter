class Location {
  final String? id;
  final String? name;
  final Map<String, dynamic>? location;

  Location({
    this.id,
    this.name,
    this.location,
  });

  factory Location.fromJson(Map<String, dynamic> json) {
    return Location(
      id: json['id']?.toString(),
      name: json['name'],
      location: json['location'],
    );
  }
}
 
