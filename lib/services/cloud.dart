import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../core/geo.dart';
import '../firebase_options.dart';
import '../models/cloud_models.dart';
import '../models/gala.dart';
import '../models/location.dart';
import '../models/participant.dart';

class FriendCodeException implements Exception {
  const FriendCodeException(this.message);
  final String message;
  @override
  String toString() => message;
}

class Cloud {
  Cloud._();
  static final instance = Cloud._();

  bool ready = false;
  String initError = '';

  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  User? get user => ready ? _auth.currentUser : null;
  String? get uid => user?.uid;
  bool get verified => user?.emailVerified ?? false;
  String get myEmail => (user?.email ?? '').trim().toLowerCase();

  Stream<User?> get authChanges =>
      ready ? _auth.userChanges() : Stream<User?>.value(null);

  Future<void> init() async {
    if (!DefaultFirebaseOptions.isConfigured) {
      initError =
          'Firebase is not set up yet. Run "flutterfire configure" and rebuild.';
      return;
    }
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      ready = true;
    } catch (e) {
      initError = 'Could not start Firebase: $e';
      debugPrint('[Outly Cloud] init failed: $e');
    }
  }

  Future<void> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = cred.user!;
    await user.updateDisplayName(name.trim());
    await _db.collection('users').doc(user.uid).set({
      'displayName': name.trim(),
      'email': email.trim().toLowerCase(),
      'bio': '',
      'color': avatarColors.first,
    });
    try {
      await ensureFriendCode();
    } catch (e) {
      debugPrint('[Outly Cloud] friend code failed: $e');
    }
    try {
      await user.sendEmailVerification();
    } catch (e) {
      debugPrint('[Outly Cloud] verification email failed: $e');
    }
  }

  Future<bool> signInWithGoogle() async {
    final provider = GoogleAuthProvider()
      ..addScope('email')
      ..setCustomParameters({'prompt': 'select_account'});
    final UserCredential cred;
    try {
      cred = await _auth.signInWithProvider(provider);
    } on FirebaseAuthException catch (e) {
      if (const [
        'canceled',
        'cancelled',
        'web-context-canceled',
        'web-context-cancelled',
        'popup-closed-by-user',
      ].contains(e.code)) {
        return false;
      }
      rethrow;
    }
    final user = cred.user;
    if (user == null) return false;
    final email = (user.email ?? '').trim().toLowerCase();
    var name = (user.displayName ?? '').trim();
    if (name.isEmpty) name = email.split('@').first;
    final ref = _db.collection('users').doc(user.uid);
    if (!(await ref.get()).exists) {
      await ref.set({
        'displayName': name,
        'email': email,
        'bio': '',
        'color': avatarColors.first,
      });
    }
    try {
      await ensureFriendCode();
    } catch (e) {
      debugPrint('[Outly Cloud] friend code failed: $e');
    }
    return true;
  }

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> signOut() => _auth.signOut();

  Future<void> resetPassword(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> resendVerification() async => user?.sendEmailVerification();

  Future<void> refreshUser() async {
    final current = user;
    if (current == null) return;
    await current.reload();
    await _auth.currentUser?.getIdToken(true);
  }

  static String _googleSetupHint(FirebaseAuthException e) {
    final text = '${e.code} ${e.message ?? ''}'.toLowerCase();
    if (text.contains('developer') ||
        text.contains('sha') ||
        text.contains('10:') ||
        text.contains('12500') ||
        text.contains('web-internal-error')) {
      return 'Google sign-in could not start. Add this build\'s SHA-1 and '
          'SHA-256 in Firebase (Project settings > Android app), then '
          'download google-services.json again. (${e.code})';
    }
    return '${e.message ?? 'Google sign-in failed.'} (${e.code})';
  }

  static String friendlyAuthError(Object e) {
    if (e is FriendCodeException) return e.message;
    if (e is FirebaseAuthException) {
      return switch (e.code) {
        'invalid-email' => 'That email address is not valid.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' => 'Wrong email or password.',
        'email-already-in-use' => 'An account with that email already exists.',
        'account-exists-with-different-credential' =>
          'An account with that email already exists. Sign in with your '
              'password instead.',
        'operation-not-allowed' =>
          'Google sign-in is not turned on yet. Enable it in the Firebase '
              'console under Authentication.',
        'weak-password' => 'Choose a password with at least 6 characters.',
        'network-request-failed' => 'No connection. Check your internet.',
        'too-many-requests' => 'Too many attempts. Try again in a moment.',
        'user-disabled' => 'This account has been disabled.',
        'missing-activity-for-provider-sign-in' ||
        'web-internal-error' ||
        'internal-error' ||
        'unknown' => _googleSetupHint(e),
        _ => e.message ?? 'Something went wrong (${e.code}).',
      };
    }
    if (e is FirebaseException && e.code == 'permission-denied') {
      return 'You do not have permission to do that.';
    }
    return 'Something went wrong: $e';
  }

  Stream<UserProfile?> profileStream() {
    final me = user;
    if (me == null) return Stream.value(null);
    return _db.collection('users').doc(me.uid).snapshots().map(
      (doc) => UserProfile.fromDoc(me.uid, doc.data(), me.email ?? ''),
    );
  }

  Future<({String name, int color})> _identity() async {
    final me = user!;
    int color = avatarColors.first;
    String name = (me.displayName ?? '').trim();
    try {
      final doc = await _db.collection('users').doc(me.uid).get();
      final d = doc.data();
      color = (d?['color'] as num?)?.toInt() ?? color;
      if (name.isEmpty) name = d?['displayName'] as String? ?? '';
    } catch (_) {}
    if (name.isEmpty) name = (me.email ?? 'Me').split('@').first;
    return (name: name, color: color);
  }

  Future<void> updateProfile({
    required String name,
    required String bio,
    required int color,
  }) async {
    final me = user!;
    await me.updateDisplayName(name.trim());
    await _db.collection('users').doc(me.uid).set({
      'displayName': name.trim(),
      'email': myEmail,
      'bio': bio.trim(),
      'color': color,
    }, SetOptions(merge: true));
    await _syncPublicProfile(name.trim(), color);
    try {
      final groups = await _db
          .collection('galas')
          .where('memberIds', arrayContains: me.uid)
          .get();
      for (final group in groups.docs) {
        final role = (group.data()['members']?[me.uid]?['role']) as String?;
        if (role == null) continue;
        await group.reference.update({
          'members.${me.uid}.name': name.trim(),
          'members.${me.uid}.color': color,
        });
      }
    } catch (e) {
      debugPrint('[Outly Cloud] member profile sync failed: $e');
    }
  }

  String _randomCode() {
    final rng = Random.secure();
    return String.fromCharCodes([
      for (var i = 0; i < friendCodeLength; i++)
        friendCodeAlphabet.codeUnitAt(rng.nextInt(friendCodeAlphabet.length)),
    ]);
  }

  Future<String> ensureFriendCode() async {
    final me = user;
    if (me == null) return '';
    final userRef = _db.collection('users').doc(me.uid);
    final existing = (await userRef.get()).data()?['friendCode'] as String?;
    final who = await _identity();
    if (existing != null && existing.isNotEmpty) {
      try {
        await _db.collection('friendCodes').doc(existing).set({
          'uid': me.uid,
          'name': who.name,
          'color': who.color,
        });
      } catch (_) {}
      return existing;
    }
    for (var attempt = 0; attempt < 8; attempt++) {
      final code = _randomCode();
      final ref = _db.collection('friendCodes').doc(code);
      final claimed = await _db.runTransaction<bool>((tx) async {
        final snap = await tx.get(ref);
        if (snap.exists) return false;
        tx.set(ref, {'uid': me.uid, 'name': who.name, 'color': who.color});
        return true;
      });
      if (claimed) {
        await userRef.set({'friendCode': code}, SetOptions(merge: true));
        return code;
      }
    }
    throw FirebaseException(
      plugin: 'cloud_firestore',
      code: 'code-unavailable',
      message: 'Could not create a friend code. Try again.',
    );
  }

  Future<void> _syncPublicProfile(String name, int color) async {
    final me = user;
    if (me == null) return;
    try {
      final code = (await _db.collection('users').doc(me.uid).get())
          .data()?['friendCode'] as String?;
      if (code != null && code.isNotEmpty) {
        await _db.collection('friendCodes').doc(code).set({
          'uid': me.uid,
          'name': name,
          'color': color,
        });
      }
      final mine = await _db
          .collection('users')
          .doc(me.uid)
          .collection('friends')
          .get();
      for (final friend in mine.docs) {
        try {
          await _db
              .collection('users')
              .doc(friend.id)
              .collection('friends')
              .doc(me.uid)
              .update({'name': name, 'color': color});
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[Outly Cloud] public profile sync failed: $e');
    }
  }

  CollectionReference<Map<String, dynamic>> _friends(String userId) =>
      _db.collection('users').doc(userId).collection('friends');

  Stream<List<Friend>> friends() {
    final me = uid;
    if (me == null) return Stream.value(const []);
    return _friends(me).snapshots().map((snap) {
      final list = snap.docs.map(Friend.fromDoc).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }

  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection('friendRequests');

  String _requestId(String fromUid, String toUid) => '${fromUid}_$toUid';

  Stream<List<FriendRequest>> incomingFriendRequests() {
    final me = uid;
    if (me == null) return Stream.value(const []);
    return _requests.where('toUid', isEqualTo: me).snapshots().map(
      (snap) => snap.docs
          .map(FriendRequest.fromDoc)
          .where((r) => !r.declined)
          .toList(),
    );
  }

  Stream<List<FriendRequest>> outgoingFriendRequests() {
    final me = uid;
    if (me == null) return Stream.value(const []);
    return _requests
        .where('fromUid', isEqualTo: me)
        .snapshots()
        .map((snap) => snap.docs.map(FriendRequest.fromDoc).toList());
  }

  Future<FriendRequestOutcome> sendFriendRequest(String rawCode) async {
    final me = user;
    if (me == null) throw const FriendCodeException('Sign in first.');
    final code = normalizeFriendCode(rawCode);
    if (code.length != friendCodeLength) {
      throw const FriendCodeException('A friend code has 6 letters or numbers.');
    }
    final found = await _db.collection('friendCodes').doc(code).get();
    final data = found.data();
    final friendUid = (data?['uid'] as String?) ?? '';
    if (!found.exists || data == null || friendUid.isEmpty) {
      throw const FriendCodeException('No one has that friend code.');
    }
    if (friendUid == me.uid) {
      throw const FriendCodeException('That is your own friend code.');
    }
    final friendName = data['name'] as String? ?? 'Friend';
    final friendColor = (data['color'] as num?)?.toInt() ?? avatarColors.first;
    final person = Friend(
      uid: friendUid,
      name: friendName,
      colorValue: friendColor,
      code: code,
    );

    if ((await _friends(me.uid).doc(friendUid).get()).exists) {
      throw FriendCodeException('You are already friends with $friendName.');
    }

    final theirs = await _requests.doc(_requestId(friendUid, me.uid)).get();
    if (theirs.exists && !FriendRequest.fromDoc(theirs).declined) {
      await acceptFriendRequest(FriendRequest.fromDoc(theirs));
      return FriendRequestOutcome(person: person, nowFriends: true);
    }

    final mine = _requests.doc(_requestId(me.uid, friendUid));
    if ((await mine.get()).exists) {
      throw FriendCodeException('You already sent $friendName a request.');
    }
    final who = await _identity();
    final myCode = (await _db.collection('users').doc(me.uid).get())
            .data()?['friendCode'] as String? ??
        '';
    await mine.set({
      'fromUid': me.uid,
      'toUid': friendUid,
      'fromName': who.name,
      'fromColor': who.color,
      'fromCode': myCode,
      'toName': friendName,
      'toColor': friendColor,
      'status': 'pending',
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
    return FriendRequestOutcome(person: person, nowFriends: false);
  }

  Future<void> acceptFriendRequest(FriendRequest request) async {
    final me = user;
    if (me == null) throw const FriendCodeException('Sign in first.');
    final who = await _identity();
    final myCode = (await _db.collection('users').doc(me.uid).get())
            .data()?['friendCode'] as String? ??
        '';
    final now = DateTime.now().millisecondsSinceEpoch;
    final batch = _db.batch();
    batch.set(_friends(me.uid).doc(request.fromUid), {
      'name': request.fromName,
      'color': request.fromColor,
      'code': request.fromCode,
      'addedAtMs': now,
    });
    batch.set(_friends(request.fromUid).doc(me.uid), {
      'name': who.name,
      'color': who.color,
      'code': myCode,
      'addedAtMs': now,
    });
    batch.delete(_requests.doc(request.id));
    final crossed = _requests.doc(_requestId(me.uid, request.fromUid));
    if ((await crossed.get()).exists) batch.delete(crossed);
    await batch.commit();
  }

  Future<void> declineFriendRequest(FriendRequest request) =>
      _requests.doc(request.id).update({'status': 'declined'});

  Future<void> cancelFriendRequest(FriendRequest request) =>
      _requests.doc(request.id).delete();

  Future<void> removeFriend(String friendUid) async {
    final me = uid;
    if (me == null) return;
    await _friends(me).doc(friendUid).delete();
    try {
      await _friends(friendUid).doc(me).delete();
    } catch (e) {
      debugPrint('[Outly Cloud] reverse unfriend failed: $e');
    }
  }

  DocumentReference<Map<String, dynamic>> _gala(String id) =>
      _db.collection('galas').doc(id);

  Map<String, dynamic> _galaData(Gala gala) =>
      {...gala.toJson(), 'thumbnail': ''};

  Stream<List<SharedGala>> myGroups() {
    final me = uid;
    if (me == null) return Stream.value(const []);
    return _db
        .collection('galas')
        .where('memberIds', arrayContains: me)
        .snapshots()
        .map((snap) => snap.docs.map(SharedGala.fromDoc).toList());
  }

  Stream<SharedGala?> group(String galaId) => _gala(
    galaId,
  ).snapshots().map((doc) => doc.exists ? SharedGala.fromDoc(doc) : null);

  Future<void> startGroup(Gala gala) async {
    final me = user!;
    final who = await _identity();
    await _gala(gala.id).set({
      'ownerId': me.uid,
      'name': gala.name,
      'data': _galaData(gala),
      'memberIds': [me.uid],
      'members': {
        me.uid: {
          'name': who.name,
          'color': who.color,
          'role': 'owner',
          'rsvp': 'going',
        },
      },
      'updatedBy': me.uid,
      'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> syncGala(Gala gala) async {
    final me = uid;
    if (me == null) return;
    try {
      await _gala(gala.id).update({
        'name': gala.name,
        'data': _galaData(gala),
        'updatedBy': me,
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
        'viaVote': false,
      });
    } on FirebaseException catch (e) {
      if (e.code != 'not-found' && e.code != 'permission-denied') {
        debugPrint('[Outly Cloud] sync failed: ${e.code}');
      }
    } catch (e) {
      debugPrint('[Outly Cloud] sync failed: $e');
    }
  }

  CollectionReference<Map<String, dynamic>> _payments(String galaId) =>
      _gala(galaId).collection('payments');

  Stream<List<Payment>> payments(String galaId) {
    if (!ready || uid == null) return Stream.value(const []);
    return _payments(galaId)
        .snapshots()
        .map((snap) => snap.docs.map(Payment.fromDoc).toList())
        .handleError((Object e) => debugPrint('[Outly Cloud] payments: $e'));
  }

  Future<void> requestPayment(
    String galaId, {
    required String fromId,
    required String toId,
    required String toUid,
    required double amount,
  }) async {
    final me = uid;
    if (me == null) return;
    await _payments(galaId).add({
      'fromId': fromId,
      'toId': toId,
      'fromUid': me,
      'toUid': toUid,
      'amount': amount,
      'status': 'pending',
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> recordReceived(
    String galaId, {
    required String fromId,
    required String toId,
    required String fromUid,
    required double amount,
  }) async {
    final me = uid;
    if (me == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _payments(galaId).add({
      'fromId': fromId,
      'toId': toId,
      'fromUid': fromUid,
      'toUid': me,
      'amount': amount,
      'status': 'approved',
      'createdAtMs': now,
      'decidedAtMs': now,
    });
  }

  Future<void> decidePayment(
    String galaId,
    String paymentId, {
    required bool approve,
  }) => _payments(galaId).doc(paymentId).update({
    'status': approve ? 'approved' : 'declined',
    'decidedAtMs': DateTime.now().millisecondsSinceEpoch,
  });

  Future<void> cancelPayment(String galaId, String paymentId) =>
      _payments(galaId).doc(paymentId).delete();

  Future<void> syncIdentities(Gala gala, List<Participant> people) async {
    final me = uid;
    if (me == null || !ready) return;
    final who = await _identity();
    final map = <String, dynamic>{
      hostId: {'uid': me, 'name': who.name},
      for (final p in people)
        if (p.hasApp && gala.participantIds.contains(p.id))
          p.id: {'uid': p.uid, 'name': p.name},
    };
    try {
      await _gala(gala.id).update({'idMap': map});
    } on FirebaseException catch (e) {
      if (e.code != 'not-found' && e.code != 'permission-denied') {
        debugPrint('[Outly Cloud] identity sync failed: ${e.code}');
      }
    }
  }

  Future<void> stopGroup(String galaId) async {
    final ref = _gala(galaId);
    for (final name in const ['messages', 'locations', 'placeVotes', 'payments']) {
      while (true) {
        final snap = await ref.collection(name).limit(400).get();
        if (snap.docs.isEmpty) break;
        final batch = _db.batch();
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
        }
        await batch.commit();
      }
    }
    final invites = await _db
        .collection('invites')
        .where('galaId', isEqualTo: galaId)
        .where('invitedBy', isEqualTo: uid)
        .get();
    for (final doc in invites.docs) {
      await doc.reference.delete();
    }
    await ref.delete();
  }

  Future<void> stopGroupQuietly(String galaId) async {
    if (uid == null) return;
    try {
      final doc = await _gala(galaId).get();
      if (doc.exists && doc.data()?['ownerId'] == uid) await stopGroup(galaId);
    } catch (e) {
      debugPrint('[Outly Cloud] stopGroup failed: $e');
    }
  }

  Future<void> setRole(String galaId, GroupMember member, String role) =>
      _gala(galaId).update({'members.${member.uid}.role': role});

  Future<void> setRsvp(String galaId, String rsvp) async {
    final me = uid;
    if (me == null) return;
    await _gala(galaId).update({'members.$me.rsvp': rsvp});
  }

  Future<void> removeMember(String galaId, String memberUid) async {
    await _gala(galaId).update({
      'memberIds': FieldValue.arrayRemove([memberUid]),
      'members.$memberUid': FieldValue.delete(),
    });
  }

  String _inviteId(String galaId, String email) =>
      '${galaId}_${email.trim().toLowerCase()}';

  String _friendInviteId(String galaId, String friendUid) =>
      '${galaId}_uid_$friendUid';

  Future<void> invite({
    required SharedGala gala,
    required String email,
    required String role,
  }) async {
    final me = user!;
    final clean = email.trim().toLowerCase();
    final who = await _identity();
    await _db.collection('invites').doc(_inviteId(gala.id, clean)).set({
      'galaId': gala.id,
      'galaName': gala.name,
      'email': clean,
      'uid': '',
      'role': role,
      'status': 'pending',
      'invitedBy': me.uid,
      'invitedByName': who.name,
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> inviteFriend({
    required SharedGala gala,
    required Friend friend,
    required String role,
  }) => _writeFriendInvite(
    galaId: gala.id,
    galaName: gala.name,
    friendUid: friend.uid,
    friendName: friend.name,
    role: role,
  );

  Future<void> _writeFriendInvite({
    required String galaId,
    required String galaName,
    required String friendUid,
    required String friendName,
    required String role,
  }) async {
    final me = user!;
    final who = await _identity();
    await _db.collection('invites').doc(_friendInviteId(galaId, friendUid)).set({
      'galaId': galaId,
      'galaName': galaName,
      'email': '',
      'uid': friendUid,
      'inviteeName': friendName,
      'role': role,
      'status': 'pending',
      'invitedBy': me.uid,
      'invitedByName': who.name,
      'createdAtMs': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<int> syncGroupPeople(Gala gala, List<Participant> people) async {
    final me = uid;
    if (me == null || !ready) return 0;
    var sent = 0;
    try {
      final myEmail = (user?.email ?? '').trim().toLowerCase();
      final onList = <String>{};
      final offList = <String>{};
      final names = <String, String>{};
      final emailOn = <String, String>{};
      final emailOff = <String>{};
      for (final p in people) {
        final onGala = gala.participantIds.contains(p.id);
        if (!p.hasApp) {
          final email = p.email.trim().toLowerCase();
          if (email.isEmpty || email == myEmail) continue;
          if (onGala) {
            emailOn[email] = p.name;
          } else {
            emailOff.add(email);
          }
          continue;
        }
        if (p.uid == me) continue;
        names[p.uid] = p.name;
        (onGala ? onList : offList).add(p.uid);
      }

      var snap = await _gala(gala.id).get();
      if (snap.exists && snap.data()?['ownerId'] != me) return 0;
      if (!snap.exists) {
        if (onList.isEmpty && emailOn.isEmpty) return 0;
        await startGroup(gala);
        snap = await _gala(gala.id).get();
      }
      final members = ((snap.data()?['memberIds'] as List?) ?? const [])
          .cast<String>()
          .toSet();
      final invites = await invitesForGala(gala.id).first;
      final invitedUids = {for (final i in invites) i.uid};
      final invitedEmails = {
        for (final i in invites) i.email.trim().toLowerCase(),
      };

      for (final friendUid in onList) {
        if (members.contains(friendUid) || invitedUids.contains(friendUid)) {
          continue;
        }
        await _writeFriendInvite(
          galaId: gala.id,
          galaName: gala.name,
          friendUid: friendUid,
          friendName: names[friendUid] ?? '',
          role: 'member',
        );
        sent++;
      }
      for (final entry in emailOn.entries) {
        if (invitedEmails.contains(entry.key)) continue;
        final who = await _identity();
        await _db.collection('invites').doc(_inviteId(gala.id, entry.key)).set({
          'galaId': gala.id,
          'galaName': gala.name,
          'email': entry.key,
          'uid': '',
          'inviteeName': entry.value,
          'role': 'member',
          'status': 'pending',
          'invitedBy': me,
          'invitedByName': who.name,
          'createdAtMs': DateTime.now().millisecondsSinceEpoch,
        });
        sent++;
      }
      for (final friendUid in offList) {
        if (members.contains(friendUid)) {
          await removeMember(gala.id, friendUid);
        }
        for (final i in invites) {
          if (i.uid == friendUid) await cancelInvite(i);
        }
      }
      for (final email in emailOff) {
        for (final i in invites) {
          if (i.email.trim().toLowerCase() == email && !i.declined) {
            await cancelInvite(i);
          }
        }
      }
    } catch (e) {
      debugPrint('[Outly Cloud] group people sync failed: $e');
    }
    return sent;
  }

  Stream<List<GroupInvite>> invitesForGala(String galaId) => _db
      .collection('invites')
      .where('galaId', isEqualTo: galaId)
      .where('invitedBy', isEqualTo: uid)
      .snapshots()
      .map((snap) => snap.docs.map(GroupInvite.fromDoc).toList());

  Stream<List<GroupInvite>> myInvites() {
    final me = uid;
    if (user == null || me == null) return Stream.value(const []);
    final byUid = _db.collection('invites').where('uid', isEqualTo: me);
    final byEmail = (verified && myEmail.isNotEmpty)
        ? _db.collection('invites').where('email', isEqualTo: myEmail)
        : null;

    late StreamController<List<GroupInvite>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subUid;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subEmail;
    var fromUid = <GroupInvite>[];
    var fromEmail = <GroupInvite>[];
    void emit() {
      final seen = <String>{};
      final all = <GroupInvite>[];
      for (final invite in [...fromUid, ...fromEmail]) {
        if (invite.declined || !seen.add(invite.id)) continue;
        all.add(invite);
      }
      if (!controller.isClosed) controller.add(all);
    }

    controller = StreamController<List<GroupInvite>>(
      onListen: () {
        subUid = byUid.snapshots().listen((snap) {
          fromUid = snap.docs.map(GroupInvite.fromDoc).toList();
          emit();
        }, onError: controller.addError);
        subEmail = byEmail?.snapshots().listen((snap) {
          fromEmail = snap.docs.map(GroupInvite.fromDoc).toList();
          emit();
        }, onError: controller.addError);
      },
      onCancel: () async {
        await subUid?.cancel();
        await subEmail?.cancel();
      },
    );
    return controller.stream;
  }

  Future<void> cancelInvite(GroupInvite invite) =>
      _db.collection('invites').doc(invite.id).delete();

  Future<void> declineInvite(GroupInvite invite) =>
      _db.collection('invites').doc(invite.id).update({'status': 'declined'});

  Future<void> acceptInvite(GroupInvite invite, {String rsvp = 'going'}) async {
    final me = user!;
    final who = await _identity();
    final batch = _db.batch();
    batch.update(_gala(invite.galaId), {
      'memberIds': FieldValue.arrayUnion([me.uid]),
      'members.${me.uid}': {
        'name': who.name,
        'color': who.color,
        'role': invite.role,
        'rsvp': rsvpValues.contains(rsvp) ? rsvp : 'going',
      },
    });
    batch.delete(_db.collection('invites').doc(invite.id));
    await batch.commit();
  }

  CollectionReference<Map<String, dynamic>> _messages(String galaId) =>
      _gala(galaId).collection('messages');

  Stream<List<ChatMessage>> messages(String galaId) => _messages(galaId)
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots()
      .map((snap) => snap.docs.map(ChatMessage.fromDoc).toList());

  Future<void> sendMessage(String galaId, String text) async {
    final me = user!;
    final who = await _identity();
    await _messages(galaId).add({
      'senderId': me.uid,
      'senderName': who.name,
      'text': text.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteMessage(String galaId, ChatMessage message) =>
      _messages(galaId).doc(message.id).delete();

  CollectionReference<Map<String, dynamic>> _locations(String galaId) =>
      _gala(galaId).collection('locations');

  Stream<List<SharedLocation>> locations(String galaId) => _locations(
    galaId,
  ).snapshots().map((snap) => snap.docs.map(SharedLocation.fromDoc).toList());

  Future<({String name, int color})> identity() => _identity();

  Future<void> publishLocation(
    String galaId, {
    required String name,
    required int color,
    required double latitude,
    required double longitude,
  }) => _locations(galaId).doc(uid).set({
    'name': name,
    'color': color,
    'lat': latitude,
    'lng': longitude,
    'updatedAt': FieldValue.serverTimestamp(),
  });

  Future<void> stopSharingLocation(String galaId) async {
    final me = uid;
    if (me == null) return;
    try {
      await _locations(galaId).doc(me).delete();
    } catch (e) {
      debugPrint('[Outly Cloud] stop sharing failed: $e');
    }
  }

  CollectionReference<Map<String, dynamic>> _placePolls(String galaId) =>
      _gala(galaId).collection('placeVotes');

  Stream<List<PlacePoll>> placePolls(String galaId) => _placePolls(
    galaId,
  ).where('status', isEqualTo: 'open').snapshots().map((snap) {
    final list = snap.docs.map(PlacePoll.fromDoc).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return list;
  });

  Map<String, dynamic> _voteJson(bool yes) => {
    'yes': yes,
    'at': DateTime.now().millisecondsSinceEpoch,
  };

  Future<void> startPlacePoll(
    String galaId, {
    required String name,
    required double latitude,
    required double longitude,
    String website = '',
    String day = '',
  }) async {
    if (latitude.abs() > 90 ||
        longitude.abs() > 180 ||
        (latitude == 0 && longitude == 0)) {
      throw const FriendCodeException('That place has no valid location.');
    }
    final me = user!;
    final who = await _identity();
    await _placePolls(galaId).add({
      'name': name,
      'lat': latitude,
      'lng': longitude,
      'website': website,
      'day': day,
      'startedBy': me.uid,
      'startedByName': who.name,
      'votes': {me.uid: _voteJson(true)},
      'status': 'open',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> castPollVote(
    String galaId,
    String pollId,
    bool yes,
  ) async {
    final me = uid;
    if (me == null) return;
    await _placePolls(galaId).doc(pollId).update({
      'votes.$me': _voteJson(yes),
    });
  }

  Future<void> removePlacePoll(String galaId, String pollId) =>
      _placePolls(galaId).doc(pollId).delete();

  Future<bool> applyPlacePoll(String galaId, String pollId) async {
    final me = uid;
    if (me == null) return false;
    final galaRef = _gala(galaId);
    final pollRef = _placePolls(galaId).doc(pollId);
    return _db.runTransaction<bool>((tx) async {
      final galaDoc = await tx.get(galaRef);
      final pollDoc = await tx.get(pollRef);
      if (!galaDoc.exists || !pollDoc.exists) return false;
      final group = SharedGala.fromDoc(galaDoc);
      final poll = PlacePoll.fromDoc(pollDoc);
      if (!poll.isOpen || !group.isApproved(poll)) return false;

      final gala = group.toGala();
      final stops = gala.locations.isNotEmpty ? gala.locations : gala.places;
      final already = stops.any(
        (s) =>
            distanceKm(s.latitude, s.longitude, poll.latitude, poll.longitude) <
            0.05,
      );
      final day = gala.isMultiDay ? poll.day : '';
      final data = {...group.data};
      if (!already) {
        final stored = group.data['locations'];
        final existing = gala.locations.isNotEmpty && stored is List
            ? List<dynamic>.from(stored)
            : stops.map((s) => s.toJson()).toList();
        data['locations'] = [
          ...existing,
          GalaLocation(
            name: poll.name,
            latitude: poll.latitude,
            longitude: poll.longitude,
            website: poll.website,
            date: day,
          ).toJson(),
        ];
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      tx.update(galaRef, {
        'data': data,
        'updatedBy': me,
        'updatedAtMs': now,
        'viaVote': true,
      });
      tx.update(pollRef, {
        'status': 'added',
        'addedAtMs': now,
        'addedDay': day,
      });
      return true;
    });
  }
}
