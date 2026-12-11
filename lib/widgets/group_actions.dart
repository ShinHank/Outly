import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';
import 'duo.dart';

/// Two big tiles at the top of a gala: Group chat and Live tracker.
/// These are the heart of an outing, so they sit above everything else.
class GroupQuickActions extends StatefulWidget {
  const GroupQuickActions({super.key, required this.galaId, required this.onOpen});
  final String galaId;

  /// 0 opens the chat, 1 opens the tracker.
  final void Function(int tab) onOpen;

  @override
  State<GroupQuickActions> createState() => _GroupQuickActionsState();
}

class _GroupQuickActionsState extends State<GroupQuickActions> {
  Stream<SharedGala?>? groupStream;

  @override
  void initState() {
    super.initState();
    if (Cloud.instance.ready && Cloud.instance.user != null) {
      groupStream = Cloud.instance.group(widget.galaId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stream = groupStream;
    if (stream == null) return _tiles(context, null, 0);
    return StreamBuilder<SharedGala?>(
      stream: stream,
      builder: (context, groupSnap) {
        final group = groupSnap.data;
        if (group == null || group.member(Cloud.instance.uid) == null) {
          return _tiles(context, null, 0);
        }
        return StreamBuilder<List<SharedLocation>>(
          stream: Cloud.instance.locations(widget.galaId),
          builder: (context, locSnap) {
            final sharing = [
              for (final l in locSnap.data ?? const <SharedLocation>[])
                if (DateTime.now().difference(l.updatedAt).inHours < 3) l,
            ].length;
            return _tiles(context, group, sharing);
          },
        );
      },
    );
  }

  Widget _tiles(BuildContext context, SharedGala? group, int sharing) {
    final chatSub = group == null
        ? 'Start a group to chat'
        : '${group.members.length} ${group.members.length == 1 ? 'person' : 'people'}';
    final trackSub = group == null
        ? 'See who is on the way'
        : (sharing == 0 ? 'Nobody sharing yet' : '$sharing sharing now');
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          Expanded(
            child: _Tile(
              icon: Icons.forum_rounded,
              title: 'Group chat',
              subtitle: chatSub,
              filled: true,
              onTap: () => widget.onOpen(0),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Tile(
              icon: Icons.my_location_rounded,
              title: 'Live tracker',
              subtitle: trackSub,
              filled: false,
              onTap: () => widget.onOpen(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.filled,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.accent;
    final duo = context.duo;
    final fg = filled ? Colors.white : accent;
    return DuoSurface(
      color: filled ? accent : duo.card,
      borderColor: filled ? accent : duo.border,
      lipColor: filled ? duoShade(accent, 0.14) : duo.border,
      radius: 20,
      depth: 4,
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: filled
                  ? Colors.white.withValues(alpha: 0.22)
                  : accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24, color: fg),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: duoText(size: 17, weight: FontWeight.w900, color: fg),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: duoText(
              size: 13,
              weight: FontWeight.w700,
              color: filled ? Colors.white.withValues(alpha: 0.88) : duo.muted,
            ),
          ),
        ],
      ),
    );
  }
}
