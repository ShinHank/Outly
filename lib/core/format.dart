import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/gala.dart';
import 'constants.dart';

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
String dateText(DateTime d) => '${d.month}/${d.day}/${d.year}';
String two(int n) => n.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String groupDigits(String digits) =>
    digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

String money(double v) {
  final fixed = v.abs().toStringAsFixed(2).split('.');
  return '${v < 0 ? '-' : ''}$currency${groupDigits(fixed[0])}.${fixed[1]}';
}

class MoneyInputFormatter extends TextInputFormatter {
  const MoneyInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final dot = raw.indexOf('.');
    final whole = dot < 0 ? raw : raw.substring(0, dot);
    var frac = dot < 0 ? null : raw.substring(dot + 1).replaceAll('.', '');
    if (frac != null && frac.length > 2) frac = frac.substring(0, 2);
    final text = groupDigits(whole) + (frac == null ? '' : '.$frac');
    final cursor = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    final digitsBefore = newValue.text
        .substring(0, cursor)
        .replaceAll(RegExp(r'[^0-9.]'), '')
        .length;
    var offset = 0;
    var seen = 0;
    while (offset < text.length && seen < digitsBefore) {
      if (text[offset] != ',') seen++;
      offset++;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}

int daysUntil(DateTime d) {
  final now = DateTime.now();
  return DateTime(d.year, d.month, d.day)
      .difference(DateTime(now.year, now.month, now.day))
      .inDays;
}

String countdown(DateTime d) {
  final n = daysUntil(d);
  if (n == 0) return 'Today';
  if (n == 1) return 'Tomorrow';
  if (n > 1) return 'In $n days';
  if (n == -1) return 'Yesterday';
  return '${-n} days ago';
}

TimeOfDay? parseTime(String t) {
  final parts = t.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return TimeOfDay(hour: h, minute: m);
}

String formatTime(TimeOfDay t) => '${two(t.hour)}:${two(t.minute)}';

String timeLabel(String t) {
  final p = parseTime(t);
  if (p == null) return '';
  final h = p.hour % 12 == 0 ? 12 : p.hour % 12;
  return '$h:${two(p.minute)} ${p.hour < 12 ? 'AM' : 'PM'}';
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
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
String longDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}, ${d.year}';
String shortDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';

String shortName(String full) {
  final parts = full
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return full;
  final first = parts.first;
  final looksLikeNumber = RegExp(r'^[\d\s\-/]+$').hasMatch(first);
  if (looksLikeNumber && parts.length > 1) return '$first ${parts[1]}';
  return first;
}

(String, int) primaryPlaceParts(Gala gala) {
  final places = gala.places;
  if (places.isEmpty) return ('Location not set', 0);
  final index = gala.primaryIndex.clamp(0, places.length - 1);
  return (shortName(places[index].name), places.length - 1);
}

String planFileName(String name) {
  final base = name.trim().isEmpty
      ? 'gala'
      : name.trim().replaceAll(RegExp(r'\s+'), '_');
  return '${base}_plan.png';
}

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

String dateRangeText(DateTime start, DateTime? end) =>
    end == null || sameDay(start, end)
    ? dateText(start)
    : '${dateText(start)} – ${dateText(end)}';

String longDateRange(DateTime start, DateTime? end) =>
    end == null || sameDay(start, end)
    ? longDate(start)
    : '${shortDate(start)} – ${shortDate(end)}, ${end.year}';

String shortDateRange(DateTime start, DateTime? end) =>
    end == null || sameDay(start, end)
    ? shortDate(start)
    : '${shortDate(start)} – ${shortDate(end)}';

String whenLabel(DateTime start, DateTime? end) {
  final last = end ?? start;
  if (daysUntil(start) < 0 && daysUntil(last) >= 0) return 'Happening now';
  return countdown(start);
}

String dayLabel(int index, DateTime start) =>
    'Day ${index + 1} · ${shortDate(addDays(start, index))}';

String cleanUrl(Object? raw) {
  if (raw is! String) return '';
  var url = raw.split(';').first.trim();
  if (url.isEmpty) return '';
  if (!url.startsWith('http://') && !url.startsWith('https://')) {
    url = 'https://$url';
  }
  return url;
}
