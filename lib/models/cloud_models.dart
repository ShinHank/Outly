import 'package:cloud_firestore/cloud_firestore.dart';

import 'expense.dart';
import 'gala.dart';

const inviteRoles = ['editor', 'member', 'viewer'];

const roleLabels = {
  'owner': 'Owner',
  'editor': 'Can edit',
  'member': 'Chat & location',
  'viewer': 'View only',
};

const roleHints = {
  'editor': 'Can change the plan, chat and share location.',
  'member': 'Can chat and share location, but not change the plan.',
  'viewer': 'Can see the plan and read the chat only.',
};

const rsvpValues = ['going', 'deciding', 'pass'];

const rsvpLabels = {
  'going': 'Going',
  'deciding': 'Deciding',
  'pass': 'Passed',
};

const friendCodeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const friendCodeLength = 6;

String normalizeFriendCode(String input) =>
    input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

String prettyFriendCode(String code) => code.length == friendCodeLength
    ? '${code.substring(0, 3)}-${code.substring(3)}'
    : code;

const avatarColors = [
  0xFF2E7D32,
  0xFF1565C0,
  0xFF6A1B9A,
  0xFFC62828,
  0xFFEF6C00,
  0xFF00838F,
  0xFF4E342E,
  0xFFAD1457,
];

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.displayName,
    required this.email,
    this.bio = '',
    this.colorValue = 0xFF2E7D32,
    this.friendCode = '',
  });
  final String uid;
  final String displayName;
  final String email;
  final String bio;
  final int colorValue;

  final String friendCode;

  factory UserProfile.fromDoc(
    String uid,
    Map<String, dynamic>? data,
    String fallbackEmail,
  ) {
    final d = data ?? const <String, dynamic>{};
    return UserProfile(
      uid: uid,
      displayName: d['displayName'] as String? ?? '',
      email: d['email'] as String? ?? fallbackEmail,
      bio: d['bio'] as String? ?? '',
      colorValue: (d['color'] as num?)?.toInt() ?? avatarColors.first,
      friendCode: d['friendCode'] as String? ?? '',
    );
  }
}

class Friend {
  const Friend({
    required this.uid,
    required this.name,
    required this.colorValue,
    required this.code,
  });
  final String uid;
  final String name;
  final int colorValue;
  final String code;

  factory Friend.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Friend(
      uid: doc.id,
      name: d['name'] as String? ?? 'Friend',
      colorValue: (d['color'] as num?)?.toInt() ?? avatarColors.first,
      code: d['code'] as String? ?? '',
    );
  }
}

class FriendRequest {
  const FriendRequest({
    required this.id,
    required this.fromUid,
    required this.toUid,
    required this.fromName,
    required this.fromColor,
    required this.fromCode,
    required this.toName,
    required this.toColor,
    this.status = 'pending',
  });
  final String id;
  final String fromUid;
  final String toUid;
  final String fromName;
  final int fromColor;
  final String fromCode;
  final String toName;
  final int toColor;

  final String status;

  bool get declined => status == 'declined';

  factory FriendRequest.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return FriendRequest(
      id: doc.id,
      fromUid: d['fromUid'] as String? ?? '',
      toUid: d['toUid'] as String? ?? '',
      fromName: d['fromName'] as String? ?? 'Someone',
      fromColor: (d['fromColor'] as num?)?.toInt() ?? avatarColors.first,
      fromCode: d['fromCode'] as String? ?? '',
      toName: d['toName'] as String? ?? 'Friend',
      toColor: (d['toColor'] as num?)?.toInt() ?? avatarColors.first,
      status: d['status'] as String? ?? 'pending',
    );
  }
}

class FriendRequestOutcome {
  const FriendRequestOutcome({required this.person, required this.nowFriends});
  final Friend person;

  final bool nowFriends;
}

class GroupMember {
  const GroupMember({
    required this.uid,
    required this.name,
    required this.role,
    required this.colorValue,
    this.rsvp = 'going',
  });
  final String uid;
  final String name;
  final String role;
  final int colorValue;

  final String rsvp;

  bool get isOwner => role == 'owner';

  factory GroupMember.fromMap(String uid, Map<String, dynamic> map) =>
      GroupMember(
        uid: uid,
        name: map['name'] as String? ?? 'Member',
        role: map['role'] as String? ?? 'viewer',
        colorValue: (map['color'] as num?)?.toInt() ?? avatarColors.first,
        rsvp: rsvpValues.contains(map['rsvp']) ? map['rsvp'] as String : 'going',
      );
}

class SharedGala {
  const SharedGala({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.data,
    required this.members,
    required this.updatedBy,
    required this.updatedAtMs,
    this.viaVote = false,
    this.identities = const {},
  });
  final String id;
  final String ownerId;
  final String name;
  final Map<String, dynamic> data;
  final List<GroupMember> members;
  final String updatedBy;
  final int updatedAtMs;

  final bool viaVote;

  final Map<String, GalaIdentity> identities;

  factory SharedGala.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final members = <GroupMember>[];
    ((d['members'] as Map?) ?? const {}).forEach((key, value) {
      members.add(
        GroupMember.fromMap(
          key as String,
          (value as Map).cast<String, dynamic>(),
        ),
      );
    });
    final identities = <String, GalaIdentity>{};
    ((d['idMap'] as Map?) ?? const {}).forEach((key, value) {
      if (value is Map) {
        identities[key.toString()] = GalaIdentity(
          uid: value['uid'] as String? ?? '',
          name: value['name'] as String? ?? '',
        );
      }
    });
    members.sort((a, b) {
      if (a.isOwner != b.isOwner) return a.isOwner ? -1 : 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return SharedGala(
      id: doc.id,
      ownerId: d['ownerId'] as String? ?? '',
      name: d['name'] as String? ?? '',
      data: ((d['data'] as Map?) ?? const {}).cast<String, dynamic>(),
      members: members,
      updatedBy: d['updatedBy'] as String? ?? '',
      updatedAtMs: (d['updatedAtMs'] as num?)?.toInt() ?? 0,
      viaVote: d['viaVote'] as bool? ?? false,
      identities: identities,
    );
  }

  static final _galaCache = Expando<Gala>();

  Gala toGala() => _galaCache[this] ??= Gala.fromJson(data);

  GroupMember? member(String? uid) {
    for (final m in members) {
      if (m.uid == uid) return m;
    }
    return null;
  }

  String roleOf(String? uid) => member(uid)?.role ?? '';
  String rsvpOf(String? uid) => member(uid)?.rsvp ?? 'going';

  int countRsvp(String rsvp) => members.where((m) => m.rsvp == rsvp).length;
  bool canEdit(String? uid) => const ['owner', 'editor'].contains(roleOf(uid));
  bool canPost(String? uid) =>
      const ['owner', 'editor', 'member'].contains(roleOf(uid));

  static const pollMinPeople = 3;

  static const pollShare = 0.6;

  bool get pollsOpen => members.length >= pollMinPeople;

  List<GroupMember> get voters =>
      members.where((m) => canPost(m.uid)).toList();

  int get votesNeeded => (voters.length * 3 + 4) ~/ 5;

  int yesVotes(PlacePoll p) =>
      voters.where((m) => p.votes[m.uid]?.yes == true).length;

  int noVotes(PlacePoll p) =>
      voters.where((m) => p.votes[m.uid]?.yes == false).length;

  bool isApproved(PlacePoll p) =>
      pollsOpen && voters.isNotEmpty && yesVotes(p) >= votesNeeded;

  bool cannotPass(PlacePoll p) => voters.length - noVotes(p) < votesNeeded;
}

class PollVote {
  const PollVote({required this.yes, this.at = 0});
  final bool yes;
  final int at;
}

class PlacePoll {
  const PlacePoll({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.website,
    required this.day,
    required this.startedBy,
    required this.startedByName,
    required this.votes,
    required this.status,
    required this.createdAt,
  });
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String website;
  final String day;
  final String startedBy;
  final String startedByName;
  final Map<String, PollVote> votes;
  final String status;
  final DateTime createdAt;

  bool get isOpen => status == 'open';

  factory PlacePoll.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final votes = <String, PollVote>{};
    ((d['votes'] as Map?) ?? const {}).forEach((key, value) {
      if (value is bool) {
        votes[key as String] = PollVote(yes: value);
      } else if (value is Map) {
        votes[key as String] = PollVote(
          yes: value['yes'] == true,
          at: (value['at'] as num?)?.toInt() ?? 0,
        );
      }
    });
    return PlacePoll(
      id: doc.id,
      name: d['name'] as String? ?? '',
      latitude: (d['lat'] as num?)?.toDouble() ?? 0,
      longitude: (d['lng'] as num?)?.toDouble() ?? 0,
      website: d['website'] as String? ?? '',
      day: d['day'] as String? ?? '',
      startedBy: d['startedBy'] as String? ?? d['proposedBy'] as String? ?? '',
      startedByName:
          d['startedByName'] as String? ??
          d['proposedByName'] as String? ??
          'Someone',
      votes: votes,
      status: d['status'] as String? ?? 'open',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

class GroupInvite {
  const GroupInvite({
    required this.id,
    required this.galaId,
    required this.galaName,
    required this.email,
    required this.role,
    required this.invitedByName,
    this.uid = '',
    this.inviteeName = '',
    this.status = 'pending',
  });
  final String id;
  final String galaId;
  final String galaName;
  final String email;
  final String role;
  final String invitedByName;

  final String uid;
  final String inviteeName;

  final String status;

  bool get declined => status == 'declined';
  String get label => inviteeName.isNotEmpty
      ? inviteeName
      : (email.isNotEmpty ? email : 'Friend');

  factory GroupInvite.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return GroupInvite(
      id: doc.id,
      galaId: d['galaId'] as String? ?? '',
      galaName: d['galaName'] as String? ?? '',
      email: d['email'] as String? ?? '',
      role: d['role'] as String? ?? 'viewer',
      invitedByName: d['invitedByName'] as String? ?? '',
      uid: d['uid'] as String? ?? '',
      inviteeName: d['inviteeName'] as String? ?? '',
      status: d['status'] as String? ?? 'pending',
    );
  }
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    required this.sentAt,
  });
  final String id;
  final String senderId;
  final String senderName;
  final String text;
  final DateTime sentAt;

  factory ChatMessage.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return ChatMessage(
      id: doc.id,
      senderId: d['senderId'] as String? ?? '',
      senderName: d['senderName'] as String? ?? '',
      text: d['text'] as String? ?? '',
      sentAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

class SharedLocation {
  const SharedLocation({
    required this.uid,
    required this.name,
    required this.colorValue,
    required this.latitude,
    required this.longitude,
    required this.updatedAt,
  });
  final String uid;
  final String name;
  final int colorValue;
  final double latitude;
  final double longitude;
  final DateTime updatedAt;

  factory SharedLocation.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return SharedLocation(
      uid: doc.id,
      name: d['name'] as String? ?? 'Member',
      colorValue: (d['color'] as num?)?.toInt() ?? avatarColors.first,
      latitude: (d['lat'] as num?)?.toDouble() ?? 0,
      longitude: (d['lng'] as num?)?.toDouble() ?? 0,
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}


class GalaIdentity {
  const GalaIdentity({required this.uid, required this.name});
  final String uid;
  final String name;
}

class Payment {
  const Payment({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.fromUid,
    required this.toUid,
    required this.amount,
    required this.status,
    required this.createdAtMs,
  });
  final String id;
  final String fromId;
  final String toId;
  final String fromUid;
  final String toUid;
  final double amount;
  final String status;
  final int createdAtMs;

  bool get pending => status == 'pending';
  bool get approved => status == 'approved';

  factory Payment.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Payment(
      id: doc.id,
      fromId: d['fromId'] as String? ?? '',
      toId: d['toId'] as String? ?? '',
      fromUid: d['fromUid'] as String? ?? '',
      toUid: d['toUid'] as String? ?? '',
      amount: (d['amount'] as num?)?.toDouble() ?? 0,
      status: d['status'] as String? ?? 'pending',
      createdAtMs: (d['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }

  Expense toExpense() => Expense(
    id: id,
    title: 'Payment',
    amount: amount,
    paidBy: fromId,
    splitWith: [toId],
    shares: {toId: amount},
  );
}

List<Expense> withPayments(List<Expense> expenses, List<Payment> payments) => [
  ...expenses,
  for (final p in payments)
    if (p.approved && p.amount > 0) p.toExpense(),
];
