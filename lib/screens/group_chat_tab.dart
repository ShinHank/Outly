import 'package:flutter/material.dart';

import '../models/avatar.dart';
import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_form.dart';
import '../widgets/duo.dart';
import '../widgets/place_polls.dart';

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _stamp(DateTime t) {
  final now = DateTime.now();
  final today = now.year == t.year && now.month == t.month && now.day == t.day;
  if (today) return _clock(t);
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${t.day} ${months[t.month - 1]}, ${_clock(t)}';
}

class GroupChatTab extends StatefulWidget {
  const GroupChatTab({super.key, required this.group});
  final SharedGala group;
  @override
  State<GroupChatTab> createState() => _GroupChatTabState();
}

class _GroupChatTabState extends State<GroupChatTab>
    with WidgetsBindingObserver {
  final input = TextEditingController();
  final focus = FocusNode();
  bool sending = false;
  late final Stream<List<ChatMessage>> messageStream =
      Cloud.instance.messages(widget.group.id);

  bool keyboardWasUp = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    focus.addListener(() {
      if (mounted) setState(() {});
    });
  }

  // When the keyboard is closed with the back button the field keeps its
  // focus, and the chat stayed lifted by a keyboard-sized gap (messages and
  // input floating halfway up the screen). Drop the focus the moment the
  // keyboard is gone so the layout always falls back to the full height.
  @override
  void didChangeMetrics() {
    if (!mounted) return;
    final up = View.of(context).viewInsets.bottom > 0;
    if (keyboardWasUp && !up && focus.hasFocus) focus.unfocus();
    keyboardWasUp = up;
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        View.of(context).viewInsets.bottom == 0 &&
        focus.hasFocus) {
      focus.unfocus();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    focus.dispose();
    input.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await Cloud.instance.sendMessage(widget.group.id, text);
      input.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  static const quickReplies = [
    'On my way 🚶',
    "I'm here 📍",
    'Running late ⏰',
    'Where is everyone?',
    'Need a pick-up 🚗',
  ];

  Future<void> sendQuick(String text) async {
    if (sending) return;
    setState(() => sending = true);
    try {
      await Cloud.instance.sendMessage(widget.group.id, text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> confirmDelete(ChatMessage message) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete message?'),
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
    );
    if (ok == true) {
      try {
        await Cloud.instance.deleteMessage(widget.group.id, message);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = Cloud.instance.uid;
    final group = widget.group;
    final canPost = group.canPost(me);
    final isOwner = group.ownerId == me;
    // The page Scaffold no longer resizes for the keyboard (that left a stale
    // blank gap under the input on some phones after the keyboard closed).
    // The keyboard height is applied here, and only while the field has focus.
    final inset = focus.hasFocus ? MediaQuery.viewInsetsOf(context).bottom : 0.0;
    final keyboardOpen = inset > 0;
    // Tapping anywhere outside the field (including a leftover gap) drops the
    // focus, which also drops the keyboard lift.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => focus.unfocus(),
      child: AnimatedPadding(
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: inset),
      child: Column(
      children: [
        // Not Flexible: a flex sibling of the Expanded message list splits the
        // free space with it, so an empty panel left half the screen blank and
        // the input floated mid-screen. A max-height cap lets the panel size
        // itself while the message list takes everything that's left.
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.4,
          ),
          child: PlacePollsPanel(group: group),
        ),
        Expanded(
          child: StreamBuilder<List<ChatMessage>>(
            stream: messageStream,
            builder: (context, snap) {
              if (snap.hasError) {
                return const Center(child: Text('Could not load the chat.'));
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final messages = snap.data!;
              if (messages.isEmpty) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      children: [
                        DuoBob(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(28),
                            child: Image.asset('assets/logo.png', width: 110, height: 110),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          canPost
                              ? 'No messages yet. Say hi to the group!'
                              : 'No messages yet.',
                          textAlign: TextAlign.center,
                          style: duoText(size: 17, color: context.duo.muted),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return ListView.builder(
                reverse: true,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                itemCount: messages.length,
                itemBuilder: (context, i) {
                  final m = messages[i];
                  final mine = m.senderId == me;
                  final older = i + 1 < messages.length ? messages[i + 1] : null;
                  final showName = !mine && (older == null || older.senderId != m.senderId);
                  final member = group.member(m.senderId);
                  return _Bubble(
                    message: m,
                    mine: mine,
                    showName: showName,
                    colorValue: member?.colorValue ?? avatarColors.first,
                    onLongPress: (mine || isOwner) ? () => confirmDelete(m) : null,
                  );
                },
              );
            },
          ),
        ),
        if (canPost && !keyboardOpen)
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: DuoChoice(
                    label: group.pollsOpen
                        ? '📍 Propose a place'
                        : '📍 Propose a place (needs ${SharedGala.pollMinPeople} people)',
                    dense: true,
                    selected: false,
                    onTap: () => openStartPoll(context, group),
                  ),
                ),
                for (final text in quickReplies)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: DuoChoice(
                      label: text,
                      dense: true,
                      selected: false,
                      onTap: () {
                        if (!sending) sendQuick(text);
                      },
                    ),
                  ),
              ],
            ),
          ),
        if (canPost)
          SafeArea(
            top: false,
            bottom: !keyboardOpen,
            maintainBottomViewPadding: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      focusNode: focus,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 1000,
                      textCapitalization: TextCapitalization.sentences,
                      style: duoFieldStyle(context),
                      decoration: duoInput(context, label: 'Message the group')
                          .copyWith(counterText: ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'Send',
                    child: DuoSurface(
                      color: context.brandColor,
                      borderColor: context.brandColor,
                      lipColor: duoShade(context.brandColor),
                      padding: const EdgeInsets.all(13),
                      onTap: () {
                        if (!sending) send();
                      },
                      child: const Icon(Icons.send_rounded, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Container(
            width: double.infinity,
            color: context.soft,
            padding: const EdgeInsets.all(12),
            child: Text(
              'You have view-only access, so you can read the chat but not post.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.muted, fontSize: 12.5),
            ),
          ),
      ],
      ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.showName,
    required this.colorValue,
    this.onLongPress,
  });
  final ChatMessage message;
  final bool mine;
  final bool showName;
  final int colorValue;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final bubble = GestureDetector(
      onLongPress: onLongPress,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: mine ? context.brandColor : context.duo.card,
          border: mine ? null : Border.all(color: context.duo.border, width: 2),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
        ),
        child: IntrinsicWidth(
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showName)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text(
                  message.senderName,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: avatarColor(colorValue),
                  ),
                ),
              ),
            Text(
              message.text,
              style: duoText(
                color: mine ? context.onBrand : context.duo.text,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 2),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                _stamp(message.sentAt),
                style: TextStyle(
                  fontSize: 10.5,
                  color: (mine ? context.onBrand : context.muted).withAlpha(200),
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            showName
                ? Avatar(name: message.senderName, colorValue: colorValue, radius: 14)
                : const SizedBox(width: 28),
            const SizedBox(width: 6),
          ],
          Flexible(child: bubble),
        ],
      ),
    );
  }
}
