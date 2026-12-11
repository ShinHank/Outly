import 'dart:convert';
import 'dart:typed_data';

import '../core/constants.dart';
import '../core/schedule.dart';
import 'expense.dart';
import 'location.dart';

String effectiveStatus(String saved, DateTime lastDay) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  if (lastDay.isBefore(today)) return 'Done';
  return saved == 'Done' ? 'Upcoming' : saved;
}

class Gala {
  Gala({
    String? id,
    required this.name,
    required this.date,
    this.endDate,
    required this.location,
    this.locations = const [],
    this.latitude = 0,
    this.longitude = 0,
    String status = 'Planning',
    this.plan = '',
    this.tags = const [],
    this.weather = '',
    this.weatherCode = -1,
    this.thumbnail = '',
    this.planColor = 0,
    this.planStyle = 0,
    this.participantIds = const [],
    this.expenses = const [],
    int? createdAtMs,
  }) : savedStatus = status,
       id = id ?? DateTime.now().microsecondsSinceEpoch.toString(),
       createdAtMs =
           createdAtMs ??
           _createdFromId(id) ??
           DateTime.now().millisecondsSinceEpoch;
  final String id;

  /// When the gala was first created (ms since epoch). Older galas without
  /// the field fall back to the timestamp encoded in their id.
  final int createdAtMs;

  static int? _createdFromId(String? id) {
    final micros = int.tryParse(id ?? '');
    if (micros == null || micros <= 0) return null;
    return micros ~/ 1000;
  }
  final String name;
  final DateTime date;

  final DateTime? endDate;
  final String location;
  final List<GalaLocation> locations;
  final double latitude;
  final double longitude;

  final String savedStatus;

  String get status => effectiveStatus(savedStatus, lastDay);
  final String plan;

  final List<String> tags;
  final String weather;
  final int weatherCode;

  final String thumbnail;

  final int planColor;

  final int planStyle;
  final List<String> participantIds;

  final List<Expense> expenses;

  late final Uint8List? thumbnailBytes = () {
    if (thumbnail.isEmpty) return null;
    try {
      return base64Decode(thumbnail);
    } on FormatException {
      return null;
    }
  }();

  DateTime get startDay => DateTime(date.year, date.month, date.day);

  DateTime get lastDay {
    final end = endDate;
    if (end == null) return startDay;
    final day = DateTime(end.year, end.month, end.day);
    return day.isBefore(startDay) ? startDay : day;
  }

  int get dayCount =>
      DateTime.utc(lastDay.year, lastDay.month, lastDay.day)
          .difference(DateTime.utc(startDay.year, startDay.month, startDay.day))
          .inDays +
      1;

  bool get isMultiDay => dayCount > 1;

  bool overlaps(Gala other) =>
      !lastDay.isBefore(other.startDay) && !other.lastDay.isBefore(startDay);

  List<GalaLocation> get places {
    if (locations.isNotEmpty) return sortStops(locations, date);
    if (latitude != 0 && longitude != 0) {
      return [
        GalaLocation(
          name: location.isEmpty ? 'Pinned location' : location,
          latitude: latitude,
          longitude: longitude,
        ),
      ];
    }
    return const [];
  }

  int get primaryIndex {
    final list = places;
    if (latitude != 0 || longitude != 0) {
      final i = list.indexWhere(
        (stop) =>
            (stop.latitude - latitude).abs() < 0.0001 &&
            (stop.longitude - longitude).abs() < 0.0001,
      );
      if (i >= 0) return i;
    }
    return 0;
  }

  int get localStops => places.where((place) => place.local).length;

  Gala copyWith({
    DateTime? date,
    String? weather,
    int? weatherCode,
    List<Expense>? expenses,
    List<GalaLocation>? locations,
    List<String>? participantIds,
    String? thumbnail,
    int? planColor,
    int? planStyle,
  }) => Gala(
    id: id,
    name: name,
    date: date ?? this.date,
    endDate: endDate,
    location: location,
    locations: locations ?? this.locations,
    latitude: latitude,
    longitude: longitude,
    status: savedStatus,
    plan: plan,
    tags: tags,
    weather: weather ?? this.weather,
    weatherCode: weatherCode ?? this.weatherCode,
    thumbnail: thumbnail ?? this.thumbnail,
    planColor: planColor ?? this.planColor,
    planStyle: planStyle ?? this.planStyle,
    participantIds: participantIds ?? this.participantIds,
    expenses: expenses ?? this.expenses,
    createdAtMs: createdAtMs,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'scheduledDate': date.toIso8601String(),
    'endDate': endDate?.toIso8601String(),
    'location': location,
    'locations': locations.map((item) => item.toJson()).toList(),
    'latitude': latitude,
    'longitude': longitude,
    'status': savedStatus,
    'plan': plan,
    'tags': tags,
    'weather': weather,
    'weatherCode': weatherCode,
    'thumbnail': thumbnail,
    'planColor': planColor,
    'planStyle': planStyle,
    'participantIds': participantIds,
    'expenses': expenses.map((item) => item.toJson()).toList(),
    'createdAtMs': createdAtMs,
  };

  factory Gala.fromJson(Map<String, dynamic> json) {
    final tags = <String>[...((json['tags'] as List?) ?? []).cast<String>()];
    for (final genre in ((json['genres'] as List?) ?? []).cast<String>()) {
      if (!tags.any((tag) => tag.toLowerCase() == genre.toLowerCase())) {
        tags.add(genre);
      }
    }
    return Gala(
      id: json['id'] as String?,
      name: json['name'] as String? ?? '',
      date:
          DateTime.tryParse(json['scheduledDate'] as String? ?? '') ??
          DateTime.now(),
      endDate: DateTime.tryParse(json['endDate'] as String? ?? ''),
      location: json['location'] as String? ?? '',
      locations: ((json['locations'] as List?) ?? [])
          .map(
            (item) =>
                GalaLocation.fromJson((item as Map).cast<String, dynamic>()),
          )
          .toList(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      status: normalizeStatus(json['status'] as String?),
      plan: json['plan'] as String? ?? '',
      tags: tags,
      weather: json['weather'] as String? ?? '',
      weatherCode: (json['weatherCode'] as num?)?.toInt() ?? -1,
      thumbnail: json['thumbnail'] as String? ?? '',
      planColor: (json['planColor'] as num?)?.toInt() ?? 0,
      planStyle: (json['planStyle'] as num?)?.toInt() ?? 0,
      participantIds: ((json['participantIds'] as List?) ?? [])
          .cast<String>(),
      expenses: ((json['expenses'] as List?) ?? [])
          .map(
            (item) => Expense.fromJson((item as Map).cast<String, dynamic>()),
          )
          .toList(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt(),
    );
  }
}
