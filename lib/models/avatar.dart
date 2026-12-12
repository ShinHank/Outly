import 'package:flutter/material.dart';

const avatarPictures = [
  'assets/avatars/avatar_01.jpg',
  'assets/avatars/avatar_02.jpg',
  'assets/avatars/avatar_03.jpg',
  'assets/avatars/avatar_04.jpg',
  'assets/avatars/avatar_05.jpg',
  'assets/avatars/avatar_06.jpg',
  'assets/avatars/avatar_07.jpg',
  'assets/avatars/avatar_08.jpg',
  'assets/avatars/avatar_09.jpg',
  'assets/avatars/avatar_10.jpg',
  'assets/avatars/avatar_11.jpg',
  'assets/avatars/avatar_12.jpg',
  'assets/avatars/avatar_13.jpg',
  'assets/avatars/avatar_14.jpg',
  'assets/avatars/avatar_15.jpg',
  'assets/avatars/avatar_16.jpg',
  'assets/avatars/avatar_17.jpg',
  'assets/avatars/avatar_18.jpg',
  'assets/avatars/avatar_19.jpg',
  'assets/avatars/avatar_20.jpg',
];

const _pictureBackdrops = [
  Color(0xFF216A23),
  Color(0xFF216A23),
  Color(0xFF216A23),
  Color(0xFFC3185C),
  Color(0xFFC3185C),
  Color(0xFFC3185C),
  Color(0xFF1BAFF5),
  Color(0xFF1BAFF5),
  Color(0xFF1BAFF5),
  Color(0xFF1BAFF5),
  Color(0xFF216A23),
  Color(0xFFC3185C),
  Color(0xFF1BAFF5),
  Color(0xFFC3185C),
  Color(0xFF216A23),
  Color(0xFF216A23),
  Color(0xFFC3185C),
  Color(0xFF1BAFF5),
  Color(0xFFC3185C),
  Color(0xFF1BAFF5),
];

const _pictureBase = 0xFE000000;

int pictureValue(int index) => _pictureBase + index;

int? pictureIndex(int value) {
  final index = value - _pictureBase;
  return index >= 0 && index < avatarPictures.length ? index : null;
}

String? avatarAsset(int value) {
  final index = pictureIndex(value);
  return index == null ? null : avatarPictures[index];
}

Color avatarColor(int value) {
  final index = pictureIndex(value);
  return index == null ? Color(value) : _pictureBackdrops[index];
}

ImageProvider avatarImage(String asset, {int width = 192}) =>
    ResizeImage(AssetImage(asset), width: width);
