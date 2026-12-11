import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../models/avatar.dart';
import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../services/location_sharing.dart';
import '../services/sfx.dart';
import '../theme/app_theme.dart';
import '../widgets/auth_form.dart';
import '../widgets/common.dart';
import '../widgets/duo.dart';
import '../widgets/mascot.dart';

/// Profile tab: sign in, your profile, stats, your friend code.
class ProfilePage extends StatelessWidget {
  const ProfilePage({
    super.key,
    this.galaCount = 0,
    this.upcomingCount = 0,
    this.peopleCount = 0,
  });

  /// Numbers for the statistics row, passed in by the home screen.
  final int galaCount;
  final int upcomingCount;
  final int peopleCount;

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      children: [
        if (!cloud.ready)
          MessageCard(cloud.initError)
        else
          StreamBuilder<User?>(
            stream: cloud.authChanges,
            initialData: cloud.user,
            builder: (context, snap) {
              final user = snap.data;
              if (user == null) return const DuoEntrance(child: AuthForm());
              return _SignedIn(
                user: user,
                galaCount: galaCount,
                upcomingCount: upcomingCount,
                peopleCount: peopleCount,
              );
            },
          ),
      ],
    );
  }
}

Widget _label(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: Text(
    text,
    style: duoText(
      size: 13,
      weight: FontWeight.w900,
      color: context.duo.muted,
      letterSpacing: 1.2,
    ),
  ),
);

class _SignedIn extends StatelessWidget {
  const _SignedIn({
    required this.user,
    required this.galaCount,
    required this.upcomingCount,
    required this.peopleCount,
  });
  final User user;
  final int galaCount;
  final int upcomingCount;
  final int peopleCount;

  Future<void> editProfile(BuildContext context, UserProfile profile) async {
    final result = await showDialog<_ProfileEdit>(
      context: context,
      builder: (_) => _ProfileDialog(profile: profile),
    );
    if (result == null) return;
    try {
      await Cloud.instance.updateProfile(
        name: result.name,
        bio: result.bio,
        color: result.color,
      );
      Sfx.instance.play(Sound.success);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(Cloud.friendlyAuthError(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StreamBuilder<UserProfile?>(
          stream: cloud.profileStream(),
          builder: (context, snap) {
            final profile =
                snap.data ??
                UserProfile(
                  uid: user.uid,
                  displayName: user.displayName ?? '',
                  email: user.email ?? '',
                );
            final name = profile.displayName.isEmpty
                ? (user.email ?? 'Me').split('@').first
                : profile.displayName;
            return DuoEntrance(
              child: _Header(
                name: name,
                email: user.email ?? '',
                bio: profile.bio,
                colorValue: profile.colorValue,
                onEdit: () => editProfile(
                  context,
                  UserProfile(
                    uid: profile.uid,
                    displayName: name,
                    email: profile.email,
                    bio: profile.bio,
                    colorValue: profile.colorValue,
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        DuoEntrance(
          delay: const Duration(milliseconds: 90),
          child: _Stats(
            galas: galaCount,
            upcoming: upcomingCount,
            people: peopleCount,
          ),
        ),
        const SizedBox(height: 24),
        const DuoEntrance(
          delay: Duration(milliseconds: 160),
          child: FriendCodeCard(),
        ),
        if (!user.emailVerified) ...[
          const SizedBox(height: 18),
          const DuoEntrance(
            delay: Duration(milliseconds: 230),
            child: _VerifyCard(),
          ),
        ],
        const SizedBox(height: 24),
        DuoEntrance(
          delay: const Duration(milliseconds: 300),
          child: DuoButton(
            label: 'Sign out',
            icon: Icons.logout_rounded,
            kind: DuoButtonKind.danger,
            expand: true,
            sound: Sound.remove,
            onPressed: () async {
              // Stop sharing (and remove shared positions) while still signed in.
              await LocationSharing.instance.stopAll();
              await cloud.signOut();
            },
          ),
        ),
      ],
    );
  }
}

/// Big avatar, name, email and bio, centred.
class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.email,
    required this.bio,
    required this.colorValue,
    required this.onEdit,
  });
  final String name;
  final String email;
  final String bio;
  final int colorValue;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final color = avatarColor(colorValue);
    final asset = avatarAsset(colorValue);
    return Column(
      children: [
        Container(
          width: 104,
          height: 104,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color,
            image: asset == null
                ? null
                : DecorationImage(
                    image: avatarImage(asset, width: 320),
                    fit: BoxFit.cover,
                  ),
            shape: BoxShape.circle,
            border: Border.all(color: duo.bg, width: 5),
            boxShadow: [
              BoxShadow(
                color: duoShade(color, 0.16),
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: asset != null
              ? null
              : Text(
                  name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
                  style: duoText(
                    size: 48,
                    weight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
        ),
        const SizedBox(height: 18),
        Text(
          name,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: duoText(
            size: 27,
            weight: FontWeight.w900,
            color: duo.text,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          email,
          textAlign: TextAlign.center,
          style: duoText(size: 14.5, weight: FontWeight.w700, color: duo.muted),
        ),
        if (bio.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            bio,
            textAlign: TextAlign.center,
            style: duoText(
              size: 15,
              weight: FontWeight.w700,
              color: duo.text,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 16),
        DuoButton(
          label: 'Edit profile',
          icon: Icons.edit_rounded,
          kind: DuoButtonKind.secondary,
          dense: true,
          onPressed: onEdit,
        ),
      ],
    );
  }
}

/// Three small stat cards with count-up numbers.
class _Stats extends StatelessWidget {
  const _Stats({
    required this.galas,
    required this.upcoming,
    required this.people,
  });
  final int galas;
  final int upcoming;
  final int people;

  Widget tile(
    BuildContext context,
    IconData icon,
    Color color,
    int value,
    String label,
  ) {
    final duo = context.duo;
    return Expanded(
      child: DuoCard(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              DuoIconBadge(icon: icon, color: color, size: 40),
              const SizedBox(height: 8),
              DuoCountUp(
                value: value,
                style: duoText(
                  size: 26,
                  weight: FontWeight.w900,
                  color: duo.text,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label.toUpperCase(),
                  style: duoText(
                    size: 11,
                    weight: FontWeight.w900,
                    color: duo.muted,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // The mascot stands on the stats row, on the right of the label.
      MascotPerch(label: _label(context, 'STATISTICS')),
      Row(
        children: [
          tile(
            context,
            Icons.event_available_rounded,
            Duo.orange,
            galas,
            'Galas',
          ),
          const SizedBox(width: 10),
          tile(
            context,
            Icons.schedule_rounded,
            Duo.greenDeep,
            upcoming,
            'Upcoming',
          ),
          const SizedBox(width: 10),
          tile(context, Icons.people_alt_rounded, Duo.blue, people, 'People'),
        ],
      ),
    ],
  );
}

class _VerifyCard extends StatefulWidget {
  const _VerifyCard();
  @override
  State<_VerifyCard> createState() => _VerifyCardState();
}

class _VerifyCardState extends State<_VerifyCard> {
  bool busy = false;

  void say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> check() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await Cloud.instance.refreshUser();
      if (Cloud.instance.verified) {
        Sfx.instance.play(Sound.success);
      } else {
        say('Not verified yet. Open the link in the email first.');
      }
    } catch (e) {
      say(Cloud.friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> resend() async {
    try {
      await Cloud.instance.resendVerification();
      say('Verification email sent.');
    } catch (e) {
      say(Cloud.friendlyAuthError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final tint = Color.alphaBlend(
      Duo.orange.withValues(alpha: duo.dark ? 0.18 : 0.1),
      duo.card,
    );
    final edge = Color.alphaBlend(Duo.orange.withValues(alpha: 0.6), duo.card);
    return DuoSurface(
      color: tint,
      borderColor: edge,
      lipColor: edge,
      radius: 20,
      depth: 4,
      padding: const EdgeInsets.all(18),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const DuoIconBadge(
                  icon: Icons.mark_email_unread_rounded,
                  color: Duo.orange,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Verify your email',
                    style: duoText(
                      size: 19,
                      weight: FontWeight.w900,
                      color: duo.text,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Open the link we emailed you, then tap the button.',
              style: duoText(
                size: 14,
                weight: FontWeight.w700,
                color: duo.muted,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: DuoButton(
                    label: busy ? 'Checking…' : "I've verified",
                    dense: true,
                    expand: true,
                    onPressed: check,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DuoButton(
                    label: 'Resend email',
                    kind: DuoButtonKind.secondary,
                    dense: true,
                    expand: true,
                    onPressed: resend,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileEdit {
  const _ProfileEdit(this.name, this.bio, this.color);
  final String name;
  final String bio;
  final int color;
}

class _ProfileDialog extends StatefulWidget {
  const _ProfileDialog({required this.profile});
  final UserProfile profile;
  @override
  State<_ProfileDialog> createState() => _ProfileDialogState();
}

class _ProfileDialogState extends State<_ProfileDialog> {
  late final TextEditingController name;
  late final TextEditingController bio;
  late int color;
  String? nameError;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.profile.displayName);
    bio = TextEditingController(text: widget.profile.bio);
    color = widget.profile.colorValue;
  }

  @override
  void dispose() {
    name.dispose();
    bio.dispose();
    super.dispose();
  }

  void choose(int value) {
    HapticFeedback.selectionClick();
    Sfx.instance.play(Sound.select);
    setState(() => color = value);
  }

  /// One picture to pick from, with a ring and a tick when chosen.
  Widget pictureTile(int index) {
    final duo = context.duo;
    final value = pictureValue(index);
    final selected = color == value;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Profile picture ${index + 1}',
      child: GestureDetector(
        onTap: () => choose(value),
        child: AnimatedScale(
          scale: selected ? 1.08 : 1,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutBack,
          child: Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: avatarColor(value),
              image: DecorationImage(
                image: avatarImage(avatarPictures[index], width: 160),
                fit: BoxFit.cover,
              ),
              border: Border.all(
                color: selected ? duo.text : Colors.transparent,
                width: 3,
              ),
            ),
            child: selected
                ? Align(
                    alignment: Alignment.bottomRight,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: duo.text,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 14,
                        color: duo.bg,
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  void save() {
    if (name.text.trim().isEmpty) {
      setState(() => nameError = 'Enter a name');
      return;
    }
    Navigator.pop(
      context,
      _ProfileEdit(name.text.trim(), bio.text.trim(), color),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: Text(
        'Edit profile',
        style: duoText(size: 22, weight: FontWeight.w900, color: duo.text),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            // Live preview of the chosen picture or colour.
            Center(
              child: ListenableBuilder(
                listenable: name,
                builder: (context, _) => Avatar(
                  name: name.text,
                  colorValue: color,
                  radius: 38,
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              style: duoFieldStyle(context),
              decoration: duoInput(
                context,
                label: 'Name',
                errorText: nameError,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: bio,
              maxLines: 3,
              maxLength: 160,
              style: duoFieldStyle(context),
              decoration: duoInput(context, label: 'About you (optional)'),
            ),
            const SizedBox(height: 8),
            Text(
              'PICTURE',
              style: duoText(
                size: 13,
                weight: FontWeight.w900,
                color: duo.muted,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 10,
              children: [
                for (var i = 0; i < avatarPictures.length; i++) pictureTile(i),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'COLOUR',
              style: duoText(
                size: 13,
                weight: FontWeight.w900,
                color: duo.muted,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final value in avatarColors)
                  GestureDetector(
                    onTap: () => choose(value),
                    child: AnimatedScale(
                      scale: color == value ? 1.12 : 1,
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: Color(value),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: color == value
                                ? duo.text
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: color == value
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 20,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            'CANCEL',
            style: duoText(
              size: 14,
              weight: FontWeight.w900,
              color: duo.muted,
              letterSpacing: 0.8,
            ),
          ),
        ),
        DuoButton(label: 'Save', dense: true, onPressed: save),
      ],
    );
  }
}

/// Shows your own friend code with copy and share buttons.
class FriendCodeCard extends StatelessWidget {
  const FriendCodeCard({super.key});

  @override
  Widget build(BuildContext context) => StreamBuilder<UserProfile?>(
    stream: Cloud.instance.profileStream(),
    builder: (context, snap) {
      final duo = context.duo;
      final accent = context.brandColor;
      final code = snap.data?.friendCode ?? '';
      final pretty = prettyFriendCode(code);
      final tint = Color.alphaBlend(
        accent.withValues(alpha: duo.dark ? 0.2 : 0.1),
        duo.card,
      );
      final edge = Color.alphaBlend(accent.withValues(alpha: 0.6), duo.card);
      final empty = code.isEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label(context, 'YOUR FRIEND CODE'),
          DuoSurface(
            color: tint,
            borderColor: edge,
            lipColor: edge,
            radius: 20,
            depth: 4,
            padding: const EdgeInsets.all(18),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      empty ? 'Creating your code…' : pretty,
                      style: duoText(
                        size: 34,
                        weight: FontWeight.w900,
                        color: accent,
                        letterSpacing: 4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Friends can add you with this code.',
                    textAlign: TextAlign.center,
                    style: duoText(
                      size: 14,
                      weight: FontWeight.w700,
                      color: duo.muted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DuoButton(
                          label: 'Copy',
                          icon: Icons.copy_rounded,
                          kind: DuoButtonKind.secondary,
                          dense: true,
                          expand: true,
                          sound: null,
                          onPressed: empty
                              ? () {}
                              : () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: pretty),
                                  );
                                  Sfx.instance.play(Sound.success);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Friend code copied.'),
                                      ),
                                    );
                                  }
                                },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DuoButton(
                          label: 'Share',
                          icon: Icons.ios_share_rounded,
                          dense: true,
                          expand: true,
                          onPressed: empty
                              ? () {}
                              : () => SharePlus.instance.share(
                                  ShareParams(
                                    text:
                                        'Add me on Outly! Open Outly, go to People, '
                                        'and send me a friend request with my code: $pretty',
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
        ],
      );
    },
  );
}
