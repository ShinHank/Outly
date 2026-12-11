import 'package:flutter/material.dart';

import '../core/constants.dart';
import '../models/expense.dart';
import '../models/participant.dart';
import '../theme/app_theme.dart';
import 'duo.dart';
import 'duo_scope.dart';

/// Add or edit one expense: what for, how much, who paid, and who shares it.
/// Only guests of the gala can pay or share.
///
/// Controllers live in this State so they are disposed after the dialog has
/// fully closed.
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
  late String paidBy;
  late final Set<String> split;
  String? error;

  List<String> get ids => [for (final person in widget.people) person.id];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    title = TextEditingController(text: existing?.title);
    amount = TextEditingController(
      text: existing == null
          ? ''
          : existing.amount == existing.amount.roundToDouble()
          ? existing.amount.round().toString()
          : existing.amount.toStringAsFixed(2),
    );
    paidBy = existing != null && ids.contains(existing.paidBy)
        ? existing.paidBy
        : ids.first;
    split = {...(existing?.splitWith ?? ids).where(ids.contains)};
  }

  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    super.dispose();
  }

  String nameOf(String id) {
    for (final person in widget.people) {
      if (person.id == id) return person.name.isEmpty ? 'Unnamed' : person.name;
    }
    return 'Someone';
  }

  void save() {
    final value = double.tryParse(amount.text.trim().replaceAll(',', ''));
    if (value == null || value <= 0) {
      setState(() => error = 'Enter an amount greater than $currency 0.');
      return;
    }
    if (split.isEmpty) {
      setState(() => error = 'Pick at least one person to split with.');
      return;
    }
    Navigator.pop(
      context,
      Expense(
        id: widget.existing?.id,
        title: title.text.trim().isEmpty ? 'Expense' : title.text.trim(),
        amount: value,
        paidBy: paidBy,
        splitWith: split.toList(),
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
                style: duoText(color: duo.text),
                onChanged: (_) {
                  if (error != null) setState(() => error = null);
                },
                decoration: InputDecoration(
                  labelText: 'Amount',
                  prefixText: '$currency ',
                ),
              ),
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
                      onTap: () => setState(() {
                        if (!split.add(person.id)) split.remove(person.id);
                        error = null;
                      }),
                    ),
                ],
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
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
