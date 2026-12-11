import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../models/cloud_models.dart';
import '../models/participant.dart';
import 'cloud.dart';

/// Keeps the profile pictures (and colours) of you and your friends in
/// memory, so lists and the shareable plan card can show them without each
/// one opening its own connection.
///
/// A person's avatar is one number (see `models/avatar.dart`): either a plain
/// colour or one of the bundled pictures.
class AvatarDirectory extends ChangeNotifier {
  AvatarDirectory._();
  static final AvatarDirectory instance = AvatarDirectory._();

  final _friends = <String, int>{};
  int? _mine;
  bool _started = false;
  StreamSubscription<dynamic>? _authSub;
  StreamSubscription<List<Friend>>? _friendSub;
  StreamSubscription<UserProfile?>? _profileSub;

  /// Your own avatar value, or null until it is known.
  int? get mine => _mine;

  /// A friend's avatar value, or null when [uid] is not a known friend.
  int? friend(String uid) => uid.isEmpty ? null : _friends[uid];

  /// The avatar value for a participant: you (the host) or a friend with the
  /// app. Null for someone who was only typed in by name.
  int? of(Participant person) =>
      person.id == hostId ? _mine : friend(person.uid);

  /// Starts listening. Safe to call from any widget, any number of times.
  void start() {
    if (_started) return;
    _started = true;
    try {
      _authSub = Cloud.instance.authChanges.listen((_) => _watch());
    } catch (_) {}
    _watch();
  }

  void _watch() {
    _friendSub?.cancel();
    _profileSub?.cancel();
    _friends.clear();
    _mine = null;
    if (!Cloud.instance.ready || Cloud.instance.user == null) {
      notifyListeners();
      return;
    }
    _friendSub = Cloud.instance.friends().listen((list) {
      _friends
        ..clear()
        ..addEntries(list.map((f) => MapEntry(f.uid, f.colorValue)));
      notifyListeners();
    }, onError: (_) {});
    _profileSub = Cloud.instance.profileStream().listen((profile) {
      _mine = profile?.colorValue;
      notifyListeners();
    }, onError: (_) {});
  }
}
