import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The short sound effects the app can play (files in assets/sounds/).
enum Sound { tap, select, success, remove, pop }

/// Plays tiny UI sounds, Duolingo style. Every sound is preloaded in a small
/// pool so it fires instantly and can overlap with itself. If anything about
/// audio fails, the app just stays silent instead of crashing.
class Sfx {
  Sfx._();
  static final Sfx instance = Sfx._();

  static const _prefKey = 'sfx_enabled';

  /// Sound on/off. Listen to this to update a speaker icon.
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);

  final Map<Sound, AudioPool> _pools = {};
  Future<void>? _starting;

  /// Safe to call many times; only the first call does the work.
  Future<void> init() => _starting ??= _load();

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      enabled.value = prefs.getBool(_prefKey) ?? true;
    } catch (e) {
      debugPrint('[Outly] sfx prefs: $e');
    }
    for (final sound in Sound.values) {
      try {
        _pools[sound] = await AudioPool.create(
          source: AssetSource('sounds/${sound.name}.wav'),
          maxPlayers: sound == Sound.tap ? 4 : 2,
        );
      } catch (e) {
        debugPrint('[Outly] sfx ${sound.name}: $e');
      }
    }
  }

  void play(Sound sound) {
    if (!enabled.value) return;
    final pool = _pools[sound];
    if (pool == null) return;
    unawaited(() async {
      try {
        await pool.start();
      } catch (e) {
        debugPrint('[Outly] sfx play: $e');
      }
    }());
  }

  Future<void> setEnabled(bool value) async {
    enabled.value = value;
    if (value) play(Sound.pop);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, value);
    } catch (e) {
      debugPrint('[Outly] sfx save: $e');
    }
  }
}
