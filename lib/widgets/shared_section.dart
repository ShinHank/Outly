import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../services/sfx.dart';
import 'duo.dart';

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
    Sfx.instance.play(switch (rsvp) {
      'going' => Sound.success,
      'pass' => Sound.remove,
      _ => Sound.select,
    });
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
      messenger.showSnackBar(
        SnackBar(content: Text(Cloud.friendlyAuthError(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<GroupInvite>>(
    stream: invites,
    builder: (context, snap) {
      final list = snap.data ?? const <GroupInvite>[];
      if (list.isEmpty) return const SizedBox.shrink();
      final duo = context.duo;
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'INVITATIONS',
                  style: duoText(
                    size: 13,
                    weight: FontWeight.w900,
                    color: duo.muted,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Duo.orange,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${list.length}',
                    style: duoText(
                      size: 12,
                      weight: FontWeight.w900,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < list.length; i++)
              DuoEntrance(
                key: ValueKey('invite-${list[i].id}'),
                delay: Duration(milliseconds: 60 * i),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: DuoCard(
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const DuoIconBadge(
                                icon: Icons.mail_rounded,
                                color: Duo.purpleDeep,
                                size: 38,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      list[i].galaName,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: duoText(
                                        size: 18,
                                        weight: FontWeight.w900,
                                        color: duo.text,
                                        height: 1.15,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${list[i].invitedByName.isEmpty ? 'Someone' : list[i].invitedByName} '
                                      'invited you · ${roleLabels[list[i].role] ?? list[i].role}',
                                      style: duoText(
                                        size: 13.5,
                                        weight: FontWeight.w700,
                                        color: duo.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: DuoButton(
                                  label: "I'm going",
                                  icon: Icons.check_rounded,
                                  dense: true,
                                  expand: true,
                                  sound: null,
                                  onPressed: () => answer(list[i], 'going'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 4,
                                child: DuoButton(
                                  label: 'Deciding',
                                  kind: DuoButtonKind.secondary,
                                  dense: true,
                                  expand: true,
                                  sound: null,
                                  onPressed: () => answer(list[i], 'deciding'),
                                ),
                              ),
                              const SizedBox(width: 4),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => answer(list[i], 'pass'),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    'PASS',
                                    style: duoText(
                                      size: 13.5,
                                      weight: FontWeight.w900,
                                      color: Duo.red,
                                      letterSpacing: 0.8,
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
              ),
          ],
        ),
      );
    },
  );
}
