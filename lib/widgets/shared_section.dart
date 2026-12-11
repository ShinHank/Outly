import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/conflicts.dart';
import '../core/format.dart';
import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../services/sfx.dart';
import 'duo.dart';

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
  late final Stream<List<GroupInvite>> invites = Cloud.instance.myInvites();

  List<ScheduleEntry> clashesFor(GroupInvite invite, List<ScheduleEntry> book) {
    final start = invite.galaStart;
    if (start == null) return const [];
    return findConflicts(
      start,
      invite.galaEnd,
      excludeId: invite.galaId,
      from: book,
    );
  }

  Future<void> answer(GroupInvite invite, String rsvp) async {
    if (rsvp != 'pass') {
      final go = await confirmConflicts(
        context,
        clashesFor(invite, scheduleBook.value),
        title: 'You are busy that day',
        proceedLabel: rsvp == 'going' ? 'Join anyway' : 'Mark deciding',
        cancelLabel: 'Not now',
      );
      if (!go || !mounted) return;
    }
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
      final list = [...?snap.data]
        ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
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
                                    if (list[i].galaStart != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          '${shortDateRange(list[i].galaStart!, list[i].galaEnd)}'
                                          ' · ${whenLabel(list[i].galaStart!, list[i].galaEnd)}',
                                          style: duoText(
                                            size: 13.5,
                                            weight: FontWeight.w800,
                                            color: duo.text,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          ValueListenableBuilder<List<ScheduleEntry>>(
                            valueListenable: scheduleBook,
                            builder: (context, book, _) {
                              final clashes = clashesFor(list[i], book);
                              if (clashes.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: ConflictBanner(
                                  clashes,
                                  prefix: 'Heads up, you already have',
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 14),
                          DuoButton(
                            label: "I'm going",
                            icon: Icons.check_rounded,
                            dense: true,
                            expand: true,
                            sound: null,
                            onPressed: () => answer(list[i], 'going'),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: DuoButton(
                                  label: 'Deciding',
                                  kind: DuoButtonKind.secondary,
                                  dense: true,
                                  expand: true,
                                  sound: null,
                                  onPressed: () => answer(list[i], 'deciding'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: DuoButton(
                                  label: 'Pass',
                                  kind: DuoButtonKind.danger,
                                  dense: true,
                                  expand: true,
                                  sound: null,
                                  onPressed: () => answer(list[i], 'pass'),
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
