import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/sfx.dart';
import '../theme/app_theme.dart';

/// Clean, flat "game" palette. Every colour has a darker twin that is used for
/// the solid lip under buttons and cards.
class Duo {
  static const green = Color(0xFF58CC02);
  static const greenDeep = Color(0xFF58A700);
  static const blue = Color(0xFF1CB0F6);
  static const blueDeep = Color(0xFF1899D6);
  static const orange = Color(0xFFFF9600);
  static const orangeDeep = Color(0xFFD97E00);
  static const purple = Color(0xFFCE82FF);
  static const purpleDeep = Color(0xFFA568CC);
  static const red = Color(0xFFFF4B4B);
  static const yellow = Color(0xFFFFC800);

  /// Colours gala thumbnails cycle through.
  static const tones = [green, blue, orange, purple, yellow];
}

/// A darker shade of [color], used for lips and pressed states.
Color duoShade(Color color, [double amount = 0.13]) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withLightness((hsl.lightness - amount).clamp(0.0, 1.0).toDouble())
      .toColor();
}

/// Rounded, friendly text. Heavy weights for titles, caps for labels.
TextStyle duoText({
  double size = 15,
  FontWeight weight = FontWeight.w700,
  Color? color,
  double? height,
  double? letterSpacing,
}) => GoogleFonts.nunito(
  fontSize: size,
  fontWeight: weight,
  color: color,
  height: height,
  letterSpacing: letterSpacing,
);

/// Surface colours that follow light and dark mode.
class DuoTheme {
  const DuoTheme({
    required this.dark,
    required this.bg,
    required this.card,
    required this.border,
    required this.text,
    required this.muted,
  });
  final bool dark;
  final Color bg;
  final Color card;
  final Color border;
  final Color text;
  final Color muted;
}

extension DuoContext on BuildContext {
  DuoTheme get duo {
    final theme = Theme.of(this);
    if (theme.brightness == Brightness.light) {
      return const DuoTheme(
        dark: false,
        bg: Colors.white,
        card: Colors.white,
        border: Color(0xFFE5E5E5),
        text: Color(0xFF3C3C3C),
        muted: Color(0xFF9A9A9A),
      );
    }
    final bg = theme.scaffoldBackgroundColor;
    return DuoTheme(
      dark: true,
      bg: bg,
      card: Color.alphaBlend(Colors.white.withValues(alpha: 0.06), bg),
      border: Color.alphaBlend(Colors.white.withValues(alpha: 0.16), bg),
      text: const Color(0xFFE8EEF1),
      muted: const Color(0xFF8FA1AA),
    );
  }
}

/// The base of every tappable thing: a flat block with a thin border and a
/// solid lip under it. Pressing pushes it down onto its lip, plays a sound
/// and a tiny haptic tick.
class DuoSurface extends StatefulWidget {
  const DuoSurface({
    super.key,
    required this.child,
    this.color,
    this.borderColor,
    this.lipColor,
    this.radius = 16,
    this.depth = 4,
    this.borderWidth = 2,
    this.padding,
    this.onTap,
    this.sound = Sound.tap,
  });

  final Widget child;
  final Color? color;
  final Color? borderColor;
  final Color? lipColor;
  final double radius;
  final double depth;
  final double borderWidth;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;

  /// Sound to play on tap. Null for silent.
  final Sound? sound;

  @override
  State<DuoSurface> createState() => _DuoSurfaceState();
}

class _DuoSurfaceState extends State<DuoSurface> {
  bool down = false;

  void _set(bool value) {
    if (widget.onTap != null && down != value) setState(() => down = value);
  }

  void _tap() {
    HapticFeedback.lightImpact();
    final sound = widget.sound;
    if (sound != null) Sfx.instance.play(sound);
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final fill = widget.color ?? duo.card;
    final border = widget.borderColor ?? duo.border;
    final lip = widget.lipColor ?? border;
    final d = widget.depth;
    final pressed = down && widget.onTap != null;

    final content = widget.padding == null
        ? widget.child
        : Padding(padding: widget.padding!, child: widget.child);

    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      transform: Matrix4.translationValues(0, pressed ? d : 0, 0),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: border, width: widget.borderWidth),
        boxShadow: [BoxShadow(color: lip, offset: Offset(0, pressed ? 0 : d))],
      ),
      child: content,
    );
    final spaced = Padding(
      padding: EdgeInsets.only(bottom: d),
      child: box,
    );
    if (widget.onTap == null) return spaced;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: _tap,
      child: spaced,
    );
  }
}

/// Plain bordered card (tappable when [onTap] is given).
class DuoCard extends StatelessWidget {
  const DuoCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
    this.sound = Sound.tap,
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Sound? sound;

  @override
  Widget build(BuildContext context) => DuoSurface(
    radius: radius,
    depth: 4,
    padding: padding,
    onTap: onTap,
    sound: sound,
    child: child,
  );
}

enum DuoButtonKind { primary, secondary, onColor, ghost, danger }

/// Big uppercase button like "START LESSON".
class DuoButton extends StatelessWidget {
  const DuoButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.kind = DuoButtonKind.primary,
    this.dense = false,
    this.expand = false,
    this.sound = Sound.tap,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData? icon;
  final DuoButtonKind kind;
  final bool dense;
  final bool expand;
  final Sound? sound;

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final accent = context.accent;
    final Color fill;
    final Color edge;
    final Color lip;
    final Color fg;
    switch (kind) {
      case DuoButtonKind.primary:
        fill = accent;
        edge = accent;
        lip = duoShade(accent, 0.14);
        fg = Colors.white;
      case DuoButtonKind.secondary:
        fill = duo.card;
        edge = duo.border;
        lip = duo.border;
        fg = context.brandColor;
      case DuoButtonKind.onColor:
        fill = Colors.white;
        edge = Colors.white;
        lip = const Color(0xFFD4D4D4);
        fg = accent;
      case DuoButtonKind.danger:
        fill = duo.card;
        edge = duo.border;
        lip = duo.border;
        fg = Duo.red;
      case DuoButtonKind.ghost:
        fill = Color.alphaBlend(Colors.white.withValues(alpha: 0.22), accent);
        edge = fill;
        lip = duoShade(accent, 0.2);
        fg = Colors.white;
    }

    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: dense ? 18 : 22, color: fg),
          SizedBox(width: dense ? 6 : 8),
        ],
        Text(
          label.toUpperCase(),
          maxLines: 1,
          style: duoText(
            size: dense ? 13.5 : 15.5,
            weight: FontWeight.w900,
            color: fg,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );

    return DuoSurface(
      color: fill,
      borderColor: edge,
      lipColor: lip,
      radius: dense ? 14 : 16,
      depth: dense ? 3 : 4,
      sound: sound,
      onTap: onPressed,
      // Buttons that share a row get less side padding so the label keeps
      // its full size instead of being scaled down to fit.
      padding: EdgeInsets.symmetric(
        horizontal: expand ? 10 : (dense ? 14 : 22),
        vertical: dense ? 10 : 14,
      ),
      child: expand
          ? SizedBox(
              width: double.infinity,
              child: Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: row),
              ),
            )
          : row,
    );
  }
}

/// Selectable option (tabs, filters). The chosen one gets the tinted fill and
/// coloured border, and animates between states.
class DuoChoice extends StatelessWidget {
  const DuoChoice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count = 0,
    this.dense = false,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int count;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final accent = context.brandColor;
    final tint = Color.alphaBlend(
      accent.withValues(alpha: duo.dark ? 0.2 : 0.12),
      duo.card,
    );
    final edge = Color.alphaBlend(accent.withValues(alpha: 0.6), duo.card);
    final text = Text(
      label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.fade,
      textAlign: TextAlign.center,
      style: duoText(
        size: dense ? 14.5 : 15.5,
        weight: FontWeight.w800,
        color: selected ? accent : duo.muted,
      ),
    );
    return DuoSurface(
      color: selected ? tint : duo.card,
      borderColor: selected ? edge : duo.border,
      lipColor: selected ? edge : duo.border,
      radius: dense ? 14 : 16,
      depth: dense ? 3 : 4,
      sound: Sound.select,
      onTap: onTap,
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 16 : 12,
        vertical: dense ? 8 : 12,
      ),
      child: Row(
        mainAxisSize: dense ? MainAxisSize.min : MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Shrinks a long label to fit instead of cutting it off.
          dense
              ? Flexible(child: text)
              : Flexible(
                  child: FittedBox(fit: BoxFit.scaleDown, child: text),
                ),
          if (count > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: Duo.orange,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: duoText(
                  size: 12,
                  weight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Small tinted pill with bold caps, e.g. UPCOMING.
class DuoTag extends StatelessWidget {
  const DuoTag(this.text, {super.key, required this.color, this.icon});
  final String text;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          text.toUpperCase(),
          style: duoText(
            size: 11.5,
            weight: FontWeight.w900,
            color: color,
            letterSpacing: 0.7,
          ),
        ),
      ],
    ),
  );
}

/// Round icon in a soft circle, used for stats and empty states.
class DuoIconBadge extends StatelessWidget {
  const DuoIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 44,
  });
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      shape: BoxShape.circle,
    ),
    child: Icon(icon, color: color, size: size * 0.55),
  );
}

/// Bare icon button for the top bar. Shrinks a little under the finger.
class DuoIconButton extends StatefulWidget {
  const DuoIconButton({
    super.key,
    required this.icon,
    required this.color,
    required this.onTap,
    this.tooltip,
  });
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final String? tooltip;

  @override
  State<DuoIconButton> createState() => _DuoIconButtonState();
}

class _DuoIconButtonState extends State<DuoIconButton> {
  bool down = false;

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => down = true),
      onTapUp: (_) => setState(() => down = false),
      onTapCancel: () => setState(() => down = false),
      onTap: () {
        HapticFeedback.selectionClick();
        Sfx.instance.play(Sound.tap);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: down ? 0.82 : 1,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(widget.icon, color: widget.color, size: 27),
        ),
      ),
    );
    return widget.tooltip == null
        ? button
        : Tooltip(message: widget.tooltip!, child: button);
  }
}

/// Number that counts up from zero (and between values when it changes).
class DuoCountUp extends StatelessWidget {
  const DuoCountUp({super.key, required this.value, required this.style});
  final int value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween<double>(begin: 0, end: value.toDouble()),
    duration: const Duration(milliseconds: 800),
    curve: Curves.easeOutCubic,
    builder: (context, v, _) => Text('${v.round()}', style: style),
  );
}

/// Slides up, overshoots a little and fades in. Use [delay] to stagger a list.
class DuoEntrance extends StatefulWidget {
  const DuoEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.dy = 28,
  });
  final Widget child;
  final Duration delay;
  final double dy;

  @override
  State<DuoEntrance> createState() => _DuoEntranceState();
}

class _DuoEntranceState extends State<DuoEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  Timer? timer;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      controller.forward();
    } else {
      timer = Timer(widget.delay, () {
        if (mounted) controller.forward();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      timer?.cancel();
      controller.value = 1;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: widget.child,
    builder: (context, child) {
      final slide = Curves.easeOutBack.transform(controller.value);
      final fade = Curves.easeOut.transform(
        (controller.value * 1.8).clamp(0.0, 1.0).toDouble(),
      );
      return Opacity(
        opacity: fade,
        child: Transform.translate(
          offset: Offset(0, (1 - slide) * widget.dy),
          child: child,
        ),
      );
    },
  );
}

/// Gentle up and down float for illustrations.
class DuoBob extends StatefulWidget {
  const DuoBob({super.key, required this.child, this.amplitude = 7});
  final Widget child;
  final double amplitude;

  @override
  State<DuoBob> createState() => _DuoBobState();
}

class _DuoBobState extends State<DuoBob> with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..repeat(reverse: true);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    child: widget.child,
    builder: (context, child) => Transform.translate(
      offset: Offset(
        0,
        -widget.amplitude * Curves.easeInOut.transform(controller.value),
      ),
      child: child,
    ),
  );
}

/// One bottom tab. Icons keep their own colour; the chosen one sits in a
/// tinted, outlined square and boings when selected.
class DuoNavItem {
  const DuoNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.color,
    this.wrap,
    this.customIcon,
  });
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final Color color;

  /// Optional wrapper around the icon (for example a notification badge).
  final Widget Function(Widget icon)? wrap;

  /// Replaces the icon entirely (for example with a profile picture). It is
  /// told whether the tab is selected.
  final Widget Function(bool selected)? customIcon;
}

class DuoNavBar extends StatelessWidget {
  const DuoNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });
  final List<DuoNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    return Container(
      decoration: BoxDecoration(
        color: duo.bg,
        border: Border(top: BorderSide(color: duo.border, width: 2)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: _DuoNavTab(
                    item: items[i],
                    selected: i == selectedIndex,
                    onTap: () {
                      if (i != selectedIndex) {
                        HapticFeedback.selectionClick();
                        Sfx.instance.play(Sound.select);
                      }
                      onSelected(i);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DuoNavTab extends StatefulWidget {
  const _DuoNavTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final DuoNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_DuoNavTab> createState() => _DuoNavTabState();
}

class _DuoNavTabState extends State<_DuoNavTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );

  @override
  void didUpdateWidget(covariant _DuoNavTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) bounce.forward(from: 0.0001);
  }

  @override
  void dispose() {
    bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final item = widget.item;
    final tint = Color.alphaBlend(
      item.color.withValues(alpha: duo.dark ? 0.24 : 0.14),
      duo.bg,
    );
    final edge = Color.alphaBlend(item.color.withValues(alpha: 0.6), duo.bg);
    Widget icon = Icon(
      widget.selected ? item.selectedIcon : item.icon,
      color: item.color,
      size: 28,
    );
    if (item.customIcon != null) icon = item.customIcon!(widget.selected);
    if (item.wrap != null) icon = item.wrap!(icon);

    return Semantics(
      button: true,
      selected: widget.selected,
      label: item.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 62,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.selected ? tint : Colors.transparent,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: widget.selected ? edge : Colors.transparent,
                width: 2,
              ),
            ),
            child: AnimatedBuilder(
              animation: bounce,
              child: icon,
              builder: (context, child) {
                final scale = bounce.value == 0
                    ? 1.0
                    : 0.7 + 0.3 * Curves.elasticOut.transform(bounce.value);
                return Transform.scale(scale: scale, child: child);
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Confetti burst over the whole screen. Fire and forget.
void showDuoConfetti(BuildContext context) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null || MediaQuery.disableAnimationsOf(context)) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(child: _ConfettiBurst(onDone: entry.remove)),
  );
  overlay.insert(entry);
}

class _Piece {
  _Piece(this.angle, this.speed, this.size, this.spin, this.color, this.round);
  final double angle;
  final double speed;
  final double size;
  final double spin;
  final Color color;
  final bool round;
}

class _ConfettiBurst extends StatefulWidget {
  const _ConfettiBurst({required this.onDone});
  final VoidCallback onDone;

  @override
  State<_ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<_ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  late final List<_Piece> pieces = () {
    final random = math.Random();
    return List.generate(54, (_) {
      return _Piece(
        -math.pi * (0.1 + 0.8 * random.nextDouble()),
        380 + 520 * random.nextDouble(),
        7 + 7 * random.nextDouble(),
        (random.nextDouble() - 0.5) * 14,
        Duo.tones[random.nextInt(Duo.tones.length)],
        random.nextBool(),
      );
    });
  }();

  @override
  void initState() {
    super.initState();
    controller.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: CustomPaint(painter: _ConfettiPainter(controller, pieces)),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.progress, this.pieces) : super(repaint: progress);
  final Animation<double> progress;
  final List<_Piece> pieces;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final secs = t * 1.8;
    final origin = Offset(size.width / 2, size.height * 0.68);
    final opacity = t < 0.7 ? 1.0 : (1 - (t - 0.7) / 0.3).clamp(0.0, 1.0);
    for (final p in pieces) {
      final pos =
          origin +
          Offset(
            math.cos(p.angle) * p.speed * secs,
            math.sin(p.angle) * p.speed * secs + 0.5 * 1000 * secs * secs,
          );
      final paint = Paint()..color = p.color.withValues(alpha: opacity);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * secs);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: p.size,
              height: p.size * 0.55,
            ),
            const Radius.circular(2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => false;
}

/// Text style for what the person types into a field.
TextStyle duoFieldStyle(BuildContext context) =>
    duoText(size: 16, weight: FontWeight.w700, color: context.duo.text);

/// Soft grey field with a thick border that turns accent coloured on focus.
InputDecoration duoInput(
  BuildContext context, {
  required String label,
  Widget? suffixIcon,
  String? errorText,
}) {
  final duo = context.duo;
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: color, width: 2),
  );
  return InputDecoration(
    labelText: label,
    errorText: errorText,
    suffixIcon: suffixIcon,
    labelStyle: duoText(size: 15, weight: FontWeight.w700, color: duo.muted),
    floatingLabelStyle: duoText(
      size: 15,
      weight: FontWeight.w800,
      color: context.brandColor,
    ),
    filled: true,
    fillColor: duo.dark ? duo.card : const Color(0xFFF7F7F7),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: border(duo.border),
    enabledBorder: border(duo.border),
    focusedBorder: border(context.brandColor),
    errorBorder: border(Duo.red),
    focusedErrorBorder: border(Duo.red),
  );
}
