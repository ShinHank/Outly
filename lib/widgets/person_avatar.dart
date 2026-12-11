import 'package:flutter/material.dart';

import '../services/avatar_directory.dart';
import 'auth_form.dart';

/// A person's round avatar: their profile picture or colour when it is known
/// (you, or a friend on Outly), otherwise their initial on [tone].
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    this.uid = '',
    this.me = false,
    this.radius = 20,
    required this.tone,
  });
  final String name;
  final String uid;
  final bool me;
  final double radius;

  /// Colour used for the initial when no picture or colour is known.
  final Color tone;

  @override
  Widget build(BuildContext context) {
    if (me) return MeAvatar(radius: radius);
    final directory = AvatarDirectory.instance..start();
    return ListenableBuilder(
      listenable: directory,
      builder: (context, _) {
        final value = directory.friend(uid);
        if (value != null) {
          return Avatar(name: name, colorValue: value, radius: radius);
        }
        return CircleAvatar(
          radius: radius,
          backgroundColor: tone.withValues(alpha: 0.2),
          child: Text(
            name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
            style: TextStyle(
              color: Color.alphaBlend(Colors.black.withValues(alpha: 0.18), tone),
              fontWeight: FontWeight.w900,
              fontSize: radius * 0.85,
            ),
          ),
        );
      },
    );
  }
}
