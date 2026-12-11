import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../services/cloud.dart';
import 'pop.dart';

/// Pending gala invitations (answer them right here). Galas other people
/// shared with you are listed in the "Shared with you" tab on the home screen.
/// Shows nothing when signed out.
class SharedSection extends StatelessWidget {
  const SharedSection({super.key});

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    if (!cloud.ready) return const SizedBox.shrink();
    return StreamBuilder<User?>(
      stream: cloud.authChanges,
      initialData: cloud.user,
      builder: (context, snap) {
        final user = snap.data;
        if (user == null) return const SizedBox.shrink();
        // Invitations sent to a friend account arrive without email
        // verification; ones sent by email still need a verified email.
        return _Invitations(key: ValueKey('${user.uid}-${user.emailVerified}'));
      },
    );
  }
}

class _Invitations extends StatefulWidget {
  const _Invitations({super.key});
  @override
  State<_Invitations> createState() => _InvitationsState();
}

class _InvitationsState extends State<_Invitations> {
  // Created once so rebuilds do not re-subscribe to Firestore.
  late final Stream<List<GroupInvite>> invites = Cloud.instance.myInvites();

  /// [rsvp] is going, deciding or pass.
  Future<void> answer(GroupInvite invite, String rsvp) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (rsvp == 'pass') {
        await Cloud.instance.declineInvite(invite);
        messenger.showSnackBar(
          SnackBar(content: Text('You passed on "${invite.galaName}".')),
        );
      } else {
        await Cloud.instance.acceptInvite(invite, rsvp: rsvp);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              rsvp == 'going'
                  ? 'You are going to "${invite.galaName}". Find it in the Shared with you tab.'
                  : 'Marked as deciding for "${invite.galaName}". You can change it any time.',
            ),
          ),
        );
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<GroupInvite>>(
    stream: invites,
    builder: (context, snap) {
      final list = snap.data ?? const <GroupInvite>[];
      if (list.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Invitations',
                  style: popDisplay(
                    size: 24,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: 8),
                Transform.rotate(
                  angle: -0.2,
                  child: const Icon(
                    Icons.mail_rounded,
                    color: PopColors.sun,
                    size: 24,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (final invite in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: PopBox(
                  color: PopColors.lilac,
                  radius: 26,
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          invite.galaName,
                          style: popDisplay(size: 20, height: 1.1),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${invite.invitedByName.isEmpty ? 'Someone' : invite.invitedByName} '
                          'invited you · ${roleLabels[invite.role] ?? invite.role}',
                          style: popBody(size: 13.5),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            PopButton(
                              label: "I'm going",
                              icon: Icons.check_rounded,
                              dense: true,
                              onPressed: () => answer(invite, 'going'),
                            ),
                            PopButton(
                              label: 'Deciding',
                              color: Colors.white,
                              dense: true,
                              onPressed: () => answer(invite, 'deciding'),
                            ),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => answer(invite, 'pass'),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                child: Text(
                                  'Pass',
                                  style: popDisplay(
                                    size: 15,
                                    color: PopColors.ink,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
