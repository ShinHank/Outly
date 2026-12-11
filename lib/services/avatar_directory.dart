import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants.dart';
import '../models/cloud_models.dart';
import '../models/participant.dart';
import 'cloud.dart';

class AvatarDirectory extends ChangeNotifier {
  AvatarDirectory._();
  static final AvatarDirectory instance = AvatarDirectory._();

  final _friends = <String, int>{};
  int? _mine;
  bool _started = false;
  StreamSubscription<dynamic>? _authSub;
  StreamSubscription<List<Friend>>? _friendSub;
  StreamSubscription<UserProfile?>? _profileSub;

  int? get mine => _mine;

  int? friend(String uid) => uid.isEmpty ? null : _friends[uid];

  int? of(Participant person) =>
      person.id == hostId ? _mine : friend(person.uid);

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
