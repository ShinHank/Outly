const _weekdays = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// "today", "tomorrow", "on Saturday" or "on Dec 20", for a gala that starts
/// on [start].
String _when(DateTime start, DateTime today) {
  if (!start.isAfter(today)) return 'today';
  final ahead = start.difference(today).inDays;
  if (ahead == 1) return 'tomorrow';
  if (ahead < 7) return 'on ${_weekdays[start.weekday - 1]}';
  return 'on ${_months[start.month - 1]} ${start.day}';
}

/// One short, useful line for the mascot to say on a gala's page, from the
/// forecast ([weatherCode] is the Open-Meteo code, -1 when unknown).
///
/// Returns null when there is nothing worth saying: no forecast, or the gala
/// is already over. [now] is only for tests.
String? galaTip({
  required DateTime start,
  required DateTime last,
  required int weatherCode,
  DateTime? now,
}) {
  final today = _day(now ?? DateTime.now());
  final first = _day(start);
  final end = _day(last);
  if (end.isBefore(today)) return null;
  final when = _when(first, today);
  return switch (weatherCode) {
    0 || 1 => 'Sunny $when. Bring sunscreen!',
    2 => 'Partly cloudy $when. Nice day out!',
    3 => 'Overcast $when. Bring a light jacket!',
    45 || 48 => 'Fog $when. Take it slow!',
    51 || 53 || 55 || 56 || 57 => 'Drizzle $when. Bring an umbrella!',
    61 ||
    63 ||
    65 ||
    66 ||
    67 ||
    80 ||
    81 ||
    82 => 'Rain $when. Bring an umbrella!',
    71 || 73 || 75 || 77 || 85 || 86 => 'Snow $when. Dress warm!',
    95 || 96 || 99 => 'Storms $when. Stay flexible!',
    _ => null,
  };
}
