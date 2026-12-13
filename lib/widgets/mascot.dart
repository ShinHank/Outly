import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/theme_controller.dart';
import 'duo.dart';

const _lightAsset = 'assets/mascot/outly.png';

const _darkAsset = 'assets/mascot/outly_dark.png';

const _aspect = 376 / 592;

class MascotGate extends StatelessWidget {
  const MascotGate({super.key, required this.on, this.off});
  final WidgetBuilder on;
  final WidgetBuilder? off;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeSettings>(
    valueListenable: themeController,
    builder: (context, settings, _) => settings.showMascot
        ? on(context)
        : (off?.call(context) ?? const SizedBox.shrink()),
  );
}

enum MascotMotion { still, bob, jump }

class Mascot extends StatefulWidget {
  const Mascot({
    super.key,
    this.height = 96,
    this.motion = MascotMotion.bob,
  });
  final double height;
  final MascotMotion motion;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: widget.motion == MascotMotion.jump ? 550 : 1100,
    ),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still =
        widget.motion == MascotMotion.still ||
        MediaQuery.disableAnimationsOf(context);
    if (still) {
      controller.stop();
      controller.value = 0;
    } else if (!controller.isAnimating) {
      controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final lift =
        widget.height * (widget.motion == MascotMotion.jump ? 0.2 : 0.07);
    final tilt = widget.motion == MascotMotion.bob;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: controller,
        child: Image.asset(
          dark ? _darkAsset : _lightAsset,
          height: widget.height,
          width: widget.height * _aspect,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
        ),
        builder: (context, child) {
          final t = Curves.easeInOut.transform(controller.value);
          return Transform.translate(
            offset: Offset(0, -lift * t),
            child: tilt && controller.isAnimating
                ? Transform.rotate(angle: (t - 0.5) * 0.06, child: child)
                : child,
          );
        },
      ),
    );
  }
}

enum BubbleTail { down, right }

class MascotBubble extends StatelessWidget {
  const MascotBubble(
    this.text, {
    super.key,
    this.tail = BubbleTail.down,
    this.tailInset = 28,
    this.maxWidth = 200,
  });
  final String text;
  final BubbleTail tail;

  final double tailInset;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final side = BorderSide(color: duo.border, width: 2);
    final tailBox = Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: duo.card,
          border: tail == BubbleTail.down
              ? Border(right: side, bottom: side)
              : Border(top: side, right: side),
        ),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: duo.card,
              borderRadius: BorderRadius.circular(14),
              border: Border.fromBorderSide(side),
              boxShadow: [
                BoxShadow(color: duo.border, offset: const Offset(0, 3)),
              ],
            ),
            child: Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: duoText(
                size: 13,
                weight: FontWeight.w800,
                color: duo.text,
                height: 1.25,
              ),
            ),
          ),
          if (tail == BubbleTail.down)
            Positioned(left: tailInset, bottom: -5, child: tailBox)
          else
            Positioned(
              right: -5,
              top: 0,
              bottom: 0,
              child: Center(child: tailBox),
            ),
        ],
      ),
    );
  }
}

class MascotEmptyState extends StatelessWidget {
  const MascotEmptyState({
    super.key,
    required this.says,
    required this.fallback,
  });
  final String says;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => MascotGate(
    off: (_) => fallback,
    on: (_) => SizedBox(
      width: 230,
      height: 160,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: EdgeInsets.only(right: 36),
              child: Mascot(height: 128),
            ),
          ),
          Positioned(
            left: 18,
            top: 42,
            child: MascotBubble(says, tail: BubbleTail.right, maxWidth: 100),
          ),
        ],
      ),
    ),
  );
}

class MascotPeek extends StatelessWidget {
  const MascotPeek({super.key, required this.child, required this.tip});
  final Widget child;
  final String? tip;

  static const _room = 58.0;

  static const _height = 84.0;

  @override
  Widget build(BuildContext context) {
    final text = tip;
    if (text == null) return child;
    return MascotGate(
      off: (_) => child,
      on: (_) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            top: 0,
            right: 32,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: MascotBubble(text, tail: BubbleTail.right),
                ),
                const SizedBox(width: 10),
                const Mascot(height: _height),
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.only(top: _room), child: child),
        ],
      ),
    );
  }
}

class MascotPerch extends StatelessWidget {
  const MascotPerch({super.key, required this.label});
  final Widget label;

  @override
  Widget build(BuildContext context) => MascotGate(
    off: (_) => label,
    on: (_) => Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: label),
        const Padding(
          padding: EdgeInsets.only(right: 20),
          child: Mascot(height: 64),
        ),
      ],
    ),
  );
}

class OutlySplash extends StatelessWidget {
  const OutlySplash({super.key, this.message = 'Finding your plans…'});
  final String message;

  static const _blue = Color(0xFF1CB0F6);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _blue,
    body: SizedBox.expand(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const _SplashBob(size: 280),
          const SizedBox(height: 8),
          Text(
            message,
            style: duoText(
              size: 14,
              weight: FontWeight.w700,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SplashBob extends StatefulWidget {
  const _SplashBob({required this.size});
  final double size;

  @override
  State<_SplashBob> createState() => _SplashBobState();
}

class _SplashBobState extends State<_SplashBob>
    with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
      controller.value = 0;
    } else if (!controller.isAnimating) {
      controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: controller,
      child: Image.asset(
        'assets/loading.png',
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      ),
      builder: (context, child) {
        final t = Curves.easeInOut.transform(controller.value);
        return Transform.translate(
          offset: Offset(0, -widget.size * 0.07 * t),
          child: Transform.rotate(angle: (t - 0.5) * 0.06, child: child),
        );
      },
    ),
  );
}

Future<void> showMascotCelebration(
  BuildContext context, {
  required String title,
  String? subtitle,
}) async {
  if (!themeController.value.showMascot) return;
  final shown = showDialog<void>(
    context: context,
    builder: (dialogContext) => _Celebration(title: title, subtitle: subtitle),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (context.mounted) showDuoConfetti(context);
  });
  await shown;
}

class _Celebration extends StatelessWidget {
  const _Celebration({required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    return Center(
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(36, 96, 36, 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.topCenter,
              children: [
                DuoCard(
                  sound: null,
                  padding: const EdgeInsets.fromLTRB(20, 62, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: duoText(
                          size: 24,
                          weight: FontWeight.w900,
                          color: duo.text,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle!,
                          textAlign: TextAlign.center,
                          style: duoText(
                            size: 15,
                            weight: FontWeight.w700,
                            color: duo.muted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      DuoButton(
                        label: 'Continue',
                        expand: true,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                const Positioned(
                  top: -92,
                  child: Mascot(height: 118, motion: MascotMotion.jump),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
