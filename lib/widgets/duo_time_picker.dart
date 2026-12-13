import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/format.dart';
import '../theme/app_theme.dart';
import 'duo.dart';

/// What the sheet returns: the chosen time (null = "no time") and day index.
typedef DuoTimeResult = ({TimeOfDay? time, int day});

/// Wheel-style time picker shown as a bottom sheet. Returns null if dismissed.
///
/// Pass [days] (labels) to also pick which day of a multi-day gala the stop
/// is on, and [title] to show what the time is for.
Future<DuoTimeResult?> showDuoTimePicker(
  BuildContext context, {
  TimeOfDay? initial,
  String? title,
  List<String>? days,
  int initialDay = 0,
}) => showModalBottomSheet<DuoTimeResult>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: context.duo.bg,
  builder: (_) => _TimeSheet(
    initial: initial,
    title: title,
    days: days,
    initialDay: initialDay,
  ),
);

const _presets = <(String, TimeOfDay)>[
  ('Morning', TimeOfDay(hour: 9, minute: 0)),
  ('Lunch', TimeOfDay(hour: 12, minute: 0)),
  ('Afternoon', TimeOfDay(hour: 15, minute: 0)),
  ('Evening', TimeOfDay(hour: 18, minute: 0)),
  ('Night', TimeOfDay(hour: 20, minute: 0)),
];

class _TimeSheet extends StatefulWidget {
  const _TimeSheet({
    required this.initial,
    required this.title,
    required this.days,
    required this.initialDay,
  });
  final TimeOfDay? initial;
  final String? title;
  final List<String>? days;
  final int initialDay;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late final TimeOfDay start =
      widget.initial ?? const TimeOfDay(hour: 18, minute: 0);
  late int hour12 = start.hourOfPeriod == 0 ? 12 : start.hourOfPeriod;
  late int minute = start.minute;
  late bool pm = start.period == DayPeriod.pm;
  late int day = widget.initialDay;

  late final FixedExtentScrollController hourCtl = FixedExtentScrollController(
    initialItem: hour12 - 1,
  );
  late final FixedExtentScrollController minuteCtl =
      FixedExtentScrollController(initialItem: minute);
  late final FixedExtentScrollController periodCtl =
      FixedExtentScrollController(initialItem: pm ? 1 : 0);

  @override
  void dispose() {
    hourCtl.dispose();
    minuteCtl.dispose();
    periodCtl.dispose();
    super.dispose();
  }

  TimeOfDay get value =>
      TimeOfDay(hour: (hour12 % 12) + (pm ? 12 : 0), minute: minute);

  String get caption {
    final h = value.hour;
    if (h < 5) return 'Late night';
    if (h < 12) return 'Morning';
    if (h < 14) return 'Midday';
    if (h < 17) return 'Afternoon';
    if (h < 21) return 'Evening';
    return 'Night';
  }

  int _nearest(int current, int target, int count) {
    var diff = (target - current) % count;
    if (diff > count ~/ 2) diff -= count;
    return current + diff;
  }

  void applyPreset(TimeOfDay t) {
    final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    HapticFeedback.selectionClick();
    setState(() {
      pm = t.period == DayPeriod.pm;
      hour12 = h;
      minute = t.minute;
    });
    const dur = Duration(milliseconds: 260);
    hourCtl.animateToItem(
      _nearest(hourCtl.selectedItem, h - 1, 12),
      duration: dur,
      curve: Curves.easeOut,
    );
    minuteCtl.animateToItem(
      _nearest(minuteCtl.selectedItem, t.minute, 60),
      duration: dur,
      curve: Curves.easeOut,
    );
    periodCtl.animateToItem(
      pm ? 1 : 0,
      duration: dur,
      curve: Curves.easeOut,
    );
  }

  Widget wheel({
    required FixedExtentScrollController controller,
    required List<String> labels,
    required int selected,
    required ValueChanged<int> onPick,
    bool loop = true,
  }) {
    final duo = context.duo;
    final count = labels.length;
    final children = [
      for (var i = 0; i < count; i++)
        Center(
          child: Text(
            labels[i],
            style: duoText(
              size: i == selected ? 30 : 23,
              weight: FontWeight.w900,
              color: i == selected ? context.brandColor : duo.muted,
            ),
          ),
        ),
    ];
    return ListWheelScrollView.useDelegate(
      controller: controller,
      itemExtent: 48,
      perspective: 0.002,
      diameterRatio: 2.4,
      physics: const FixedExtentScrollPhysics(),
      overAndUnderCenterOpacity: 0.4,
      onSelectedItemChanged: (raw) {
        final i = loop ? raw % count : raw;
        if (i != selected) HapticFeedback.selectionClick();
        onPick(i);
      },
      childDelegate: loop
          ? ListWheelChildLoopingListDelegate(children: children)
          : ListWheelChildListDelegate(children: children),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final brand = context.brandColor;
    final days = widget.days;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.title != null)
              Text(
                widget.title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: duoText(
                  size: 16,
                  weight: FontWeight.w900,
                  color: duo.text,
                ),
              ),
            Text(
              timeLabel(formatTime(value)),
              textAlign: TextAlign.center,
              style: duoText(size: 44, weight: FontWeight.w900, color: brand),
            ),
            Text(
              caption,
              textAlign: TextAlign.center,
              style: duoText(
                size: 14,
                weight: FontWeight.w800,
                color: duo.muted,
              ),
            ),
            if (days != null && days.length > 1) ...[
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < days.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: DuoChoice(
                          label: days[i],
                          dense: true,
                          selected: day == i,
                          onTap: () => setState(() => day = i),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              height: 190,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 52,
                    decoration: BoxDecoration(
                      color: brand.withValues(alpha: duo.dark ? 0.18 : 0.10),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: brand.withValues(alpha: 0.45),
                        width: 2,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: wheel(
                          controller: hourCtl,
                          labels: [for (var i = 1; i <= 12; i++) '$i'],
                          selected: hour12 - 1,
                          onPick: (i) => setState(() => hour12 = i + 1),
                        ),
                      ),
                      Text(
                        ':',
                        style: duoText(
                          size: 30,
                          weight: FontWeight.w900,
                          color: duo.muted,
                        ),
                      ),
                      Expanded(
                        child: wheel(
                          controller: minuteCtl,
                          labels: [for (var i = 0; i < 60; i++) two(i)],
                          selected: minute,
                          onPick: (i) => setState(() => minute = i),
                        ),
                      ),
                      Expanded(
                        child: wheel(
                          controller: periodCtl,
                          labels: const ['AM', 'PM'],
                          selected: pm ? 1 : 0,
                          loop: false,
                          onPick: (i) => setState(() => pm = i == 1),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final preset in _presets)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: DuoChoice(
                        label: preset.$1,
                        dense: true,
                        selected:
                            value.hour == preset.$2.hour &&
                            value.minute == preset.$2.minute,
                        onTap: () => applyPreset(preset.$2),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                if (widget.initial != null) ...[
                  Expanded(
                    child: DuoButton(
                      label: 'No time',
                      kind: DuoButtonKind.secondary,
                      expand: true,
                      onPressed: () =>
                          Navigator.pop(context, (time: null, day: day)),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  flex: 2,
                  child: DuoButton(
                    label: 'Set time',
                    icon: Icons.check_rounded,
                    expand: true,
                    onPressed: () =>
                        Navigator.pop(context, (time: value, day: day)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
