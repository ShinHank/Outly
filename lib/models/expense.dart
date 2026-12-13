import '../core/constants.dart';

class Expense {
  Expense({
    String? id,
    required this.title,
    required this.amount,
    required this.paidBy,
    required this.splitWith,
    this.shares = const {},
  }) : id = id ?? DateTime.now().microsecondsSinceEpoch.toString();
  final String id;
  final String title;
  final double amount;

  final String paidBy;

  /// Everyone the expense is shared with. For a custom split these are the
  /// keys of [shares].
  final List<String> splitWith;

  /// Exact amount each person owes. Empty means an equal split.
  final Map<String, double> shares;

  bool get isCustom => shares.isNotEmpty;

  /// A single person covers it all (a solo outing, or a personal purchase).
  bool get isPersonal => splitWith.length == 1 && splitWith.first == paidBy;

  /// What each person owes for this expense.
  Map<String, double> get owed {
    if (isCustom) return shares;
    if (splitWith.isEmpty) return const {};
    final each = amount / splitWith.length;
    return {for (final id in splitWith) id: each};
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'amount': amount,
    'paidBy': paidBy,
    'splitWith': splitWith,
    if (isCustom) 'shares': shares,
  };

  factory Expense.fromJson(Map<String, dynamic> json) {
    final shares = <String, double>{};
    ((json['shares'] as Map?) ?? const {}).forEach((key, value) {
      if (value is num) shares[key.toString()] = value.toDouble();
    });
    return Expense(
      id: json['id'] as String?,
      title: json['title'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      paidBy: json['paidBy'] as String? ?? hostId,
      splitWith: shares.isNotEmpty
          ? shares.keys.toList()
          : ((json['splitWith'] as List?) ?? []).cast<String>(),
      shares: shares,
    );
  }
}

class Transfer {
  const Transfer(this.from, this.to, this.amount);
  final String from;
  final String to;
  final double amount;
}

double paidByPerson(List<Expense> expenses, String id) => expenses
    .where((e) => e.paidBy == id)
    .fold<double>(0, (sum, e) => sum + e.amount);

double shareOf(List<Expense> expenses, String id) =>
    expenses.fold<double>(0, (sum, e) => sum + (e.owed[id] ?? 0));

Map<String, double> balances(List<Expense> expenses) {
  final net = <String, double>{};
  for (final e in expenses) {
    final owed = e.owed;
    if (owed.isEmpty) continue;
    net[e.paidBy] = (net[e.paidBy] ?? 0) + e.amount;
    owed.forEach((id, value) => net[id] = (net[id] ?? 0) - value);
  }
  return net;
}

List<Transfer> settle(Map<String, double> net) {
  final debtors =
      net.entries
          .where((e) => e.value < -0.005)
          .map((e) => MapEntry(e.key, -e.value))
          .toList()
        ..sort((a, b) => b.value.compareTo(a.value));
  final creditors = net.entries.where((e) => e.value > 0.005).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  final debt = [for (final d in debtors) d.value];
  final credit = [for (final c in creditors) c.value];
  final out = <Transfer>[];
  var i = 0, j = 0;
  while (i < debtors.length && j < creditors.length) {
    final pay = debt[i] < credit[j] ? debt[i] : credit[j];
    if (pay > 0.005) out.add(Transfer(debtors[i].key, creditors[j].key, pay));
    debt[i] -= pay;
    credit[j] -= pay;
    if (debt[i] < 0.005) i++;
    if (credit[j] < 0.005) j++;
  }
  return out;
}
