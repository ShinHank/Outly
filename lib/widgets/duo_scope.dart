import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'duo.dart';

/// Gives plain Material widgets inside [child] the Duo look.
class DuoScope extends StatelessWidget {
  const DuoScope({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final duo = context.duo;
    RoundedRectangleBorder shape(double radius) => RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: duo.border, width: 2),
    );
    return Theme(
      data: base.copyWith(
        textTheme: GoogleFonts.nunitoTextTheme(base.textTheme),
        cardTheme: base.cardTheme.copyWith(shape: shape(20)),
        floatingActionButtonTheme: base.floatingActionButtonTheme.copyWith(
          backgroundColor: duo.card,
          foregroundColor: Duo.blue,
          elevation: 0,
          shape: shape(14),
        ),
        switchTheme: SwitchThemeData(
          thumbColor: const WidgetStatePropertyAll(Colors.white),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Duo.green : duo.border,
          ),
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      ),
      child: DefaultTextStyle.merge(
        style: GoogleFonts.nunito(),
        child: child,
      ),
    );
  }
}
