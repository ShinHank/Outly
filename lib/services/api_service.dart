import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/format.dart';
import '../core/geo.dart';
import '../models/location.dart';
import '../models/nearby_place.dart';
import '../models/weather_info.dart';

class ApiService {
  final _headers = const {
    'User-Agent': 'Outly/1.0 ($contactEmail)',
    'Accept-Language': 'en',
  };

  static String _short(String body) =>
      body.length > 300 ? body.substring(0, 300) : body;

  Future<T> _guard<T>(String name, Future<T> Function() body) async {
    try {
      return await body();
    } catch (e, stack) {
      debugPrint('[Outly API] $name failed: ${e.runtimeType}: $e');
      debugPrintStack(stackTrace: stack, maxFrames: 4, label: '[Outly API] $name');
      rethrow;
    }
  }

  /// Searches places. When [nearLat]/[nearLon] are given the search is biased
  /// to that area (about 50 km around it) and results are ordered by distance,
  /// so "Jollibee" finds the branch next to the plan, not one across the
  /// country.
  Future<List<LocationSuggestion>> searchLocations(
    String query, {
    double? nearLat,
    double? nearLon,
  }) => _guard(
    'searchLocations("$query")',
    () => _searchLocations(query, nearLat, nearLon),
  );

  Future<List<LocationSuggestion>> _searchLocations(
    String query,
    double? nearLat,
    double? nearLon,
  ) async {
    final params = <String, String>{
      'q': query,
      'format': 'jsonv2',
      'limit': '10',
      'addressdetails': '1',
      'extratags': '1',
      'dedupe': '1',
      'email': contactEmail,
    };
    if (nearLat != null && nearLon != null) {
      const span = 0.45;
      params['viewbox'] =
          '${nearLon - span},${nearLat + span},${nearLon + span},${nearLat - span}';
      params['bounded'] = '0';
    }
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', params);
    final response = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      debugPrint('[Outly API] search body: ${_short(response.body)}');
      throw http.ClientException(
        'Location search failed (HTTP ${response.statusCode})',
        uri,
      );
    }
    final list = jsonDecode(response.body) as List;
    final results = <LocationSuggestion>[];
    for (final item in list) {
      final result = item as Map<String, dynamic>;
      final lat = double.tryParse(result['lat']?.toString() ?? '') ?? 0;
      final lon = double.tryParse(result['lon']?.toString() ?? '') ?? 0;
      if (lat == 0 || lon == 0) continue;
      final name = result['display_name'] as String? ?? '';
      final key = shortName(name).toLowerCase();
      final duplicate = results.any(
        (r) =>
            shortName(r.name).toLowerCase() == key &&
            distanceKm(r.latitude, r.longitude, lat, lon) < 0.05,
      );
      if (duplicate) continue;
      final address =
          (result['address'] as Map?)?.cast<String, dynamic>() ?? const {};
      var area = '';
      for (final field in const [
        'suburb', 'neighbourhood', 'quarter', 'village', 'city_district',
        'town', 'city', 'municipality',
      ]) {
        final value = (address[field] as String? ?? '').trim();
        if (value.isNotEmpty) {
          area = value;
          break;
        }
      }
      final extra = (result['extratags'] as Map?);
      results.add(
        LocationSuggestion(
          name: name,
          latitude: lat,
          longitude: lon,
          website: cleanUrl(extra?['website'] ?? extra?['contact:website']),
          area: area,
          distanceKm: (nearLat != null && nearLon != null)
              ? distanceKm(nearLat, nearLon, lat, lon)
              : null,
        ),
      );
    }
    if (nearLat != null && nearLon != null) {
      results.sort((a, b) => a.distanceKm!.compareTo(b.distanceKm!));
    }
    return results.take(8).toList();
  }

  Future<String?> reverseGeocode(double lat, double lon) =>
      _guard('reverseGeocode($lat, $lon)', () => _reverseGeocode(lat, lon));

  final _cityCache = <String, String>{};

  Future<String> cityOf(double lat, double lon) async {
    final key = '${lat.toStringAsFixed(2)},${lon.toStringAsFixed(2)}';
    final cached = _cityCache[key];
    if (cached != null) return cached;
    try {
      final city = await _guard('cityOf($lat, $lon)', () async {
        final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
          'lat': '$lat',
          'lon': '$lon',
          'format': 'jsonv2',
          'zoom': '12',
          'addressdetails': '1',
          'email': contactEmail,
        });
        final response = await http
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 8));
        if (response.statusCode != 200) return '';
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final address = (json['address'] as Map?)?.cast<String, dynamic>() ?? {};
        for (final field in const [
          'city', 'town', 'municipality', 'village', 'city_district', 'county',
        ]) {
          final value = (address[field] as String? ?? '').trim();
          if (value.isNotEmpty) return value;
        }
        return '';
      });
      if (city.isNotEmpty) _cityCache[key] = city;
      return city;
    } catch (_) {
      return '';
    }
  }

  Future<String?> _reverseGeocode(double lat, double lon) async {
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'lat': '$lat',
      'lon': '$lon',
      'format': 'jsonv2',
      'zoom': '18',
      'email': contactEmail,
    });
    final response = await http
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      debugPrint('[Outly API] reverseGeocode: HTTP ${response.statusCode} ${response.body}');
      return null;
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final name = (json['name'] as String? ?? '').trim();
    if (name.isNotEmpty) return name;
    final display = json['display_name'] as String? ?? '';
    final short = display
        .split(',')
        .take(2)
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .join(', ');
    return short.isEmpty ? null : short;
  }

  Future<List<NearbyPlace>> nearbyPlaces(
    double lat,
    double lon,
    PlaceCategory category, {
    int radiusMeters = 1500,
  }) => _guard(
    'nearbyPlaces(${category.name}, $lat, $lon)',
    () => _nearbyPlaces(lat, lon, category, radiusMeters),
  );

  Future<List<NearbyPlace>> _nearbyPlaces(
    double lat,
    double lon,
    PlaceCategory category,
    int radiusMeters,
  ) async {
    List<NearbyPlace> places;
    try {
      places = await _overpass(lat, lon, category, radiusMeters);
    } catch (overpassError) {
      debugPrint('[Outly API] Overpass failed, trying Nominatim: $overpassError');
      try {
        places = await _nominatimNearby(lat, lon, category, radiusMeters);
      } catch (nominatimError) {
        throw http.ClientException(
          'Nearby search failed. Overpass: $overpassError. Nominatim: $nominatimError',
          Uri.https('overpass-api.de', '/api/interpreter'),
        );
      }
    }
    final seen = <String>{};
    final unique = <NearbyPlace>[];
    for (final place in places) {
      final key =
          '${place.name.toLowerCase()}|${place.latitude.toStringAsFixed(3)}|${place.longitude.toStringAsFixed(3)}';
      if (seen.add(key)) unique.add(place);
    }
    unique.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return unique;
  }

  Future<List<NearbyPlace>> _overpass(
    double lat,
    double lon,
    PlaceCategory category,
    int radiusMeters,
  ) async {
    final clauses = category.filters
        .map((filter) => '  nwr$filter(around:$radiusMeters,$lat,$lon);')
        .join('\n');
    final query = '[out:json][timeout:10];\n(\n$clauses\n);\nout center 60;';
    final uri = Uri.https('overpass-api.de', '/api/interpreter');
    final response = await http
        .post(uri, headers: _headers, body: {'data': query})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      debugPrint('[Outly API] overpass body: ${_short(response.body)}');
      throw http.ClientException('HTTP ${response.statusCode}', uri);
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final places = <NearbyPlace>[];
    for (final element in (json['elements'] as List? ?? [])) {
      final place = NearbyPlace.fromOverpass(
        (element as Map).cast<String, dynamic>(),
        lat,
        lon,
      );
      if (place != null) places.add(place);
    }
    return places;
  }

  Future<List<NearbyPlace>> _nominatimNearby(
    double lat,
    double lon,
    PlaceCategory category,
    int radiusMeters,
  ) async {
    final dLat = radiusMeters / 111000.0;
    final dLon = dLat / math.cos(lat * math.pi / 180);
    final box = '${lon - dLon},${lat + dLat},${lon + dLon},${lat - dLat}';
    final out = <NearbyPlace>[];
    for (var i = 0; i < category.searchTerms.length; i++) {
      if (i > 0) await Future<void>.delayed(const Duration(milliseconds: 1100));
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': category.searchTerms[i],
        'format': 'jsonv2',
        'viewbox': box,
        'bounded': '1',
        'limit': '40',
        'addressdetails': '1',
        'extratags': '1',
        'email': contactEmail,
      });
      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        debugPrint('[Outly API] nominatim body: ${_short(response.body)}');
        throw http.ClientException('HTTP ${response.statusCode}', uri);
      }
      for (final item in jsonDecode(response.body) as List) {
        final place = NearbyPlace.fromNominatim(
          (item as Map).cast<String, dynamic>(),
          lat,
          lon,
        );
        if (place != null) out.add(place);
      }
    }
    return out;
  }

  Future<WeatherInfo?> fetchWeather(double lat, double lon, DateTime date) =>
      _guard(
        'fetchWeather($lat, $lon, ${ymd(date)})',
        () => _fetchWeather(lat, lon, date),
      );

  Future<WeatherInfo?> _fetchWeather(
    double lat,
    double lon,
    DateTime date,
  ) async {
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final day = DateTime.utc(date.year, date.month, date.day);
    final diff = day.difference(today).inDays;
    if (diff > 15) return null;

    final dateKey = ymd(day);
    final Uri uri;
    if (diff >= -91) {
      final pastDays = diff < 0 ? -diff + 1 : 1;
      final forecastDays = diff > 0 ? (diff + 2).clamp(1, 16) : 2;
      uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': '$lat',
        'longitude': '$lon',
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max',
        'timezone': 'auto',
        'past_days': '$pastDays',
        'forecast_days': '$forecastDays',
      });
    } else {
      uri = Uri.https('archive-api.open-meteo.com', '/v1/archive', {
        'latitude': '$lat',
        'longitude': '$lon',
        'start_date': dateKey,
        'end_date': dateKey,
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum',
        'timezone': 'auto',
      });
    }

    final response = await http.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      debugPrint('[Outly API] weather body: ${_short(response.body)}');
      throw http.ClientException(
        'Weather lookup failed (HTTP ${response.statusCode})',
        uri,
      );
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final daily = json['daily'] as Map<String, dynamic>?;
    if (daily == null) return null;
    final index = ((daily['time'] as List?) ?? []).indexOf(dateKey);
    if (index < 0) return null;

    num? at(String key) {
      final list = daily[key] as List?;
      if (list == null || index >= list.length) return null;
      return list[index] as num?;
    }

    final code = at('weather_code');
    final hi = at('temperature_2m_max');
    final lo = at('temperature_2m_min');
    if (code == null || hi == null || lo == null) return null;
    return WeatherInfo(
      code: code.toInt(),
      max: hi.toDouble(),
      min: lo.toDouble(),
      rainChance: at('precipitation_probability_max')?.round(),
      rainMm: at('precipitation_sum')?.toDouble(),
    );
  }
}
