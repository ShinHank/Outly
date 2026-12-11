import 'dart:async';

import 'package:flutter/material.dart';

import '../models/cloud_models.dart';
import '../models/participant.dart';
import '../services/cloud.dart';
import '../services/local_store.dart';
import '../services/people.dart';
import '../widgets/add_people_sheet.dart';
import '../widgets/common.dart';
import '../widgets/duo.dart';
import '../widgets/friend_requests.dart';
import '../widgets/participant_dialog.dart';

class ParticipantsPage extends StatefulWidget {
  const ParticipantsPage({
    super.key,
    required this.people,
    required this.store,
    required this.onChanged,
  });
  final List<Participant> people;
  final LocalStore store;
  final VoidCallback onChanged;

  @override
  State<ParticipantsPage> createState() => _ParticipantsPageState();
}

class _ParticipantsPageState extends State<ParticipantsPage> {
  StreamSubscription<dynamic>? authSub;
  StreamSubscription<List<Friend>>? friendSub;

  @override
  void initState() {
    super.initState();
    authSub = Cloud.instance.authChanges.listen((_) => watchFriends());
    watchFriends();
  }

  @override
  void dispose() {
    authSub?.cancel();
    friendSub?.cancel();
    super.dispose();
  }

  /// Keeps "Your people" in step with your friends: everyone you add (or who
  /// adds you) with a friend code shows up here, with their latest name.
  void watchFriends() {
    friendSub?.cancel();
    friendSub = null;
    if (!Cloud.instance.ready || Cloud.instance.user == null) return;
    friendSub = Cloud.instance.friends().listen(syncFriends, onError: (_) {});
  }

  Future<void> syncFriends(List<Friend> friends) async {
    final people = await widget.store.participants();
    var changed = false;
    for (final f in friends) {
      final i = people.indexWhere((p) => p.uid == f.uid);
      if (i == -1) {
        people.add(Participant(name: f.name, email: '', uid: f.uid));
        changed = true;
      } else if (people[i].name != f.name) {
        final old = people[i];
        people[i] = Participant(
          id: old.id,
          name: f.name,
          email: old.email,
          availableDates: old.availableDates,
          uid: old.uid,
        );
        changed = true;
      }
    }
    if (!changed) return;
    await widget.store.saveParticipants(people);
    if (mounted) widget.onChanged();
  }

  Future<void> savePerson(Participant result) async {
    final list = [...widget.people];
    final index = list.indexWhere((person) => person.id == result.id);
    if (index == -1) {
      list.add(result);
    } else {
      list[index] = result;
    }
    await widget.store.saveParticipants(list);
    widget.onChanged();
  }

  Future<void> edit(Participant person) async {
    final result = await showDialog<Participant>(
      context: context,
      builder: (_) => ParticipantDialog(existing: person),
    );
    if (result != null) await savePerson(result);
  }

  Future<void> addPeople() async {
    final picked = await showAddPeopleSheet(context, people: widget.people);
    if (picked == null || picked.isEmpty) return;
    final list = [...widget.people];
    for (final person in picked) {
      if (!list.any((p) => p.id == person.id)) list.add(person);
    }
    await widget.store.saveParticipants(list);
    widget.onChanged();
  }

  Future<bool> confirmRemove(Participant person) async {
    final galas = await widget.store.galas();
    final paid = expensesPaidBy(galas, person.id);
    if (!mounted) return false;
    var unfriend = person.hasApp;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Delete ${person.name.isEmpty ? 'this person' : person.name}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('They will be removed from every gala participant list on this phone.'),
              if (paid > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'They paid for $paid expense${paid == 1 ? '' : 's'}. '
                    'Those will show as paid by you.',
                  ),
                ),
              if (person.hasApp)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: unfriend,
                  onChanged: (v) => setLocal(() => unfriend = v ?? false),
                  title: const Text('Also remove as a friend'),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return false;
    unfriendChoice[person.id] = unfriend;
    return true;
  }

  /// People swiped away, hidden at once while the delete finishes.
  final removed = <String>{};
  final unfriendChoice = <String, bool>{};

  Future<void> remove(Participant person) async {
    setState(() => removed.add(person.id));
    await deleteParticipantEverywhere(
      widget.store,
      person,
      unfriend: unfriendChoice.remove(person.id) ?? false,
    );
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    final duo = context.duo;
    final people = widget.people.where((p) => !removed.contains(p.id)).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      children: [
        Text(
          'Your people',
          style: duoText(size: 28, weight: FontWeight.w900, color: duo.text),
        ),
        const SizedBox(height: 18),
        if (!cloud.ready)
          MessageCard(cloud.initError)
        else
          StreamBuilder(
            stream: cloud.authChanges,
            initialData: cloud.user,
            builder: (context, snap) => snap.data == null
                ? DuoCard(
                    child: Row(
                      children: [
                        const DuoIconBadge(
                          icon: Icons.group_add_rounded,
                          color: Duo.purple,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Sign in on the Profile tab to add friends.',
                            style: duoText(color: duo.muted),
                          ),
                        ),
                      ],
                    ),
                  )
                : const FriendRequestsSection(),
          ),
        const SizedBox(height: 12),
        DuoButton(
          label: 'Add people',
          icon: Icons.person_add_alt_1_rounded,
          expand: true,
          onPressed: addPeople,
        ),
        const SizedBox(height: 16),
        if (people.isEmpty)
          DuoCard(
            child: Column(
              children: [
                const DuoBob(
                  child: DuoIconBadge(
                    icon: Icons.groups_rounded,
                    color: Duo.blue,
                    size: 72,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'No one here yet. Add a friend or type a name.',
                  textAlign: TextAlign.center,
                  style: duoText(color: duo.muted),
                ),
              ],
            ),
          ),
        for (final (i, person) in people.indexed)
          DuoEntrance(
            key: ValueKey('entrance-${person.id}'),
            delay: Duration(milliseconds: 60 * (i < 6 ? i : 6)),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Dismissible(
                key: ValueKey('people-${person.id}'),
                direction: DismissDirection.endToStart,
                background: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: const SwipeDeleteBackground(),
                  ),
                ),
                confirmDismiss: (_) => confirmRemove(person),
                onDismissed: (_) => remove(person),
                child: personCard(context, person, Duo.tones[i % Duo.tones.length]),
              ),
            ),
          ),
      ],
    );
  }

  Widget personCard(BuildContext context, Participant person, Color tone) {
    final duo = context.duo;
    final email = person.email.trim();
    return DuoCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      onTap: () => edit(person),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tone,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: duoShade(tone), offset: const Offset(0, 3)),
              ],
            ),
            child: Text(
              person.name.isEmpty ? '?' : person.name[0].toUpperCase(),
              style: duoText(size: 20, weight: FontWeight.w900, color: Colors.white),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: duoText(size: 17, weight: FontWeight.w900, color: duo.text),
                ),
                const SizedBox(height: 4),
                if (person.hasApp)
                  // Scales down instead of overflowing on narrow screens.
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: DuoTag('Friend on Outly', color: Duo.green),
                    ),
                  )
                else
                  Text(
                    email.length > 1 ? email : 'Not on Outly',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: duoText(size: 14, color: duo.muted),
                  ),
              ],
            ),
          ),
          DuoIconButton(
            tooltip: 'Edit',
            icon: Icons.edit_rounded,
            color: duo.muted,
            onTap: () => edit(person),
          ),
        ],
      ),
    );
  }
}
