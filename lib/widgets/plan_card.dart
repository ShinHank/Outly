import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../core/format.dart';
import '../core/schedule.dart';
import '../models/avatar.dart';
import '../models/location.dart';
import '../models/weather_info.dart';
import '../theme/app_theme.dart';
import 'duo.dart' show duoShade;
import 'pop.dart' show PopColors;

/// Designs offered for the plan image. The index is what gets saved on the
/// gala, so keep the order. 0 is the original look.
const planStyleNames = ['Classic', 'Duo', 'Pop', 'Clean'];

/// The shareable plan image: a poster-style ticket with a date block, a
/// timeline of stops, the people coming and the plan notes.
///
/// It can be drawn in several designs ([style]) and in any background colour.
/// It is always drawn on a 360px-wide canvas and scaled to fit, so exports
/// look identical on every device. The height grows with the number of stops,
/// participants, tags and the length of the plan.
class PlanCard extends StatelessWidget {
  const PlanCard({
    super.key,
    required this.name,
    required this.date,
    this.endDate,
    required this.locations,
    required this.tags,
    required this.plan,
    this.weatherText = '',
    this.weatherCode = -1,
    this.guests = const [],
    this.guestColors = const [],
    this.background = 0,
    this.style = 0,
    this.status = '',
  });
  final String name;
  final DateTime date;

  /// Last day of a multi-day outing, or null for a single day.
  final DateTime? endDate;
  final List<GalaLocation> locations;
  final List<String> tags;
  final String plan;
  final String weatherText;
  final int weatherCode;

  /// Names of the people who are coming.
  final List<String> guests;

  /// Avatar value (colour or profile picture) for each entry of [guests], or
  /// null when the person has none. Shorter lists are treated as null.
  final List<int?> guestColors;

  /// Background colour (ARGB). 0 means the default Outly blue.
  final int background;

  /// Design: 0 Classic, 1 Duo, 2 Pop, 3 Clean (see [planStyleNames]).
  final int style;

  /// Planning, Upcoming or Done. Left out of the image when empty.
  final String status;

  static const _canvasWidth = 360.0;
  static const _minHeight = 560.0;
  static const _padding = 26.0;
  static const _months = [
    'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
  ];
  static const _weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

  static const _duoLine = Color(0xFFE5E5E5);
  static const _duoText = Color(0xFF3C3C3C);
  static const _duoMuted = Color(0xFF9A9A9A);
  static const _cleanPaper = Color(0xFFFAF8F5);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : _canvasWidth;
      // A tight width makes FittedBox scale the canvas up or down to fit,
      // and the height follows the content.
      return SizedBox(
        width: width,
        child: FittedBox(
          fit: BoxFit.fitWidth,
          alignment: Alignment.topCenter,
          child: SizedBox(width: _canvasWidth, child: canvas()),
        ),
      );
    },
  );

  // ---------------------------------------------------------------- look --

  int get _s => style.clamp(0, planStyleNames.length - 1);

  /// Dark end of the chosen colour (text on white, calendar band).
  Color get _deep => planGradient(background).first;

  /// Bright end of the chosen colour (solid fills in the flat designs).
  Color get _light => planGradient(background).last;

  Color get _text => switch (_s) {
    1 => _duoText,
    2 => PopColors.ink,
    3 => const Color(0xFF1F1F1F),
    _ => Colors.white,
  };

  Color get _sub => switch (_s) {
    1 => _duoMuted,
    2 => PopColors.ink.withAlpha(150),
    3 => const Color(0xFF8A8A8A),
    _ => Colors.white70,
  };

  Color get _line => switch (_s) {
    1 => _duoLine,
    2 => PopColors.ink,
    3 => const Color(0xFFDDDAD5),
    _ => Colors.white24,
  };

  Color get _brandText => switch (_s) {
    1 => _deep,
    2 => PopColors.ink,
    3 => _text,
    _ => Colors.white,
  };

  /// Text style for the active design. [display] picks the heading font.
  TextStyle _t(
    double size, {
    FontWeight weight = FontWeight.w700,
    Color? color,
    double? height,
    double? spacing,
    bool display = false,
  }) {
    final c = color ?? _text;
    switch (_s) {
      case 1:
        return GoogleFonts.nunito(
          fontSize: size,
          fontWeight: weight,
          color: c,
          height: height,
          letterSpacing: spacing,
        );
      case 2:
        return display
            ? GoogleFonts.fredoka(
                fontSize: size,
                fontWeight: weight,
                color: c,
                height: height,
                letterSpacing: spacing,
              )
            : GoogleFonts.nunito(
                fontSize: size,
                fontWeight: weight,
                color: c,
                height: height,
                letterSpacing: spacing,
              );
      case 3:
        return display
            ? GoogleFonts.playfairDisplay(
                fontSize: size,
                fontWeight: weight,
                color: c,
                height: height,
                letterSpacing: spacing,
              )
            : GoogleFonts.dmSans(
                fontSize: size,
                fontWeight: weight,
                color: c,
                height: height,
                letterSpacing: spacing,
              );
      default:
        return TextStyle(
          fontSize: size,
          fontWeight: weight,
          color: c,
          height: height,
          letterSpacing: spacing,
        );
    }
  }

  // ------------------------------------------------------------- pieces --

  Widget caption(String text) {
    final color = switch (_s) {
      1 => _deep,
      2 => PopColors.ink,
      3 => _deep,
      _ => Colors.white,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Text(text, style: _t(11, weight: FontWeight.w900, color: color, spacing: 2)),
          const SizedBox(width: 10),
          Expanded(child: Container(height: _s == 2 ? 2 : 1, color: _line)),
        ],
      ),
    );
  }

  Widget tagPill(String text, [int i = 0]) {
    var fill = Colors.transparent;
    var border = Colors.white54;
    var width = 1.0;
    switch (_s) {
      case 1:
        border = _duoLine;
        width = 2;
      case 2:
        fill = PopColors.cardTones[i % PopColors.cardTones.length];
        border = PopColors.ink;
        width = 2;
      case 3:
        border = const Color(0xFFD6D2CC);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: border, width: width),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.fade,
          style: _t(12, color: _s == 3 ? const Color(0xFF444444) : _text),
        ),
      ),
    );
  }

  Widget statusPill() {
    var fill = Colors.white;
    var fg = _deep;
    Border? border;
    List<BoxShadow>? shadow;
    switch (_s) {
      case 1:
        fill = _light;
        fg = Colors.white;
        shadow = [BoxShadow(color: duoShade(_light, 0.15), offset: const Offset(0, 3))];
      case 2:
        fill = PopColors.sun;
        fg = PopColors.ink;
        border = Border.all(color: PopColors.ink, width: 2);
      case 3:
        fill = Colors.transparent;
        border = Border.all(color: _deep, width: 1.4);
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        border: border,
        boxShadow: shadow,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(
          status.toUpperCase(),
          style: _t(10.5, weight: FontWeight.w900, color: fg, spacing: 1.6),
        ),
      ),
    );
  }

  Widget header() => Row(
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Image.asset('assets/logo.png', width: 26, height: 26),
      ),
      const SizedBox(width: 8),
      Text(
        'OUTLY',
        style: _t(13, weight: FontWeight.w900, color: _brandText, spacing: 2.4, display: true),
      ),
      const Spacer(),
      if (status.isNotEmpty) statusPill(),
    ],
  );

  Widget weatherChip() {
    final fill = switch (_s) {
      1 => _light.withAlpha(30),
      2 => const Color(0xFFA9D8FF),
      3 => Colors.transparent,
      _ => Colors.white.withAlpha(40),
    };
    final fg = switch (_s) {
      1 => _deep,
      2 => PopColors.ink,
      3 => _text,
      _ => Colors.white,
    };
    final border = switch (_s) {
      2 => Border.all(color: PopColors.ink, width: 2),
      3 => Border.all(color: _line),
      _ => null,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        border: border,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(weatherIconFor(weatherCode), color: fg, size: 16),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                weatherText,
                maxLines: 2,
                overflow: TextOverflow.fade,
                style: _t(12, weight: FontWeight.w600, color: fg, height: 1.2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Calendar tile: month on a band, big day, weekday.
  Widget dateTile(bool multiDay) {
    final sameMonth =
        multiDay && endDate!.month == date.month && endDate!.year == date.year;
    final dayText = sameMonth ? '${date.day}–${endDate!.day}' : '${date.day}';
    final band = switch (_s) {
      1 => _light,
      2 => PopColors.sun,
      3 => Colors.transparent,
      _ => _deep,
    };
    final bandText = switch (_s) {
      1 => Colors.white,
      2 => PopColors.ink,
      3 => _deep,
      _ => Colors.white,
    };
    final dayColor = _s == 2 ? PopColors.ink : _deep;
    final weekdayColor = switch (_s) {
      1 => _duoMuted,
      2 => PopColors.ink.withAlpha(150),
      3 => const Color(0xFF8A8A8A),
      _ => Colors.black54,
    };
    final border = switch (_s) {
      1 => Border.all(color: _light, width: 2.5),
      2 => Border.all(color: PopColors.ink, width: 2.5),
      3 => Border.all(color: _deep, width: 1.5),
      _ => null,
    };
    final shadow = switch (_s) {
      1 => [BoxShadow(color: duoShade(_light, 0.15), offset: const Offset(0, 4))],
      2 => [const BoxShadow(color: PopColors.ink, offset: Offset(0, 4))],
      3 => <BoxShadow>[],
      _ => [
        BoxShadow(
          color: Colors.black.withAlpha(50),
          blurRadius: 16,
          offset: const Offset(0, 8),
        ),
      ],
    };
    return Container(
      width: 84,
      decoration: BoxDecoration(
        color: Colors.white,
        border: border,
        borderRadius: BorderRadius.circular(_s == 3 ? 14 : 20),
        boxShadow: shadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: double.infinity,
            color: band,
            padding: const EdgeInsets.symmetric(vertical: 6),
            alignment: Alignment.center,
            child: Text(
              _months[date.month - 1],
              style: _t(12, weight: FontWeight.w900, color: bandText, spacing: 2.4),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(6, sameMonth ? 12 : 8, 6, 0),
            // A range like 26–28 is smaller and stays on one line.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                dayText,
                maxLines: 1,
                softWrap: false,
                style: _t(
                  sameMonth ? 22 : 38,
                  weight: FontWeight.w900,
                  color: dayColor,
                  height: 1,
                  display: true,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 10),
            child: Text(
              multiDay && !sameMonth
                  ? '→ ${_months[endDate!.month - 1]} ${endDate!.day}'
                  : _weekdays[date.weekday - 1],
              style: _t(10, weight: FontWeight.w800, color: weekdayColor, spacing: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget dayHeader(int day) {
    final when = DateTime(date.year, date.month, date.day + day);
    return Padding(
      padding: const EdgeInsets.only(left: 62, bottom: 10, top: 2),
      child: Text(
        'DAY ${day + 1} · ${_months[when.month - 1]} ${when.day}',
        style: _t(11, weight: FontWeight.w800, color: _sub, spacing: 1.4),
      ),
    );
  }

  Widget badge(int index) {
    final fill = switch (_s) {
      1 => _light,
      2 => PopColors.sun,
      3 => _deep,
      _ => Colors.white,
    };
    final fg = switch (_s) {
      1 => Colors.white,
      2 => PopColors.ink,
      3 => Colors.white,
      _ => _deep,
    };
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: _s == 2 ? Border.all(color: PopColors.ink, width: 2) : null,
      ),
      child: Text('${index + 1}', style: _t(12, weight: FontWeight.w900, color: fg)),
    );
  }

  /// One stop on the timeline: time, numbered badge on a rail, place name.
  Widget stopRow(int index) {
    final stop = locations[index];
    final last = index == locations.length - 1;
    final rail = switch (_s) {
      1 => _duoLine,
      2 => PopColors.ink,
      3 => const Color(0xFFDDDAD5),
      _ => Colors.white38,
    };
    final railWidth = switch (_s) {
      1 => 3.0,
      2 => 2.5,
      3 => 1.5,
      _ => 2.0,
    };
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 52,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                stop.time.isEmpty ? '' : timeLabel(stop.time),
                textAlign: TextAlign.right,
                style: _t(11, weight: FontWeight.w800, color: _sub),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Column(
            children: [
              badge(index),
              if (!last) Expanded(child: Container(width: railWidth, color: rail)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 3, bottom: last ? 0 : 16),
              child: Text(
                shortName(stop.name),
                maxLines: 2,
                overflow: TextOverflow.fade,
                style: _t(15, height: 1.2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget timeline(bool multiDay) {
    final rows = <Widget>[];
    int? lastDay;
    for (var i = 0; i < locations.length; i++) {
      final day = stopDay(locations[i], date);
      if (multiDay && day != lastDay) {
        rows.add(dayHeader(day));
        lastDay = day;
      }
      rows.add(stopRow(i));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows);
  }

  Widget avatar(String label, int i, {bool filled = true, int? picture}) {
    final Color fill;
    final Color fg;
    final Color ring;
    switch (_s) {
      case 1:
        fill = filled ? _light : _duoLine;
        fg = filled ? Colors.white : _duoMuted;
        ring = Colors.white;
      case 2:
        fill = filled
            ? PopColors.cardTones[i % PopColors.cardTones.length]
            : Colors.white;
        fg = PopColors.ink;
        ring = PopColors.ink;
      case 3:
        fill = filled ? _deep : const Color(0xFFEDEAE5);
        fg = filled ? Colors.white : const Color(0xFF8A8A8A);
        ring = _cleanPaper;
      default:
        fill = filled ? Colors.white : _deep;
        fg = filled ? _deep : Colors.white;
        ring = _deep;
    }
    final asset = picture == null ? null : avatarAsset(picture);
    if (asset != null) {
      // The person's chosen profile picture.
      return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: avatarColor(picture!),
          shape: BoxShape.circle,
          border: Border.all(color: ring, width: 2.5),
          image: DecorationImage(
            image: avatarImage(asset, width: 120),
            fit: BoxFit.cover,
          ),
        ),
      );
    }
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: ring, width: 2.5),
      ),
      child: Text(label, style: _t(14, weight: FontWeight.w900, color: fg)),
    );
  }

  Widget avatarStack(List<String> names, List<int?> pictures) {
    const overlap = 24.0;
    final shown = names.take(7).toList();
    final extra = names.length - shown.length;
    final count = shown.length + (extra > 0 ? 1 : 0);
    return SizedBox(
      height: 36,
      width: 36 + (count - 1) * overlap,
      child: Stack(
        children: [
          for (var i = 0; i < shown.length; i++)
            Positioned(
              left: i * overlap,
              child: avatar(
                shown[i].trim()[0].toUpperCase(),
                i,
                picture: pictures[i],
              ),
            ),
          if (extra > 0)
            Positioned(
              left: shown.length * overlap,
              child: avatar('+$extra', shown.length, filled: false),
            ),
        ],
      ),
    );
  }

  Widget dashedLine() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (var i = 0; i < 38; i++)
        Container(
          width: 4,
          height: 2,
          color: _s == 0 ? Colors.white38 : _line,
        ),
    ],
  );

  Widget titleBlock() {
    final label = name.trim().isEmpty ? 'Untitled gala' : name.trim();
    if (_s == 2) {
      final onColor = ThemeData.estimateBrightnessForColor(_light) ==
              Brightness.dark
          ? Colors.white
          : PopColors.ink;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          color: _light,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: PopColors.ink, width: 2.5),
          boxShadow: const [BoxShadow(color: PopColors.ink, offset: Offset(0, 5))],
        ),
        child: Text(
          label,
          maxLines: 3,
          overflow: TextOverflow.fade,
          style: _t(30, color: onColor, height: 1.08, display: true),
        ),
      );
    }
    return Text(
      label,
      maxLines: 3,
      overflow: TextOverflow.fade,
      style: _t(
        34,
        weight: _s == 3 ? FontWeight.w800 : FontWeight.w900,
        height: _s == 3 ? 1.1 : 1.04,
        spacing: _s == 3 ? -0.5 : -0.8,
        display: true,
      ),
    );
  }

  Widget planBox() {
    final text = Text(
      plan.trim(),
      maxLines: 12,
      overflow: TextOverflow.fade,
      style: _t(
        14,
        weight: _s == 0 ? FontWeight.w400 : FontWeight.w600,
        height: 1.4,
      ),
    );
    switch (_s) {
      case 1:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF7F7F7),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _duoLine, width: 2),
          ),
          child: text,
        );
      case 2:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: PopColors.sun,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: PopColors.ink, width: 2.5),
            boxShadow: const [BoxShadow(color: PopColors.ink, offset: Offset(0, 4))],
          ),
          child: text,
        );
      case 3:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: _deep, width: 3)),
          ),
          child: text,
        );
      default:
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(34),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white24),
          ),
          child: text,
        );
    }
  }

  // ------------------------------------------------------------- canvas --

  /// All the content, shared by every design.
  Widget column() {
    final multiDay = endDate != null && !sameDay(date, endDate!);
    final days = multiDay ? endDate!.difference(date).inDays + 1 : 1;
    final shownTags = tags.take(6).toList();
    final extraTags = tags.length - shownTags.length;
    final keep = [
      for (var i = 0; i < guests.length; i++)
        if (guests[i].trim().isNotEmpty) i,
    ];
    final people = [for (final i in keep) guests[i]];
    final peopleColors = [
      for (final i in keep) i < guestColors.length ? guestColors[i] : null,
    ];

    return Padding(
      padding: const EdgeInsets.all(_padding),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header(),
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              dateTile(multiDay),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      longDateRange(date, endDate),
                      style: _t(15, weight: FontWeight.w800, height: 1.25),
                    ),
                    if (multiDay)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '$days days',
                          style: _t(12, color: _sub),
                        ),
                      ),
                    if (weatherText.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: weatherChip(),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          titleBlock(),
          if (shownTags.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < shownTags.length; i++)
                  tagPill(shownTags[i], i),
                if (extraTags > 0) tagPill('+$extraTags', shownTags.length),
              ],
            ),
          ],
          const SizedBox(height: 26),
          if (locations.isNotEmpty) ...[
            caption('ITINERARY'),
            timeline(multiDay),
            const SizedBox(height: 26),
          ],
          if (people.isNotEmpty) ...[
            caption('WHO\'S COMING · ${people.length}'),
            avatarStack(people, peopleColors),
            const SizedBox(height: 10),
            Text(
              people.map((p) => p.trim()).join(', '),
              maxLines: 4,
              overflow: TextOverflow.fade,
              style: _t(13, weight: FontWeight.w600, height: 1.35),
            ),
            const SizedBox(height: 26),
          ],
          if (plan.trim().isNotEmpty) ...[
            caption('THE PLAN'),
            planBox(),
            const SizedBox(height: 26),
          ],
          dashedLine(),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                'Planned with Outly',
                style: _t(12, color: _sub, spacing: 0.4),
              ),
              const Spacer(),
              Icon(Icons.north_east_rounded, color: _sub, size: 16),
            ],
          ),
        ],
      ),
    );
  }

  Widget canvas() {
    switch (_s) {
      case 1:
        return duoFrame(column());
      case 2:
        return popFrame(column());
      case 3:
        return cleanFrame(column());
      default:
        return classicFrame(column());
    }
  }

  /// The original look: colour gradient, dot grid, light sweep, faded logo.
  Widget classicFrame(Widget body) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: _minHeight),
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: planGradient(background),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _DotGridPainter(Colors.white.withAlpha(26)),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.white.withAlpha(36), Colors.transparent],
                    stops: const [0, 0.45],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
            ),
            Positioned(
              right: -44,
              bottom: -34,
              child: Opacity(
                opacity: 0.12,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(105),
                  child: Image.asset('assets/logo.png', width: 210, height: 210),
                ),
              ),
            ),
            body,
          ],
        ),
      ),
    ),
  );

  /// Matches the app UI: flat colour, a white bordered card with a solid lip.
  Widget duoFrame(Widget body) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: _minHeight),
    child: ColoredBox(
      color: _light,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _minHeight - 34),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: _duoLine, width: 2),
              boxShadow: [
                BoxShadow(color: duoShade(_light, 0.18), offset: const Offset(0, 6)),
              ],
            ),
            child: body,
          ),
        ),
      ),
    ),
  );

  /// Sticker look: cream paper, ink outlines, hard shadows, pastel accents.
  Widget popFrame(Widget body) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: _minHeight),
    child: ColoredBox(
      color: PopColors.cream,
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _DotGridPainter(PopColors.ink.withAlpha(28)),
              ),
            ),
            Positioned(
              right: -42,
              bottom: -42,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  color: PopColors.blush,
                  shape: BoxShape.circle,
                  border: Border.all(color: PopColors.ink, width: 2.5),
                ),
              ),
            ),
            body,
          ],
        ),
      ),
    ),
  );

  /// Quiet, editorial look: warm paper, serif title, colour only as accent.
  Widget cleanFrame(Widget body) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: _minHeight),
    child: ColoredBox(
      color: _cleanPaper,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 10,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: planGradient(background)),
            ),
          ),
          body,
        ],
      ),
    ),
  );
}

class _DotGridPainter extends CustomPainter {
  const _DotGridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var y = 14.0; y < size.height; y += 22) {
      for (var x = 14.0; x < size.width; x += 22) {
        canvas.drawCircle(Offset(x, y), 1.3, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Backgrounds offered for the plan image. The first is the app's blue.
const planBackgrounds = <(String, int)>[
  ('Sky', 0),
  ('Ocean', 0xFF1565C0),
  ('Forest', 0xFF2E7D32),
  ('Teal', 0xFF00796B),
  ('Grape', 0xFF6A1B9A),
  ('Rose', 0xFFC2185B),
  ('Sunset', 0xFFE65100),
  ('Slate', 0xFF455A64),
  ('Midnight', 0xFF1A237E),
  ('Charcoal', 0xFF263238),
];

/// Deep end of the default blue plan gradient (the light end is the app's
/// sky-blue accent).
const planBlueDeep = Color(0xFF1277C9);

/// Deep-to-light gradient for a plan background colour.
List<Color> planGradient(int value) {
  if (value == 0) return const [planBlueDeep, defaultAccent];
  final base = Color(value);
  final hsl = HSLColor.fromColor(base);
  final deep = hsl.withLightness((hsl.lightness * 0.62).clamp(0.0, 1.0).toDouble());
  return [deep.toColor(), base];
}

/// Drop bar for choosing the plan image background: collapsed it shows the
/// current colour, tapped it opens the row of colour dots.
class PlanBackgroundPicker extends StatefulWidget {
  const PlanBackgroundPicker({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<PlanBackgroundPicker> createState() => _PlanBackgroundPickerState();
}

class _PlanBackgroundPickerState extends State<PlanBackgroundPicker> {
  bool open = false;

  Widget dot(BuildContext context, (String, int) option, {double size = 40}) {
    final selected = option.$2 == widget.value;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: planGradient(option.$2),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: selected
              ? Theme.of(context).colorScheme.onSurface
              : Colors.transparent,
          width: 2.5,
        ),
      ),
      child: selected
          ? Icon(Icons.check_rounded, color: Colors.white, size: size / 2)
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = planBackgrounds.firstWhere(
      (option) => option.$2 == widget.value,
      orElse: () => planBackgrounds.first,
    );
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => open = !open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.palette_outlined, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Customize background',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(current.$1, style: TextStyle(color: scheme.outline)),
                  const SizedBox(width: 8),
                  dot(context, current, size: 22),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final option in planBackgrounds)
                          Tooltip(
                            message: option.$1,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => widget.onChanged(option.$2),
                              child: dot(context, option),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// Drop bar for choosing the plan image design (Classic, Duo, Pop, Clean).
/// Collapsed it shows the current design, tapped it opens a row of previews
/// drawn in the currently chosen background colour.
class PlanDesignPicker extends StatefulWidget {
  const PlanDesignPicker({
    super.key,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  /// Selected design index (see [planStyleNames]).
  final int value;

  /// Current background colour, so the previews match what will be drawn.
  final int color;
  final ValueChanged<int> onChanged;

  @override
  State<PlanDesignPicker> createState() => _PlanDesignPickerState();
}

class _PlanDesignPickerState extends State<PlanDesignPicker> {
  bool open = false;

  Widget bar(Color color, double fraction, {double height = 5}) =>
      FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: fraction,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      );

  /// Tiny stand-in for the card: header, title and list rows. It is laid out
  /// at a fixed size and scaled to fit, so it can never overflow.
  Widget miniBody({
    required Color tile,
    required Color strong,
    required Color soft,
    required Color dot,
  }) => FittedBox(
    fit: BoxFit.contain,
    alignment: Alignment.topCenter,
    child: SizedBox(
      width: 60,
      height: 76,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: tile,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(child: bar(soft, 0.7)),
              ],
            ),
            const SizedBox(height: 6),
            bar(strong, 0.85, height: 7),
            const SizedBox(height: 8),
            for (var i = 0; i < 2; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: dot,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(child: bar(soft, 0.9 - i * 0.25, height: 4)),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget thumb(int index) {
    final colors = planGradient(widget.color);
    final deep = colors.first;
    final light = colors.last;
    switch (index) {
      case 1:
        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: light,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: const Color(0xFFE5E5E5), width: 1.5),
            ),
            child: miniBody(
              tile: light,
              strong: const Color(0xFF3C3C3C),
              soft: const Color(0xFFD9D9D9),
              dot: light,
            ),
          ),
        );
      case 2:
        return Container(
          decoration: BoxDecoration(
            color: PopColors.cream,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: PopColors.ink, width: 2),
          ),
          child: miniBody(
            tile: light,
            strong: PopColors.ink,
            soft: PopColors.ink.withAlpha(90),
            dot: PopColors.sun,
          ),
        );
      case 3:
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFFFAF8F5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFDDDAD5)),
          ),
          child: Column(
            children: [
              Container(
                height: 5,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors),
                ),
              ),
              Expanded(
                child: miniBody(
                  tile: deep,
                  strong: const Color(0xFF1F1F1F),
                  soft: const Color(0xFFD6D2CC),
                  dot: deep,
                ),
              ),
            ],
          ),
        );
      default:
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: miniBody(
            tile: Colors.white,
            strong: Colors.white,
            soft: Colors.white54,
            dot: Colors.white,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = widget.value.clamp(0, planStyleNames.length - 1);
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => open = !open),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.dashboard_customize_outlined, size: 20),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Customize design',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    planStyleNames[current],
                    style: TextStyle(color: scheme.outline),
                  ),
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < planStyleNames.length; i++) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => widget.onChanged(i),
                              child: Column(
                                children: [
                                  Container(
                                    height: 104,
                                    padding: const EdgeInsets.all(3),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(15),
                                      border: Border.all(
                                        color: i == current
                                            ? scheme.onSurface
                                            : Colors.transparent,
                                        width: 2.5,
                                      ),
                                    ),
                                    child: SizedBox.expand(child: thumb(i)),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    planStyleNames[i],
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: i == current
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}
