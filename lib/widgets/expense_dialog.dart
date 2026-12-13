import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../core/format.dart';
import '../models/expense.dart';
import '../models/participant.dart';
import '../theme/app_theme.dart';
import 'duo.dart';
import 'duo_scope.dart';

class ExpenseDialog extends StatefulWidget {
  const ExpenseDialog({super.key, required this.people, this.existing});
  final List<Participant> people;
  final Expense? existing;

  @override
  State<ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<ExpenseDialog> {
  late final TextEditingController title;
  late final TextEditingController amount;
  final shareControllers = <String, TextEditingController>{};
  late String paidBy;
  late final Set<String> split;
  bool custom = false;
  String? error;

  List<String> get ids => [for (final person in widget.people) person.id];

  bool get solo => widget.people.length < 2;

  double? get amountValue => parseMoney(amount.text);

  static double? parseMoney(String text) =>
      double.tryParse(text.trim().replaceAll(',', ''));

  TextEditingController shareField(String id) =>
      shareControllers.putIfAbsent(id, () => TextEditingController());

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    title = TextEditingController(text: existing?.title);
    amount = TextEditingController(
      text: existing == null
          ? ''
          : existing.amount == existing.amount.roundToDouble()
          ? groupDigits(existing.amount.round().toString())
          : groupDigits(existing.amount.toStringAsFixed(2).split('.')[0]) +
                '.${existing.amount.toStringAsFixed(2).split('.')[1]}',
    );
    paidBy = existing != null && ids.contains(existing.paidBy)
        ? existing.paidBy
        : ids.first;
    split = {...(existing?.splitWith ?? ids).where(ids.contains)};
    if (existing != null && existing.isCustom) {
      custom = true;
      existing.shares.forEach((id, value) {
        if (ids.contains(id)) shareField(id).text = _plain(value);
      });
    }
  }

  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    for (final c in shareControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  static String _plain(double v) =>
      v == v.roundToDouble()
      ? groupDigits(v.round().toString())
      : groupDigits(v.toStringAsFixed(2).split('.')[0]) +
            '.${v.toStringAsFixed(2).split('.')[1]}';

  String nameOf(String id) {
    for (final person in widget.people) {
      if (person.id == id) return person.name.isEmpty ? 'Unnamed' : person.name;
    }
    return 'Someone';
  }

  void splitEvenly() {
    final total = amountValue;
    final chosen = ids.where(split.contains).toList();
    if (chosen.isEmpty) return;
    for (final id in ids) {
      shareField(id).clear();
    }
    if (total == null || total <= 0) return;
    final cents = (total * 100).round();
    final base = cents ~/ chosen.length;
    final extra = cents - base * chosen.length;
    for (var i = 0; i < chosen.length; i++) {
      shareField(chosen[i]).text = _plain((base + (i == 0 ? extra : 0)) / 100);
    }
  }

  double get assigned => split.fold<double>(
    0,
    (sum, id) => sum + (parseMoney(shareField(id).text) ?? 0),
  );

  void toggle(String id) => setState(() {
    if (!split.add(id)) split.remove(id);
    error = null;
    if (custom) splitEvenly();
  });

  void setCustom(bool value) => setState(() {
    custom = value;
    error = null;
    if (value) splitEvenly();
  });

  void save() {
    final value = amountValue;
    if (value == null || value <= 0) {
      setState(() => error = 'Enter an amount greater than $currency 0.');
      return;
    }
    final payer = solo ? widget.people.first.id : paidBy;
    final chosen = solo ? [payer] : ids.where(split.contains).toList();
    if (chosen.isEmpty) {
      setState(() => error = 'Pick at least one person to split with.');
      return;
    }
    var shares = <String, double>{};
    var people = chosen;
    if (custom && !solo) {
      for (final id in chosen) {
        final v = parseMoney(shareField(id).text) ?? 0;
        if (v < 0) {
          setState(() => error = 'Amounts cannot be negative.');
          return;
        }
        if (v > 0) shares[id] = v;
      }
      final sum = shares.values.fold<double>(0, (a, b) => a + b);
      if (shares.isEmpty || (sum - value).abs() > 0.011) {
        setState(
          () => error =
              'Amounts add up to ${money(sum)}, not ${money(value)}.',
        );
        return;
      }
      people = shares.keys.toList();
    }
    Navigator.pop(
      context,
      Expense(
        id: widget.existing?.id,
        title: title.text.trim().isEmpty ? 'Expense' : title.text.trim(),
        amount: value,
        paidBy: payer,
        splitWith: people,
        shares: shares,
      ),
    );
  }

  Widget label(String text, DuoTheme duo) => Text(
    text.toUpperCase(),
    style: duoText(
      size: 12,
      weight: FontWeight.w900,
      color: duo.muted,
      letterSpacing: 1.2,
    ),
  );

  Widget chip(String id, {required bool selected, required VoidCallback onTap}) =>
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: DuoChoice(
          label: nameOf(id),
          selected: selected,
          dense: true,
          onTap: onTap,
        ),
      );

  Widget shareRow(String id, DuoTheme duo) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            nameOf(id),
            style: duoText(weight: FontWeight.w800, color: duo.text),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 132,
          child: TextField(
            controller: shareField(id),
            textAlign: TextAlign.right,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [MoneyInputFormatter()],
            style: duoText(color: duo.text),
            onChanged: (_) => setState(() => error = null),
            decoration: InputDecoration(
              prefixText: '$currency ',
              isDense: true,
            ),
          ),
        ),
      ],
    ),
  );

  Widget leftToAssign(DuoTheme duo) {
    final total = amountValue ?? 0;
    final left = total - assigned;
    final even = left.abs() < 0.011;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              even
                  ? 'All assigned'
                  : left > 0
                  ? '${money(left)} left to assign'
                  : '${money(-left)} over',
              style: duoText(
                size: 13.5,
                weight: FontWeight.w800,
                color: even ? Duo.green : Duo.red,
              ),
            ),
          ),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(splitEvenly),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                'SPLIT EVENLY',
                style: duoText(
                  size: 13,
                  weight: FontWeight.w900,
                  color: context.brandColor,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final allSelected = split.length == widget.people.length;
    return DuoScope(
      child: Dialog(
        backgroundColor: duo.card,
        surfaceTintColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: duo.border, width: 2),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const DuoIconBadge(
                    icon: Icons.receipt_long_rounded,
                    color: Duo.green,
                    size: 42,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.existing == null ? 'Add expense' : 'Edit expense',
                      style: duoText(
                        size: 22,
                        weight: FontWeight.w900,
                        color: duo.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                controller: title,
                textCapitalization: TextCapitalization.sentences,
                style: duoText(color: duo.text),
                decoration: const InputDecoration(labelText: 'What for?'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: const [MoneyInputFormatter()],
                style: duoText(color: duo.text),
                onChanged: (_) => setState(() => error = null),
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText: '$currency ',
                ),
              ),
              if (solo) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(Icons.person_rounded, color: context.brandColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Just you, so this is your own spending.',
                        style: duoText(
                          size: 14,
                          weight: FontWeight.w700,
                          color: duo.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 18),
                label('Paid by', duo),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final person in widget.people)
                      chip(
                        person.id,
                        selected: paidBy == person.id,
                        onTap: () => setState(() => paidBy = person.id),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: label('Split between', duo)),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        if (allSelected) {
                          split.clear();
                        } else {
                          split.addAll(ids);
                        }
                        error = null;
                        if (custom) splitEvenly();
                      }),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          (allSelected ? 'Clear' : 'Select all').toUpperCase(),
                          style: duoText(
                            size: 13,
                            weight: FontWeight.w900,
                            color: context.brandColor,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final person in widget.people)
                      chip(
                        person.id,
                        selected: split.contains(person.id),
                        onTap: () => toggle(person.id),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    DuoChoice(
                      label: 'Equally',
                      dense: true,
                      selected: !custom,
                      onTap: () => setCustom(false),
                    ),
                    const SizedBox(width: 8),
                    DuoChoice(
                      label: 'Custom amounts',
                      dense: true,
                      selected: custom,
                      onTap: () => setCustom(true),
                    ),
                  ],
                ),
                if (custom) ...[
                  for (final id in ids.where(split.contains)) shareRow(id, duo),
                  leftToAssign(duo),
                ],
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    error!,
                    style: duoText(
                      size: 13.5,
                      weight: FontWeight.w800,
                      color: Duo.red,
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: DuoButton(
                      label: 'Cancel',
                      kind: DuoButtonKind.secondary,
                      expand: true,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DuoButton(
                      label: 'Save',
                      expand: true,
                      onPressed: save,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
