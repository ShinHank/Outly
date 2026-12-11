import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud.dart';

class LocationSharing extends ChangeNotifier {
  LocationSharing._();
  static final instance = LocationSharing._();

  static const maxDuration = Duration(hours: 12);

  static const heartbeat = Duration(minutes: 5);

  static const _distanceFilterMeters = 20;

  final Map<String, DateTime> _groups = {};
  bool starting = false;
  String? error;
  Position? last;

  StreamSubscription<Position>? _positions;
  Timer? _heartbeat;
  ({String name, int color})? _who;
  StreamSubscription<dynamic>? _authSub;
  String? _owner;

  bool isSharing(String galaId) => _groups.containsKey(galaId);
  bool get isSharingAny => _groups.isNotEmpty;

  String _prefsKey(String uid) => 'location_sharing_$uid';

  Future<void> attach() async {
    if (_authSub != null || !Cloud.instance.ready) return;
    _authSub = Cloud.instance.authChanges.listen((user) {
      if (user == null) {
        _halt();
        _groups.clear();
        _owner = null;
        notifyListeners();
      } else if (user.uid != _owner) {
        _restore(user.uid);
      }
    });
  }

  Future<void> _restore(String uid) async {
    _owner = uid;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey(uid));
      if (raw == null) return;
      final saved = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final now = DateTime.now();
      final wanted = <String, DateTime>{};
      saved.forEach((id, ms) {
        final started = DateTime.fromMillisecondsSinceEpoch((ms as num).toInt());
        if (now.difference(started) < maxDuration) wanted[id] = started;
      });
      if (wanted.isEmpty || !await _hasPermission(prompt: false)) {
        await _forget(uid, saved.keys);
        return;
      }
      _who = await Cloud.instance.identity();
      _groups
        ..clear()
        ..addAll(wanted);
      await _save();
      await _startStream();
      notifyListeners();
    } catch (e) {
      debugPrint('[Outly Sharing] could not resume: $e');
    }
  }

  Future<void> start(String galaId) async {
    if (isSharing(galaId) || starting) return;
    starting = true;
    error = null;
    notifyListeners();
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        error = 'Turn on location services on your phone first.';
        return;
      }
      if (!await _hasPermission(prompt: true)) return;
      _owner = Cloud.instance.uid;
      _who = await Cloud.instance.identity();
      final first = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      last = first;
      await _publishTo(galaId, first);
      _groups[galaId] = DateTime.now();
      await _save();
      await _startStream();
    } catch (e) {
      error = 'Could not start sharing: ${Cloud.friendlyAuthError(e)}';
      _groups.remove(galaId);
      if (_groups.isEmpty) _halt();
    } finally {
      starting = false;
      notifyListeners();
    }
  }

  Future<void> stop(String galaId) async {
    final was = _groups.remove(galaId) != null;
    if (_groups.isEmpty) _halt();
    notifyListeners();
    await _save();
    if (was) await Cloud.instance.stopSharingLocation(galaId);
  }

  Future<void> stopAll() async {
    final ids = _groups.keys.toList();
    _groups.clear();
    _halt();
    notifyListeners();
    await _save();
    for (final id in ids) {
      await Cloud.instance.stopSharingLocation(id);
    }
  }

  Future<bool> _hasPermission({required bool prompt}) async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && prompt) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      error = 'Location is blocked for Outly. Allow it in your phone settings.';
      return false;
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      error = 'Location permission was denied.';
      return false;
    }
    return true;
  }

  LocationSettings _settings() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: _distanceFilterMeters,
          foregroundNotificationConfig: const ForegroundNotificationConfig(
            notificationTitle: 'Outly is sharing your location',
            notificationText: 'Your group can see where you are. Open Outly to stop.',
            notificationChannelName: 'Location sharing',
            enableWakeLock: true,
            setOngoing: true,
          ),
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return AppleSettings(
          accuracy: LocationAccuracy.high,
          activityType: ActivityType.otherNavigation,
          distanceFilter: _distanceFilterMeters,
          pauseLocationUpdatesAutomatically: false,
          showBackgroundLocationIndicator: true,
          allowBackgroundLocationUpdates: true,
        );
      default:
        return const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: _distanceFilterMeters,
        );
    }
  }

  Future<void> _startStream() async {
    if (_groups.isEmpty) return;
    if (_positions == null) {
      _positions = Geolocator.getPositionStream(locationSettings: _settings()).listen(
        (p) {
          last = p;
          _publishAll(p);
        },
        onError: (Object e) {
          error = 'Lost your location signal.';
          notifyListeners();
        },
      );
    }
    _heartbeat ??= Timer.periodic(heartbeat, (_) {
      final p = last;
      if (p != null) _publishAll(p);
    });
  }

  void _halt() {
    _positions?.cancel();
    _positions = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    last = null;
  }

  Future<void> _publishAll(Position p) async {
    final now = DateTime.now();
    for (final id in _groups.keys.toList()) {
      if (now.difference(_groups[id] ?? now) >= maxDuration) {
        await stop(id);
        continue;
      }
      try {
        await _publishTo(id, p);
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied' || e.code == 'not-found') {
          _groups.remove(id);
          if (_groups.isEmpty) _halt();
          await _save();
          notifyListeners();
        } else {
          debugPrint('[Outly Sharing] publish failed: $e');
        }
      } catch (e) {
        debugPrint('[Outly Sharing] publish failed: $e');
      }
    }
  }

  Future<void> _publishTo(String galaId, Position p) {
    final who = _who!;
    return Cloud.instance.publishLocation(
      galaId,
      name: who.name,
      color: who.color,
      latitude: p.latitude,
      longitude: p.longitude,
    );
  }

  Future<void> _save() async {
    final uid = _owner;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_groups.isEmpty) {
        await prefs.remove(_prefsKey(uid));
      } else {
        await prefs.setString(
          _prefsKey(uid),
          jsonEncode({
            for (final e in _groups.entries) e.key: e.value.millisecondsSinceEpoch,
          }),
        );
      }
    } catch (e) {
      debugPrint('[Outly Sharing] could not save: $e');
    }
  }

  Future<void> _forget(String uid, Iterable<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey(uid));
    for (final id in ids) {
      await Cloud.instance.stopSharingLocation(id);
    }
  }
}
