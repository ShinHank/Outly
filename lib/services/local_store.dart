import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/gala.dart';
import '../models/participant.dart';
import 'cloud.dart';

class LocalStore {
  Future<List<Gala>> galas() async {
    final prefs = await SharedPreferences.getInstance();
    return (jsonDecode(prefs.getString('galas') ?? '[]') as List)
        .map((item) => Gala.fromJson((item as Map).cast<String, dynamic>()))
        .toList();
  }

  List<Participant> _decode(String? raw) =>
      (jsonDecode(raw ?? '[]') as List)
          .map(
            (item) =>
                Participant.fromJson((item as Map).cast<String, dynamic>()),
          )
          .toList();

  /// Friends (people with the app) belong to the signed-in account and are
  /// stored per user id; manually added people stay on the device.
  String? get _friendsKey {
    final uid = Cloud.instance.uid;
    return uid == null || uid.isEmpty ? null : 'friends_$uid';
  }

  Future<List<Participant>> participants() async {
    final prefs = await SharedPreferences.getInstance();
    // Friends saved by older versions lived in this list; drop them so they
    // never show up without (or under the wrong) account.
    final manual = _decode(
      prefs.getString('participants'),
    ).where((p) => !p.hasApp).toList();
    final key = _friendsKey;
    final friends = key == null
        ? <Participant>[]
        : _decode(prefs.getString(key)).where((p) => p.hasApp).toList();
    return [...manual, ...friends];
  }

  Future<void> saveGalas(List<Gala> items) async =>
      (await SharedPreferences.getInstance()).setString(
        'galas',
        jsonEncode(items.map((item) => item.toJson()).toList()),
      );

  Future<void> saveParticipants(List<Participant> items) async {
    final prefs = await SharedPreferences.getInstance();
    String encode(Iterable<Participant> list) =>
        jsonEncode(list.map((item) => item.toJson()).toList());
    await prefs.setString(
      'participants',
      encode(items.where((p) => !p.hasApp)),
    );
    final key = _friendsKey;
    if (key != null) {
      await prefs.setString(key, encode(items.where((p) => p.hasApp)));
    }
  }
}
