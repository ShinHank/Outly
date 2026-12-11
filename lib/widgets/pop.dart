import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_theme.dart';

/// Playful palette for the "pop" look: flat sticker colours with a dark ink
/// outline. The brand accent (chosen in the theme sheet) is still used for
/// the big hero surfaces, these are the supporting colours.
class PopColors {
  static const ink = Color(0xFF1D1B16);
  static const cream = Color(0xFFFFF6E5);
  static const sun = Color(0xFFFFCB3D);
  static const mint = Color(0xFFB7EBC6);
  static const blush = Color(0xFFFFB8A3);
  static const sky = Color(0xFFA9D8FF);
  static const lilac = Color(0xFFD7C4FF);

  /// Colours gala cards cycle through.
  static const cardTones = [mint, sun, blush, sky, lilac];
}

/// Rounded, chunky display font for headings and numbers.
TextStyle popDisplay({
  double size = 16,
  Color? color,
  double? height,
  double? letterSpacing,
}) => GoogleFonts.fredoka(
  fontSize: size,
  fontWeight: FontWeight.w700,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// Friendly rounded body font.
TextStyle popBody({
  double size = 14,
  Color? color,
  FontWeight weight = FontWeight.w700,
  double? height,
}) => GoogleFonts.nunito(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
);

Color _darken(Color color, double amount) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withLightness((hsl.lightness - amount).clamp(0.0, 1.0).toDouble())
      .toColor();
}

/// Surface colours that depend on light or dark mode.
class PopTheme {
  const PopTheme({
    required this.dark,
    required this.bg,
    required this.surface,
    required this.line,
  });
  final bool dark;

  /// Page background (warm cream in light mode).
  final Color bg;

  /// Neutral card colour.
  final Color surface;

  /// Outline for neutral (uncoloured) surfaces.
  final Color line;
}

extension PopContext on BuildContext {
  PopTheme get pop {
    final theme = Theme.of(this);
    final dark = theme.brightness == Brightness.dark;
    return PopTheme(
      dark: dark,
      bg: dark ? theme.scaffoldBackgroundColor : PopColors.cream,
      surface: dark ? theme.colorScheme.surface : Colors.white,
      line: dark ? theme.colorScheme.onSurface.withAlpha(90) : PopColors.ink,
    );
  }
}

/// The building block of the look: a flat colour block with a dark outline
/// and a hard "lip" underneath. When it has an [onTap] it presses down like a
/// physical button.
class PopBox extends StatefulWidget {
  const PopBox({
    super.key,
    required this.child,
    this.color,
    this.foreground,
    this.onTap,
    this.radius = 24,
    this.depth = 5,
    this.border = 2.5,
    this.padding,
  });

  final Widget child;

  /// Fill colour. Defaults to the neutral surface.
  final Color? color;

  /// Text and icon colour. Defaults to ink on coloured fills.
  final Color? foreground;
  final VoidCallback? onTap;
  final double radius;

  /// Height of the lip under the box.
  final double depth;
  final double border;
  final EdgeInsetsGeometry? padding;

  @override
  State<PopBox> createState() => _PopBoxState();
}

class _PopBoxState extends State<PopBox> {
  bool down = false;

  void _set(bool value) {
    if (widget.onTap != null && down != value) setState(() => down = value);
  }

  @override
  Widget build(BuildContext context) {
    final pop = context.pop;
    final fill = widget.color ?? pop.surface;
    final fg = widget.foreground ?? (widget.color != null ? PopColors.ink : null);
    final outline = widget.color != null ? PopColors.ink : pop.line;
    final lip = widget.color == null
        ? (pop.dark ? Colors.black : PopColors.ink)
        : (pop.dark ? _darken(fill, 0.3) : PopColors.ink);
    final d = widget.depth;
    final pressed = down && widget.onTap != null;

    Widget content = widget.padding == null
        ? widget.child
        : Padding(padding: widget.padding!, child: widget.child);
    if (fg != null) {
      content = DefaultTextStyle.merge(
        style: TextStyle(color: fg),
        child: IconTheme.merge(data: IconThemeData(color: fg), child: content),
      );
    }

    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 70),
      curve: Curves.easeOut,
      margin: EdgeInsets.only(top: pressed ? d : 0, bottom: pressed ? 0 : d),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: outline, width: widget.border),
        boxShadow: [
          BoxShadow(color: lip, offset: Offset(0, pressed ? 0 : d)),
        ],
      ),
      child: content,
    );

    if (widget.onTap == null) return box;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: box,
    );
  }
}

/// Chunky button. Defaults to sunny yellow with ink text.
class PopButton extends StatelessWidget {
  const PopButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.dense = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final Color? color;
  final bool dense;

  /// Fill the available width (the label shrinks to fit if it must).
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: dense ? 18 : 22),
          SizedBox(width: dense ? 6 : 8),
        ],
        Text(label, maxLines: 1, style: popDisplay(size: dense ? 15 : 17)),
      ],
    );
    return PopBox(
      color: color ?? PopColors.sun,
      radius: 16,
      depth: dense ? 3 : 4,
      border: 2.2,
      onTap: onPressed,
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 14 : 20,
        vertical: dense ? 9 : 12,
      ),
      child: expand
          ? Center(child: FittedBox(fit: BoxFit.scaleDown, child: row))
          : row,
    );
  }
}

/// Square icon button for the app bar.
class PopIconButton extends StatelessWidget {
  const PopIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.color,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final button = PopBox(
      color: color,
      radius: 15,
      depth: 3,
      border: 2.2,
      onTap: onTap,
      child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 23)),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// Small white label with an outline, readable on any card colour.
class PopSticker extends StatelessWidget {
  const PopSticker(this.text, {super.key, this.icon, this.dot});
  final String text;
  final IconData? icon;

  /// Optional coloured dot before the text (used for status).
  final Color? dot;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: PopColors.ink, width: 2),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot != null) ...[
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: dot,
              shape: BoxShape.circle,
              border: Border.all(color: PopColors.ink, width: 1.5),
            ),
          ),
          const SizedBox(width: 6),
        ],
        if (icon != null) ...[
          Icon(icon, size: 14, color: PopColors.ink),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: popBody(size: 12, color: PopColors.ink, weight: FontWeight.w900),
        ),
      ],
    ),
  );
}

/// Bottom navigation with a chunky highlighted tab.
class PopNavItem {
  const PopNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
  final Widget icon;
  final Widget selectedIcon;
  final String label;
}

class PopNavBar extends StatelessWidget {
  const PopNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<PopNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final pop = context.pop;
    return Container(
      decoration: BoxDecoration(
        color: pop.surface,
        border: Border(top: BorderSide(color: pop.line, width: 2.5)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _NavTab(
                    item: items[i],
                    selected: i == selectedIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final PopNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pop = context.pop;
    final scheme = Theme.of(context).colorScheme;
    final iconColor = selected ? PopColors.ink : scheme.onSurfaceVariant;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedScale(
            scale: selected ? 1.06 : 1,
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutBack,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 62,
              height: 38,
              decoration: BoxDecoration(
                color: selected ? PopColors.sun : Colors.transparent,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: selected ? PopColors.ink : Colors.transparent,
                  width: 2.2,
                ),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: pop.dark
                              ? _darken(PopColors.sun, 0.3)
                              : PopColors.ink,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : null,
              ),
              child: IconTheme.merge(
                data: IconThemeData(color: iconColor, size: 25),
                child: Center(child: selected ? item.selectedIcon : item.icon),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.label,
            style: popDisplay(
              size: 12.5,
              color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

/// Outly's little compass buddy. Bobs gently so the screen feels alive.
class OutyMascot extends StatefulWidget {
  const OutyMascot({super.key, this.size = 96, this.color = PopColors.sun});
  final double size;
  final Color color;

  @override
  State<OutyMascot> createState() => _OutyMascotState();
}

class _OutyMascotState extends State<OutyMascot>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, child) {
      final t = Curves.easeInOut.transform(controller.value);
      return Transform.translate(
        offset: Offset(0, -6 * t),
        child: Transform.rotate(angle: (t - 0.5) * 0.12, child: child),
      );
    },
    child: SizedBox(
      width: widget.size,
      height: widget.size,
      child: CustomPaint(painter: _MascotPainter(widget.color)),
    ),
  );
}

class _MascotPainter extends CustomPainter {
  _MascotPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = PopColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.045
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final center = Offset(w / 2, h * 0.58);
    final r = w * 0.38;

    // Antenna with a red tip (drawn first so it tucks behind the body).
    final tip = Offset(w / 2 + w * 0.05, h * 0.11);
    canvas.drawLine(Offset(w / 2, center.dy - r), tip, stroke);
    canvas.drawCircle(tip, w * 0.06, Paint()..color = const Color(0xFFFF5A5F));
    canvas.drawCircle(tip, w * 0.06, stroke);

    // Body.
    canvas.drawCircle(center, r, Paint()..color = color);
    canvas.drawCircle(center, r, stroke);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r * 0.76),
      math.pi * 1.08,
      math.pi * 0.32,
      false,
      Paint()
        ..color = Colors.white.withAlpha(170)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.04
        ..strokeCap = StrokeCap.round,
    );

    // Eyes, cheeks.
    for (final side in [-1.0, 1.0]) {
      final eye = Offset(center.dx + side * r * 0.38, center.dy - r * 0.06);
      canvas.drawOval(
        Rect.fromCenter(center: eye, width: w * 0.11, height: w * 0.15),
        Paint()..color = PopColors.ink,
      );
      canvas.drawCircle(
        eye.translate(-w * 0.015, -w * 0.03),
        w * 0.022,
        Paint()..color = Colors.white,
      );
      canvas.drawCircle(
        Offset(center.dx + side * r * 0.66, center.dy + r * 0.3),
        w * 0.05,
        Paint()..color = const Color(0xFFFF8FA3).withAlpha(190),
      );
    }

    // Open smile.
    final smile = Path()
      ..moveTo(center.dx - r * 0.24, center.dy + r * 0.2)
      ..quadraticBezierTo(
        center.dx,
        center.dy + r * 0.62,
        center.dx + r * 0.24,
        center.dy + r * 0.2,
      )
      ..close();
    canvas.drawPath(smile, Paint()..color = const Color(0xFF8B2E2E));
    canvas.drawPath(smile, stroke);
  }

  @override
  bool shouldRepaint(covariant _MascotPainter old) => old.color != color;
}
