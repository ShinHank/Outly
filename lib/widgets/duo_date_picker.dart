import 'package:flutter/material.dart';

import '../core/conflicts.dart';
import '../core/format.dart';
import 'duo.dart';
import '../theme/app_theme.dart';

Future<DateTimeRange?> showDuoDateRange(
  BuildContext context, {
  required DateTimeRange initial,
  required DateTime first,
  required DateTime last,
  String? excludeId,
}) => Navigator.of(context).push<DateTimeRange>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => _Picker(initial, DateUtils.dateOnly(first), last, excludeId),
  ),
);

class _Picker extends StatefulWidget {
  const _Picker(this.initial, this.first, this.last, this.excludeId);
  final DateTimeRange initial;
  final DateTime first;
  final DateTime last;
  final String? excludeId;

  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  late DateTime start = widget.initial.start;
  late DateTime end = widget.initial.end;
  late DateTime month = DateTime(start.year, start.month);
  bool pickingEnd = false;

  late final Map<DateTime, List<String>> busy = () {
    final days = <DateTime, List<String>>{};
    for (final entry in scheduleBook.value) {
      if (entry.gala.id == widget.excludeId) continue;
      var day = entry.gala.startDay;
      final last = entry.gala.lastDay;
      while (!day.isAfter(last)) {
        days.putIfAbsent(day, () => []).add(entry.gala.status);
        day = DateTime(day.year, day.month, day.day + 1);
      }
    }
    return days;
  }();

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
      return const SizedBox(height: 52);
    }
    final day = DateTime(month.year, month.month, number);
    final edge = DateUtils.isSameDay(day, start) || DateUtils.isSameDay(day, end);
    final inside = day.isAfter(start) && day.isBefore(end);
    final enabled = !day.isBefore(widget.first) && !day.isAfter(widget.last);
    final brand = context.brandColor;
    final booked = busy[day] ?? const <String>[];
    return GestureDetector(
      onTap: enabled ? () => tap(day) : null,
      child: Container(
        height: 50,
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          color: edge ? brand : (inside ? brand.withValues(alpha: 0.16) : null),
          borderRadius: BorderRadius.circular(14),
          boxShadow: edge
              ? [BoxShadow(color: duoShade(brand), offset: const Offset(0, 3))]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '$number',
              style: duoText(
                size: 16,
                weight: FontWeight.w900,
                color: edge
                    ? Colors.white
                    : (enabled ? context.duo.text : context.duo.border),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final status in booked.take(3))
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: edge
                            ? Colors.white
                            : status == 'Done'
                            ? context.muted
                            : brand,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final lead = month.weekday % 7;
    final title = MaterialLocalizations.of(context).formatMonthYear(month);
    final conflicts = findConflicts(
      start,
      DateUtils.isSameDay(start, end) ? null : end,
      excludeId: widget.excludeId,
    );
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
            const SizedBox(height: 12),
            if (conflicts.isNotEmpty) ...[
              ConflictBanner(conflicts, prefix: 'Already booked:'),
              const SizedBox(height: 12),
            ],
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
