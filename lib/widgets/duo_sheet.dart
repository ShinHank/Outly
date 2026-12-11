import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'duo.dart';
import 'duo_scope.dart';

class DuoSheetAction<T> {
  const DuoSheetAction({
    required this.icon,
    required this.label,
    required this.value,
    this.subtitle,
    this.color,
    this.danger = false,
  });
  final IconData icon;
  final String label;
  final T value;
  final String? subtitle;
  final Color? color;
  final bool danger;
}

Future<T?> showDuoActionSheet<T>(
  BuildContext context, {
  required String title,
  required List<DuoSheetAction<T>> actions,
}) => showModalBottomSheet<T>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheetContext) => DuoScope(
    child: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: duoText(
                  size: 21,
                  weight: FontWeight.w900,
                  color: sheetContext.duo.text,
                ),
              ),
            ),
            for (final action in actions)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ActionRow<T>(
                  action: action,
                  onTap: () => Navigator.pop(sheetContext, action.value),
                ),
              ),
          ],
        ),
      ),
    ),
  ),
);

class _ActionRow<T> extends StatelessWidget {
  const _ActionRow({required this.action, required this.onTap});
  final DuoSheetAction<T> action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final color = action.danger ? Duo.red : (action.color ?? context.accent);
    return DuoCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          DuoIconBadge(icon: action.icon, color: color, size: 42),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  action.label,
                  style: duoText(
                    size: 16.5,
                    weight: FontWeight.w800,
                    color: action.danger ? Duo.red : duo.text,
                  ),
                ),
                if (action.subtitle != null)
                  Text(
                    action.subtitle!,
                    style: duoText(
                      size: 13,
                      weight: FontWeight.w600,
                      color: duo.muted,
                    ),
                  ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: duo.muted),
        ],
      ),
    );
  }
}
