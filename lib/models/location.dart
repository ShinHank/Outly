class LocationSuggestion {
  const LocationSuggestion({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.website = '',
    this.area = '',
    this.distanceKm,
  });
  final String name;
  final double latitude;
  final double longitude;

  final String website;

  final String area;

  final double? distanceKm;
}

class GalaLocation {
  const GalaLocation({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.time = '',
    this.local = false,
    this.date = '',
    this.website = '',
  });
  final String name;
  final double latitude;
  final double longitude;

  final String time;

  final String date;

  final String website;

  final bool local;

  GalaLocation copyWith({String? name, String? time, String? date}) =>
      GalaLocation(
        name: name ?? this.name,
        latitude: latitude,
        longitude: longitude,
        time: time ?? this.time,
        local: local,
        date: date ?? this.date,
        website: website,
      );

  Map<String, dynamic> toJson() => {
    'name': name,
    'latitude': latitude,
    'longitude': longitude,
    'time': time,
    'local': local,
    'date': date,
    'website': website,
  };

  factory GalaLocation.fromJson(Map<String, dynamic> json) => GalaLocation(
    name: json['name'] as String? ?? '',
    latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
    longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
    time: json['time'] as String? ?? '',
    local: json['local'] as bool? ?? false,
    date: json['date'] as String? ?? '',
    website: json['website'] as String? ?? '',
  );
}
