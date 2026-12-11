import 'package:flutter/material.dart';

import '../models/participant.dart';
import '../theme/app_theme.dart';
import 'duo.dart';
import 'duo_scope.dart';

class ParticipantDialog extends StatefulWidget {
  const ParticipantDialog({super.key, this.existing});
  final Participant? existing;

  @override
  State<ParticipantDialog> createState() => _ParticipantDialogState();
}

class _ParticipantDialogState extends State<ParticipantDialog> {
  late final TextEditingController name;
  late final TextEditingController email;
  String? nameError;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.existing?.name);
    email = TextEditingController(text: widget.existing?.email);
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    super.dispose();
  }

  void save() {
    final trimmed = name.text.trim();
    if (trimmed.isEmpty) {
      setState(() => nameError = 'Enter a name');
      return;
    }
    Navigator.pop(
      context,
      Participant(
        id: widget.existing?.id,
        name: trimmed,
        email: email.text.trim(),
        availableDates: widget.existing?.availableDates ?? const [],
        uid: widget.existing?.uid ?? '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final base = Theme.of(context);
    OutlineInputBorder edge(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: 2),
    );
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
        child: Dialog(
          backgroundColor: duo.bg,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: duo.border, width: 2),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.existing == null ? 'Add by name' : 'Edit participant',
                  style: duoText(
                    size: 22,
                    weight: FontWeight.w900,
                    color: duo.text,
                  ),
                ),
                if (widget.existing == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      "For someone who isn't on Outly yet. Only a name is needed.",
                      style: duoText(
                        size: 14,
                        weight: FontWeight.w600,
                        color: duo.muted,
                        height: 1.35,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) {
                    if (nameError != null) setState(() => nameError = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Name',
                    errorText: nameError,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email (optional)',
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: DuoButton(
                        label: 'Cancel',
                        kind: DuoButtonKind.secondary,
                        dense: true,
                        expand: true,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DuoButton(
                        label: 'Save',
                        dense: true,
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
      ),
    );
  }
}
