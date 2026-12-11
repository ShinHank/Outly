import 'package:flutter_test/flutter_test.dart';
import '../lib/core/mascot_tips.dart';

void main() {
  // A Friday.
  final now = DateTime(2026, 12, 11, 17, 35);

  String? tip(DateTime start, int code, {DateTime? last}) => galaTip(
    start: start,
    last: last ?? start,
    weatherCode: code,
    now: now,
  );

  test('names the weekday for a gala this week', () {
    expect(
      tip(DateTime(2026, 12, 12), 51),
      'Drizzle tomorrow. Bring an umbrella!',
    );
    expect(
      tip(DateTime(2026, 12, 13), 51),
      'Drizzle on Sunday. Bring an umbrella!',
    );
  });

  test('says today for a gala that is on now, even a multi-day one', () {
    expect(tip(DateTime(2026, 12, 11), 0), 'Sunny today. Bring sunscreen!');
    expect(
      tip(DateTime(2026, 12, 9), 71, last: DateTime(2026, 12, 12)),
      'Snow today. Dress warm!',
    );
  });

  test('uses the date when it is a week or more away', () {
    expect(
      tip(DateTime(2026, 12, 20), 63),
      'Rain on Dec 20. Bring an umbrella!',
    );
  });

  test('stays quiet without a forecast or after the gala is over', () {
    expect(tip(DateTime(2026, 12, 13), -1), isNull);
    expect(tip(DateTime(2026, 12, 10), 0), isNull);
  });
}
