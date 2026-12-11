import 'package:flutter/material.dart';

import '../services/cloud.dart';
import '../services/location_sharing.dart';
import '../services/sfx.dart';

/// Lets someone who was invited into a shared gala leave it.
///
/// Asks for confirmation, stops their live location sharing, then removes
/// them from the gala's members. The gala disappears from their list on its
/// own (the shared-galas stream updates) and they can be invited again later.
///
/// Returns true if the user left.
Future<bool> leaveGala(
  BuildContext context, {
  required String galaId,
  required String name,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Leave ${name.isEmpty ? 'this gala' : name}?'),
      content: const Text(
        'It will disappear from your list, and you will lose access to its '
        'chat and live locations. You can be invited again.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Leave'),
        ),
      ],
    ),
  );
  if (ok != true) return false;

  final me = Cloud.instance.uid;
  if (me == null) return false;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await LocationSharing.instance.stop(galaId);
    await Cloud.instance.removeMember(galaId, me);
    Sfx.instance.play(Sound.remove);
    messenger?.showSnackBar(
      SnackBar(content: Text('You left ${name.isEmpty ? 'the gala' : name}')),
    );
    return true;
  } catch (e) {
    messenger?.showSnackBar(
      SnackBar(content: Text(Cloud.friendlyAuthError(e))),
    );
    return false;
  }
}
