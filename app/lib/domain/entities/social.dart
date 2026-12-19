import 'package:jhumka_gira_re/core/enum_wire.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:meta/meta.dart';

/// F9 (docs/API.md, `getSocial` and `getShare`): friends, their rounded
/// positions, lost-item searches shared with them and the chat about each.

/// The caller's side of a friendship: asked, being asked, or accepted.
enum FriendState { requested, incoming, friends }

List<Object?> _list(Json json, String key) => switch (json[key]) {
  null => const [],
  final List<Object?> v => v,
  final v => throw FormatException('Expected a list at "$key"', v),
};

/// FR-9.1: the name friends see, the friend code to give them, and whether
/// this phone shares its position (FR-9.3).
@immutable
class SocialProfile with ValueEquality {
  const SocialProfile({
    required this.name,
    required this.code,
    required this.sharing,
  });

  factory SocialProfile.fromJson(Json json) => SocialProfile(
    name: json.str('name'),
    code: json.str('code'),
    sharing: json.boolOr('sharing', fallback: false),
  );

  final String name;
  final String code;
  final bool sharing;

  @override
  List<Object?> get props => [name, code, sharing];
}

/// A friend's last shared position, rounded to about 110 m (BR-11).
@immutable
class FriendLocation with ValueEquality {
  const FriendLocation({
    required this.lat,
    required this.lng,
    required this.at,
  });

  factory FriendLocation.fromJson(Json json) => FriendLocation(
    lat: json.number('lat'),
    lng: json.number('lng'),
    at: json.date('at'),
  );

  final double lat;
  final double lng;
  final DateTime at;

  GeoPoint get geo => (lat: lat, lng: lng);

  @override
  List<Object?> get props => [lat, lng, at];
}

@immutable
class Friend with ValueEquality {
  const Friend({
    required this.id,
    required this.name,
    required this.state,
    this.location,
  });

  factory Friend.fromJson(Json json) => Friend(
    id: json.str('id'),
    name: json.str('name'),
    state: enumFromWire(FriendState.values, json['state']),
    location: switch (json['location']) {
      final Json l => FriendLocation.fromJson(l),
      _ => null,
    },
  );

  final String id;
  final String name;
  final FriendState state;

  /// Null unless they are accepted friends who share (BR-11).
  final FriendLocation? location;

  @override
  List<Object?> get props => [id, name, state, location];
}

/// A shared search in the caller's list.
@immutable
class ShareSummary with ValueEquality {
  const ShareSummary({
    required this.id,
    required this.itemName,
    required this.withName,
    required this.mine,
    required this.createdAt,
  });

  factory ShareSummary.fromJson(Json json) => ShareSummary(
    id: json.str('id'),
    itemName: json.str('itemName'),
    withName: json.str('withName'),
    mine: json.boolOr('mine', fallback: false),
    createdAt: json.date('createdAt'),
  );

  final String id;
  final String itemName;

  /// The other participant.
  final String withName;

  /// True when the caller shared it (asked for help).
  final bool mine;
  final DateTime createdAt;

  @override
  List<Object?> get props => [id, itemName, withName, mine, createdAt];
}

/// Everything the Friends screen shows (`getSocial`).
@immutable
class SocialOverview with ValueEquality {
  const SocialOverview({
    this.profile,
    this.friends = const [],
    this.shares = const [],
  });

  factory SocialOverview.fromJson(Json json) => SocialOverview(
    profile: switch (json['profile']) {
      final Json p => SocialProfile.fromJson(p),
      _ => null,
    },
    friends: [
      for (final f in _list(json, 'friends')) Friend.fromJson(f! as Json),
    ],
    shares: [
      for (final s in _list(json, 'shares')) ShareSummary.fromJson(s! as Json),
    ],
  );

  /// Null until the user picks a name (FR-9.1).
  final SocialProfile? profile;
  final List<Friend> friends;
  final List<ShareSummary> shares;

  /// Requests waiting for the caller's answer (the Home badge).
  int get incomingCount =>
      friends.where((f) => f.state == FriendState.incoming).length;

  @override
  List<Object?> get props => [profile, friends, shares];
}

/// FR-9.5: what a friend sees of a lost item: the window, its path and the
/// most likely places (built by `buildShareSnapshot`).
@immutable
class ShareSnapshot with ValueEquality {
  const ShareSnapshot({
    required this.itemName,
    required this.windowStart,
    required this.windowEnd,
    this.path = const [],
    this.places = const [],
  });

  factory ShareSnapshot.fromJson(Json json) => ShareSnapshot(
    itemName: json.str('itemName'),
    windowStart: json.date('windowStart'),
    windowEnd: json.date('windowEnd'),
    path: [
      for (final p in _list(json, 'path'))
        (lat: (p! as Json).number('lat'), lng: (p as Json).number('lng')),
    ],
    places: [
      for (final p in _list(json, 'places'))
        PlaceCandidate.fromJson(p! as Json),
    ],
  );

  final String itemName;
  final DateTime windowStart;
  final DateTime windowEnd;
  final List<GeoPoint> path;
  final List<PlaceCandidate> places;

  /// The `shareLost` snapshot (the Lambda keeps only these fields).
  Json toJson() => {
    'itemName': itemName,
    'windowStart': isoUtc(windowStart),
    'windowEnd': isoUtc(windowEnd),
    'path': [
      for (final p in path) {'lat': p.lat, 'lng': p.lng},
    ],
    'places': [for (final c in places) c.toJson()..remove('categories')],
  };

  @override
  List<Object?> get props => [itemName, windowStart, windowEnd, path, places];
}

@immutable
class ChatMessage with ValueEquality {
  const ChatMessage({
    required this.id,
    required this.mine,
    required this.name,
    required this.text,
    required this.at,
  });

  factory ChatMessage.fromJson(Json json) => ChatMessage(
    id: json.str('id'),
    mine: json.boolOr('mine', fallback: false),
    name: json.str('name'),
    text: json.str('text'),
    at: json.date('at'),
  );

  final String id;
  final bool mine;
  final String name;
  final String text;
  final DateTime at;

  @override
  List<Object?> get props => [id, mine, name, text, at];
}

/// A shared search as either participant sees it (`getShare`), with the
/// last 200 messages, oldest first (FR-9.6).
@immutable
class LostShare with ValueEquality {
  const LostShare({
    required this.id,
    required this.mine,
    required this.ownerName,
    required this.friendName,
    required this.createdAt,
    required this.snapshot,
    this.messages = const [],
  });

  factory LostShare.fromJson(Json json) => LostShare(
    id: json.str('id'),
    mine: json.boolOr('mine', fallback: false),
    ownerName: json.str('ownerName'),
    friendName: json.str('friendName'),
    createdAt: json.date('createdAt'),
    snapshot: ShareSnapshot.fromJson(json['snapshot']! as Json),
    messages: [
      for (final m in _list(json, 'messages')) ChatMessage.fromJson(m! as Json),
    ],
  );

  final String id;

  /// True when the caller shared it.
  final bool mine;
  final String ownerName;
  final String friendName;
  final DateTime createdAt;
  final ShareSnapshot snapshot;
  final List<ChatMessage> messages;

  /// The other participant's name.
  String get otherName => mine ? friendName : ownerName;

  LostShare copyWith({List<ChatMessage>? messages}) => LostShare(
    id: id,
    mine: mine,
    ownerName: ownerName,
    friendName: friendName,
    createdAt: createdAt,
    snapshot: snapshot,
    messages: messages ?? this.messages,
  );

  @override
  List<Object?> get props => [
    id,
    mine,
    ownerName,
    friendName,
    createdAt,
    snapshot,
    messages,
  ];
}
