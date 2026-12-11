import 'package:flutter/material.dart';

import '../models/gala.dart';
import '../widgets/duo.dart';
import 'format.dart';

/// One gala already on the user's schedule: one of their own, or a shared
/// gala they joined (and did not pass on).
class ScheduleEntry {
  const ScheduleEntry(this.gala, {this.shared = false});
  final Gala gala;
  final bool shared;
}

/// Everything currently on the user's schedule. The home screen keeps this
/// up to date; the editor and the invitation cards read it to warn about
/// double-booked days.
final scheduleBook = ValueNotifier<List<ScheduleEntry>>(const []);

/// Galas on the schedule whose days overlap [start]–[end] (inclusive).
/// [excludeId] skips the gala being edited or the one being invited to.
List<ScheduleEntry> findConflicts(
  DateTime start,
  DateTime? end, {
  String? excludeId,
  List<ScheduleEntry>? from,
}) {
  final first = DateTime(start.year, start.month, start.day);
  var last = end == null ? first : DateTime(end.year, end.month, end.day);
  if (last.isBefore(first)) last = first;
  return [
    for (final entry in from ?? scheduleBook.value)
      if (entry.gala.id != excludeId &&
          !entry.gala.lastDay.isBefore(first) &&
          !last.isBefore(entry.gala.startDay))
        entry,
  ]..sort((a, b) => a.gala.date.compareTo(b.gala.date));
}

String conflictSummary(List<ScheduleEntry> conflicts) {
  if (conflicts.isEmpty) return '';
  final first = conflicts.first.gala;
  final when = shortDateRange(first.date, first.endDate);
  final more = conflicts.length - 1;
  return '"${first.name}" ($when)${more > 0 ? ' and $more more' : ''}';
}

/// Asks before booking a day that already has something. Returns true when
/// the user wants to go ahead anyway; true right away when nothing clashes.
Future<bool> confirmConflicts(
  BuildContext context,
  List<ScheduleEntry> conflicts, {
  required String title,
  required String proceedLabel,
  String cancelLabel = 'Go back',
}) async {
  if (conflicts.isEmpty) return true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final duo = dialogContext.duo;
      return AlertDialog(
        icon: const Icon(
          Icons.event_busy_rounded,
          color: Duo.orangeDeep,
          size: 34,
        ),
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              conflicts.length == 1
                  ? 'You already have a gala on this day:'
                  : 'You already have ${conflicts.length} galas on these days:',
              style: duoText(size: 14.5, weight: FontWeight.w700, color: duo.text),
            ),
            const SizedBox(height: 10),
            for (final entry in conflicts.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      entry.shared
                          ? Icons.group_rounded
                          : Icons.celebration_rounded,
                      size: 18,
                      color: Duo.orangeDeep,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${entry.gala.name} · '
                        '${shortDateRange(entry.gala.date, entry.gala.endDate)}'
                        '${entry.shared ? ' · shared' : ''}',
                        style: duoText(
                          size: 14,
                          weight: FontWeight.w800,
                          color: duo.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (conflicts.length > 4)
              Text(
                '+${conflicts.length - 4} more',
                style: duoText(
                  size: 13,
                  weight: FontWeight.w700,
                  color: duo.muted,
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(proceedLabel),
          ),
        ],
      );
    },
  );
  return ok == true;
}

/// A small orange warning row, shown under a date that is already booked.
class ConflictBanner extends StatelessWidget {
  const ConflictBanner(this.conflicts, {super.key, this.prefix = 'Same day as'});
  final List<ScheduleEntry> conflicts;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    if (conflicts.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Duo.orange.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Duo.orange.withValues(alpha: 0.5), width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, size: 18, color: Duo.orangeDeep),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$prefix ${conflictSummary(conflicts)}',
              style: duoText(
                size: 13,
                weight: FontWeight.w800,
                color: Duo.orangeDeep,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
