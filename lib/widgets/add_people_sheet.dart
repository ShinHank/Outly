import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../models/participant.dart';
import '../services/cloud.dart';
import '../services/people.dart';
import '../theme/app_theme.dart';
import 'auth_form.dart';
import 'duo.dart';
import 'duo_scope.dart';
import 'participant_dialog.dart';

Future<List<Participant>?> showAddPeopleSheet(
  BuildContext context, {
  required List<Participant> people,
}) => showModalBottomSheet<List<Participant>>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _AddPeopleSheet(people: people),
);

class _AddPeopleSheet extends StatefulWidget {
  const _AddPeopleSheet({required this.people});
  final List<Participant> people;
  @override
  State<_AddPeopleSheet> createState() => _AddPeopleSheetState();
}

class _AddPeopleSheetState extends State<_AddPeopleSheet> {
  final picked = <String>{};
  final code = TextEditingController();
  bool adding = false;
  String? codeError;
  late final Stream<List<Friend>> friendStream = Cloud.instance.friends();

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> addByName() async {
    final result = await showDialog<Participant>(
      context: context,
      builder: (_) => const ParticipantDialog(),
    );
    if (result != null && mounted) Navigator.pop(context, [result]);
  }

  Future<void> addByCode() async {
    final text = code.text.trim();
    if (text.isEmpty) {
      setState(() => codeError = 'Enter a friend code');
      return;
    }
    setState(() {
      adding = true;
      codeError = null;
    });
    try {
      final outcome = await Cloud.instance.sendFriendRequest(text);
      code.clear();
      if (outcome.nowFriends) picked.add(outcome.person.uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              outcome.nowFriends
                  ? '${outcome.person.name} is now your friend.'
                  : 'Request sent to ${outcome.person.name}. You can add '
                        'them once they accept.',
            ),
          ),
        );
      }
    } catch (e) {
      codeError = Cloud.friendlyAuthError(e);
    } finally {
      if (mounted) setState(() => adding = false);
    }
  }

  void done(List<Friend> friends) {
    final result = <Participant>[
      for (final f in friends)
        if (picked.contains(f.uid))
          participantForFriend(widget.people, f.uid, f.name),
    ];
    Navigator.pop(context, result);
  }

  Widget label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text.toUpperCase(),
      style: duoText(
        size: 13,
        weight: FontWeight.w900,
        color: context.duo.muted,
        letterSpacing: 1.2,
      ),
    ),
  );

  Widget note(String text) => DuoCard(
    padding: const EdgeInsets.all(16),
    child: Row(
      children: [
        DuoIconBadge(
          icon: Icons.info_outline_rounded,
          color: Duo.blue,
          size: 40,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: duoText(
              size: 14.5,
              weight: FontWeight.w700,
              color: context.duo.muted,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );

  Widget friendRow(Friend f) {
    final on = picked.contains(f.uid);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DuoCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () =>
            setState(() => on ? picked.remove(f.uid) : picked.add(f.uid)),
        child: Row(
          children: [
            Avatar(name: f.name, colorValue: f.colorValue, radius: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                f.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: duoText(
                  size: 16.5,
                  weight: FontWeight.w800,
                  color: context.duo.text,
                ),
              ),
            ),
            Icon(
              on ? Icons.check_circle_rounded : Icons.circle_outlined,
              color: on ? Duo.green : context.duo.muted,
              size: 28,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    final signedIn = cloud.ready && cloud.user != null;
    final duo = context.duo;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    OutlineInputBorder edge(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: 2),
    );
    final base = Theme.of(context);
    return DuoScope(
      child: Theme(
        data: base.copyWith(
          inputDecorationTheme: base.inputDecorationTheme.copyWith(
            filled: true,
            fillColor: duo.dark ? duo.card : const Color(0xFFF7F7F7),
            border: edge(duo.border),
            enabledBorder: edge(duo.border),
            focusedBorder: edge(context.brandColor),
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + bottom),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Add people',
                    style: duoText(
                      size: 26,
                      weight: FontWeight.w900,
                      color: duo.text,
                    ),
                  ),
                ),
                DuoButton(
                  label: 'Type a name',
                  icon: Icons.edit_rounded,
                  kind: DuoButtonKind.secondary,
                  expand: true,
                  onPressed: addByName,
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Text(
                    'For someone who is not on Outly',
                    textAlign: TextAlign.center,
                    style: duoText(
                      size: 13,
                      weight: FontWeight.w600,
                      color: duo.muted,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                label('Friends'),
                if (!signedIn)
                  note(
                    'Sign in on the Profile tab to send friend requests with a friend code.',
                  )
                else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: code,
                          textCapitalization: TextCapitalization.characters,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: 'Friend code',
                            hintText: 'ABC-123',
                            errorText: codeError,
                          ),
                          onSubmitted: (_) => addByCode(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: DuoButton(
                          label: adding ? 'Sending' : 'Send',
                          dense: true,
                          onPressed: () {
                            if (!adding) addByCode();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  StreamBuilder<List<Friend>>(
                    stream: friendStream,
                    builder: (context, snap) {
                      final friends = snap.data ?? const <Friend>[];
                      if (friends.isEmpty) {
                        return note(
                          'No friends yet. Send a request with their friend code.',
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final f in friends) friendRow(f),
                          const SizedBox(height: 6),
                          DuoButton(
                            label: picked.isEmpty
                                ? 'Select friends to add'
                                : 'Add ${picked.length} friend${picked.length == 1 ? '' : 's'}',
                            icon: Icons.person_add_alt_1_rounded,
                            expand: true,
                            onPressed: () {
                              if (picked.isNotEmpty) done(friends);
                            },
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
