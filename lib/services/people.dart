import '../core/constants.dart';
import '../models/expense.dart';
import '../models/gala.dart';
import '../models/participant.dart';
import 'cloud.dart';
import 'local_store.dart';

int expensesPaidBy(List<Gala> galas, String personId) => galas.fold<int>(
  0,
  (sum, gala) => sum + gala.expenses.where((e) => e.paidBy == personId).length,
);

Gala withoutParticipant(Gala gala, String personId) {
  final expenses = <Expense>[];
  for (final e in gala.expenses) {
    final split = e.splitWith.where((id) => id != personId).toList();
    // Something the removed person bought only for themselves goes with them.
    if (split.isEmpty && e.paidBy == personId) continue;
    final payer = e.paidBy == personId ? hostId : e.paidBy;
    // Anything else stays, even if nobody is left to share it with: it
    // becomes the payer's own spending instead of silently vanishing.
    // (A custom split becomes an equal split of whoever remains.)
    expenses.add(
      Expense(
        id: e.id,
        title: e.title,
        amount: e.amount,
        paidBy: payer,
        splitWith: split.isEmpty ? [payer] : split,
      ),
    );
  }
  return gala.copyWith(
    participantIds: gala.participantIds.where((id) => id != personId).toList(),
    expenses: expenses,
  );
}

Future<List<Gala>> deleteParticipantEverywhere(
  LocalStore store,
  Participant person, {
  bool unfriend = false,
}) async {
  final people = await store.participants();
  people.removeWhere((p) => p.id == person.id);
  await store.saveParticipants(people);

  final galas = [
    for (final gala in await store.galas())
      if (gala.participantIds.contains(person.id) ||
          gala.expenses.any(
            (e) => e.paidBy == person.id || e.splitWith.contains(person.id),
          ))
        withoutParticipant(gala, person.id)
      else
        gala,
  ];
  await store.saveGalas(galas);

  if (unfriend && person.hasApp) {
    try {
      await Cloud.instance.removeFriend(person.uid);
    } catch (_) {}
  }
  return galas;
}

Participant participantForFriend(List<Participant> people, String uid, String name) {
  for (final p in people) {
    if (p.uid == uid) return p;
  }
  return Participant(name: name, email: '', uid: uid);
}

String myName = 'You';

Future<void> loadMyName() async {
  try {
    if (Cloud.instance.ready && Cloud.instance.user != null) {
      final who = await Cloud.instance.identity();
      if (who.name.trim().isNotEmpty) myName = who.name.trim();
    }
  } catch (_) {}
}

Participant selfParticipant() =>
    Participant(id: hostId, name: myName, email: '');
