import 'package:flutter/material.dart';

import '../models/avatar.dart';
import '../models/cloud_models.dart';
import '../services/cloud.dart';
import '../services/people.dart';
import '../theme/app_theme.dart';
import '../services/sfx.dart';
import 'common.dart';
import 'duo.dart';

/// Email and password sign-in / sign-up. Used on the Profile tab and inside
/// the group page when someone is not signed in yet.
class AuthForm extends StatefulWidget {
  const AuthForm({super.key});
  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  bool signUp = false;
  bool busy = false;
  bool hidePassword = true;
  String? error;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final mail = email.text.trim();
    if (signUp && name.text.trim().isEmpty) {
      setState(() => error = 'Enter your name.');
      return;
    }
    if (mail.isEmpty || password.text.isEmpty) {
      setState(() => error = 'Enter your email and password.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (signUp) {
        await Cloud.instance.signUp(
          name: name.text,
          email: mail,
          password: password.text,
        );
      } else {
        await Cloud.instance.signIn(mail, password.text);
      }
    } catch (e) {
      if (mounted) setState(() => error = Cloud.friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> google() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Cloud.instance.signInWithGoogle();
    } catch (e) {
      if (mounted) setState(() => error = Cloud.friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> forgot() async {
    final mail = email.text.trim();
    if (mail.isEmpty) {
      setState(() => error = 'Enter your email first, then tap this again.');
      return;
    }
    try {
      await Cloud.instance.resetPassword(mail);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Password reset email sent to $mail.')),
      );
    } catch (e) {
      if (mounted) setState(() => error = Cloud.friendlyAuthError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final duo = context.duo;
    final accent = context.brandColor;
    return DuoCard(
      padding: const EdgeInsets.all(20),
      sound: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DuoIconBadge(
                icon: signUp
                    ? Icons.person_add_alt_1_rounded
                    : Icons.login_rounded,
                color: accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  signUp ? 'Create your account' : 'Sign in',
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
          DuoButton(
            label: 'Continue with Google',
            kind: DuoButtonKind.secondary,
            expand: true,
            onPressed: busy ? () {} : google,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Container(height: 2, color: duo.border)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'OR',
                  style: duoText(
                    size: 12.5,
                    weight: FontWeight.w900,
                    color: duo.muted,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Expanded(child: Container(height: 2, color: duo.border)),
            ],
          ),
          const SizedBox(height: 14),
          if (signUp) ...[
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              style: duoFieldStyle(context),
              decoration: duoInput(context, label: 'Your name'),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            style: duoFieldStyle(context),
            decoration: duoInput(context, label: 'Email'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: password,
            obscureText: hidePassword,
            onSubmitted: (_) => busy ? null : submit(),
            style: duoFieldStyle(context),
            decoration: duoInput(
              context,
              label: 'Password',
              suffixIcon: IconButton(
                icon: Icon(
                  hidePassword
                      ? Icons.visibility_rounded
                      : Icons.visibility_off_rounded,
                  color: duo.muted,
                ),
                onPressed: () => setState(() => hidePassword = !hidePassword),
              ),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(
              error!,
              style: duoText(
                size: 13.5,
                weight: FontWeight.w800,
                color: Duo.red,
              ),
            ),
          ],
          const SizedBox(height: 18),
          DuoButton(
            label: busy
                ? 'Please wait…'
                : (signUp ? 'Create account' : 'Sign in'),
            expand: true,
            sound: busy ? null : Sound.tap,
            onPressed: busy ? () {} : submit,
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: busy
                ? null
                : () => setState(() {
                    signUp = !signUp;
                    error = null;
                  }),
            child: Text(
              signUp
                  ? 'I already have an account'
                  : 'New here? Create an account',
              style: duoText(
                size: 14.5,
                weight: FontWeight.w800,
                color: accent,
              ),
            ),
          ),
          if (!signUp)
            TextButton(
              onPressed: busy ? null : forgot,
              child: Text(
                'Forgot password?',
                style: duoText(
                  size: 14,
                  weight: FontWeight.w800,
                  color: duo.muted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Round avatar: the person's chosen picture, or their initial on their
/// chosen colour.
class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.name,
    required this.colorValue,
    this.radius = 20,
  });
  final String name;
  final int colorValue;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final asset = avatarAsset(colorValue);
    return CircleAvatar(
      radius: radius,
      backgroundColor: avatarColor(colorValue),
      foregroundImage: asset == null ? null : avatarImage(asset),
      child: asset != null
          ? null
          : Text(
              name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: radius * 0.85,
              ),
            ),
    );
  }
}

/// Your own avatar, kept in step with your profile (picture, colour, name)
/// wherever you appear in the app. Falls back to your initial when signed out.
class MeAvatar extends StatelessWidget {
  const MeAvatar({super.key, this.radius = 20});
  final double radius;

  @override
  Widget build(BuildContext context) {
    final cloud = Cloud.instance;
    if (!cloud.ready || cloud.user == null) {
      return Avatar(name: myName, colorValue: avatarColors.first, radius: radius);
    }
    return StreamBuilder<UserProfile?>(
      stream: cloud.profileStream(),
      builder: (context, snap) {
        final profile = snap.data;
        return Avatar(
          name: profile != null && profile.displayName.trim().isNotEmpty
              ? profile.displayName
              : myName,
          colorValue: profile?.colorValue ?? avatarColors.first,
          radius: radius,
        );
      },
    );
  }
}
