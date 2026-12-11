import 'package:flutter/material.dart';

import '../core/format.dart';
import 'duo.dart';
import '../theme/app_theme.dart';

/// Full screen date range picker in the Duo style.
/// Tap once for a single day, then tap a later day to make it a range.
Future<DateTimeRange?> showDuoDateRange(
  BuildContext context, {
  required DateTimeRange initial,
  required DateTime first,
  required DateTime last,
}) => Navigator.of(context).push<DateTimeRange>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _Picker(initial, DateUtils.dateOnly(first), last),
  ),
);

class _Picker extends StatefulWidget {
  const _Picker(this.initial, this.first, this.last);
  final DateTimeRange initial;
  final DateTime first;
  final DateTime last;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late DateTime start = widget.initial.start;
  late DateTime end = widget.initial.end;
  late DateTime month = DateTime(start.year, start.month);
  bool pickingEnd = false;

  void tap(DateTime day) => setState(() {
    if (pickingEnd && day.isAfter(start)) {
      end = day;
      pickingEnd = false;
    } else {
      start = end = day;
      pickingEnd = true;
    }
  });

  void shift(int by) =>
      setState(() => month = DateTime(month.year, month.month + by));

  Widget cell(int number) {
    if (number < 1 || number > DateUtils.getDaysInMonth(month.year, month.month)) {
      return const SizedBox(height: 50);
    }
    final day = DateTime(month.year, month.month, number);
    final edge = DateUtils.isSameDay(day, start) || DateUtils.isSameDay(day, end);
    final inside = day.isAfter(start) && day.isBefore(end);
    final enabled = !day.isBefore(widget.first) && !day.isAfter(widget.last);
    final brand = context.brandColor;
    return GestureDetector(
      onTap: enabled ? () => tap(day) : null,
      child: Container(
        height: 46,
        margin: const EdgeInsets.all(2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: edge ? brand : (inside ? brand.withValues(alpha: 0.16) : null),
          borderRadius: BorderRadius.circular(14),
          boxShadow: edge
              ? [BoxShadow(color: duoShade(brand), offset: const Offset(0, 3))]
              : null,
        ),
        child: Text(
          '$number',
          style: duoText(
            size: 16,
            weight: FontWeight.w900,
            color: edge
                ? Colors.white
                : (enabled ? context.duo.text : context.duo.border),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final lead = month.weekday % 7;
    final title = MaterialLocalizations.of(context).formatMonthYear(month);
    return Scaffold(
      backgroundColor: duo.bg,
      appBar: AppBar(
        title: Text('Pick dates', style: duoText(size: 22, weight: FontWeight.w900)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              dateRangeText(start, DateUtils.isSameDay(start, end) ? null : end),
              style: duoText(size: 24, weight: FontWeight.w900, color: duo.text),
            ),
            Text(
              'Tap a later day for a longer outing.',
              style: duoText(color: duo.muted),
            ),
            const SizedBox(height: 16),
            DuoCard(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  Row(
                    children: [
                      DuoIconButton(
                        tooltip: 'Previous month',
                        icon: Icons.chevron_left_rounded,
                        color: Duo.orange,
                        onTap: () => shift(-1),
                      ),
                      Expanded(
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: duoText(size: 19, weight: FontWeight.w900, color: duo.text),
                        ),
                      ),
                      DuoIconButton(
                        tooltip: 'Next month',
                        icon: Icons.chevron_right_rounded,
                        color: Duo.orange,
                        onTap: () => shift(1),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      for (final d in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                        Expanded(
                          child: Center(
                            child: Text(d, style: duoText(size: 13, color: duo.muted)),
                          ),
                        ),
                    ],
                  ),
                  for (var r = 0; r < 6; r++)
                    Row(
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(child: cell(r * 7 + c - lead + 1)),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            DuoButton(
              label: 'Done',
              expand: true,
              onPressed: () =>
                  Navigator.pop(context, DateTimeRange(start: start, end: end)),
            ),
          ],
        ),
      ),
    );
  }
}
