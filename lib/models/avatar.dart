import 'package:flutter/material.dart';

/// Profile pictures people can pick instead of a plain colour.
///
/// A person's avatar is stored as one number, the same field that already
/// holds their colour and is already copied to friends, group members, chat
/// and shared locations. A picture is a number in a reserved range just above
/// the normal colours, so choosing one needs no other change to the data and
/// older colour profiles keep working as they are.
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
];

/// Background colour of each picture, used wherever only a colour can be
/// shown (names in chat, map pins while loading).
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
];

const _pictureBase = 0xFE000000;

/// The stored value that means "picture number [index]".
int pictureValue(int index) => _pictureBase + index;

/// Which picture a stored value stands for, or null for a normal colour.
int? pictureIndex(int value) {
  final index = value - _pictureBase;
  return index >= 0 && index < avatarPictures.length ? index : null;
}

/// Asset path of the picture for a stored value, or null for a colour.
String? avatarAsset(int value) {
  final index = pictureIndex(value);
  return index == null ? null : avatarPictures[index];
}

/// A colour to draw for any stored value. For a picture this is its backdrop.
Color avatarColor(int value) {
  final index = pictureIndex(value);
  return index == null ? Color(value) : _pictureBackdrops[index];
}

/// The picture as an image, decoded at [width] pixels so small avatars do
/// not keep a large bitmap in memory.
ImageProvider avatarImage(String asset, {int width = 192}) =>
    ResizeImage(AssetImage(asset), width: width);
