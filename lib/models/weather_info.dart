import 'package:flutter/material.dart';

IconData weatherIconFor(int code) => switch (code) {
  0 || 1 => Icons.wb_sunny_outlined,
  2 => Icons.cloud_queue,
  3 || 45 || 48 => Icons.cloud_outlined,
  51 ||
  53 ||
  55 ||
  56 ||
  57 ||
  61 ||
  63 ||
  65 ||
  66 ||
  67 ||
  80 ||
  81 ||
  82 => Icons.umbrella_outlined,
  71 || 73 || 75 || 77 || 85 || 86 => Icons.ac_unit,
  95 || 96 || 99 => Icons.thunderstorm_outlined,
  _ => Icons.cloud_outlined,
};

/// Solid, rounded variants so weather glyphs match the rest of the filled UI
/// (the outlined set looks thin and mismatched inside round badges).
IconData weatherIconRounded(int code) => switch (code) {
  0 || 1 => Icons.wb_sunny_rounded,
  2 => Icons.wb_cloudy_rounded,
  3 || 45 || 48 => Icons.cloud_rounded,
  51 ||
  53 ||
  55 ||
  56 ||
  57 ||
  61 ||
  63 ||
  65 ||
  66 ||
  67 ||
  80 ||
  81 ||
  82 => Icons.umbrella_rounded,
  71 || 73 || 75 || 77 || 85 || 86 => Icons.ac_unit_rounded,
  95 || 96 || 99 => Icons.thunderstorm_rounded,
  _ => Icons.cloud_rounded,
};

class WeatherInfo {
  const WeatherInfo({
    required this.code,
    required this.max,
    required this.min,
    this.rainChance,
    this.rainMm,
  });
  final int code;
  final double max;
  final double min;
  final int? rainChance;

  /// Total rainfall (mm). Only known for past dates, where there is no
  /// forecast probability.
  final double? rainMm;

  String? get rainText {
    final chance = rainChance;
    if (chance != null) return '$chance% rain';
    final mm = rainMm;
    if (mm == null) return null;
    return mm < 0.1 ? 'No rain' : '${mm.toStringAsFixed(mm < 10 ? 1 : 0)} mm rain';
  }

  String get label => switch (code) {
    0 => 'Clear sky',
    1 => 'Mainly clear',
    2 => 'Partly cloudy',
    3 => 'Overcast',
    45 || 48 => 'Fog',
    51 || 53 || 55 || 56 || 57 => 'Drizzle',
    61 || 63 || 65 || 66 || 67 => 'Rain',
    71 || 73 || 75 || 77 => 'Snow',
    80 || 81 || 82 => 'Rain showers',
    85 || 86 => 'Snow showers',
    95 || 96 || 99 => 'Thunderstorm',
    _ => 'Unknown',
  };

  IconData get icon => weatherIconFor(code);

  String get range => '${min.round()}° / ${max.round()}°C';

  String get summary {
    final rain = rainText;
    return '$label · $range${rain == null ? '' : ' · $rain'}';
  }
}
