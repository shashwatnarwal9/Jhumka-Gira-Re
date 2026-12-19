import 'dart:io';

import 'package:jhumka_gira_re/core/clock.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/friends.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/entities/social.dart';
import 'package:jhumka_gira_re/domain/ports/auth_gateway.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';
import 'package:jhumka_gira_re/domain/ports/photo_store.dart';
import 'package:jhumka_gira_re/domain/ports/place_search.dart';
import 'package:jhumka_gira_re/domain/ports/social_service.dart';
import 'package:jhumka_gira_re/domain/ports/tagging_service.dart';

/// Fake backend adapters used when no Amplify backend is configured
/// (`BACKEND=fake`, or an empty `amplify_outputs.dart`). Records then stay
/// local-only (RecordTripRepository without a remote).

/// No accounts in fake mode; "sign out" only clears local data.
class LocalOnlyAuthGateway implements AuthGateway {
  const LocalOnlyAuthGateway();

  @override
  Future<void> signOut() async {}
}

/// Accepts every upload; the path lives in the local position buffer.
class LocalOnlyPathStore implements PathStore {
  const LocalOnlyPathStore();

  @override
  Future<Result<PushResult>> pushPositions(
    String tripId,
    List<PathPoint> points,
  ) async => Ok((accepted: points.length, rejected: const []));

  @override
  Future<Result<List<PathPoint>>> tripPath(
    String tripId, {
    DateTime? from,
    DateTime? to,
  }) async => const Ok([]);

  @override
  Future<Result<void>> deleteTripData(String tripId) async => const Ok(null);
}

/// Keeps photos on the device; keys are `local:<path>`.
class LocalPhotoStore implements PhotoStore {
  const LocalPhotoStore();

  @override
  Future<Result<String>> upload({
    required String localPath,
    required String tripId,
    required String fileName,
  }) async => Ok('local:$localPath');

  @override
  Future<Result<Uri>> viewUrl(String key) async => Ok(Uri.file(_path(key)));

  /// The app's compressed copy (picker files live in the app cache).
  @override
  Future<Result<void>> delete(String key) async {
    final file = File(_path(key));
    if (file.existsSync()) await file.delete();
    return const Ok(null);
  }

  static String _path(String key) =>
      key.startsWith('local:') ? key.substring(6) : key;
}

/// Demo tagging for fake mode: the demo story's items.
class FakeTaggingService implements TaggingService {
  const FakeTaggingService();

  @override
  Future<Result<TaggingResult>> tagFitcheck({
    required String tripId,
    required String fitcheckPhotoKey,
    required List<String> itemPhotoKeys,
  }) async => Ok(
    TaggingResult(
      items: [
        const DraftItem(
          name: 'silver jhumka, left ear',
          category: ItemCategory.earrings,
          wornOn: 'left ear',
          sourcePhotoIndexes: [0],
          confidence: 0.92,
        ),
        DraftItem(
          name: 'steel analog watch',
          category: ItemCategory.watch,
          wornOn: 'left wrist',
          sourcePhotoIndexes: [0, if (itemPhotoKeys.isNotEmpty) 1],
          confidence: 0.88,
        ),
        const DraftItem(
          name: 'black sunglasses',
          category: ItemCategory.eyewear,
          wornOn: 'on head',
          sourcePhotoIndexes: [0],
          confidence: 0.85,
        ),
        if (itemPhotoKeys.isNotEmpty)
          const DraftItem(
            name: 'house keys with red tag',
            category: ItemCategory.keys,
            sourcePhotoIndexes: [1],
            confidence: 0.95,
          ),
      ],
      skipped: const [
        SkippedItem(name: 'white t-shirt', category: 'CLOTHING'),
        SkippedItem(name: 'blue jeans', category: 'CLOTHING'),
      ],
      modelId: 'fake-demo',
    ),
  );
}

/// Fictional places along the demo trace (Connaught Place inner circle):
/// Cafe X and Shop Y at its two stays, others along the walk between them.
/// The numbers are deliberately not dialable.
const demoPlaces = [
  Place(
    placeId: 'demo-juice-bar',
    title: 'Juice Bar',
    address: 'Inner Circle, Connaught Place',
    lat: 28.630950,
    lng: 77.214650,
    phone: '+91 00000 00005',
    categories: ['Juice Bar'],
  ),
  Place(
    placeId: 'demo-cafe-x',
    title: 'Cafe X',
    address: 'Block A, Connaught Place',
    lat: 28.631470,
    lng: 77.214560,
    phone: '+91 00000 00001',
    categories: ['Coffee Shop'],
  ),
  Place(
    placeId: 'demo-chai-corner',
    title: 'Chai Corner',
    address: 'Block A, Connaught Place',
    lat: 28.631900,
    lng: 77.214590,
    phone: '+91 00000 00003',
    categories: ['Tea House'],
  ),
  Place(
    placeId: 'demo-book-stall',
    title: 'Book Stall',
    address: 'Block B, Connaught Place',
    lat: 28.632480,
    lng: 77.214820,
    categories: ['Book Store'],
  ),
  Place(
    placeId: 'demo-bangle-stand',
    title: 'Bangle Stand',
    address: 'Block B, Connaught Place',
    lat: 28.633110,
    lng: 77.215560,
    phone: '+91 00000 00004',
    categories: ['Jewelry Store'],
  ),
  Place(
    placeId: 'demo-shoe-mart',
    title: 'Shoe Mart',
    address: 'Block C, Connaught Place',
    lat: 28.633330,
    lng: 77.216210,
    categories: ['Shoe Store'],
  ),
  Place(
    placeId: 'demo-shop-y',
    title: 'Shop Y',
    address: 'Block C, Connaught Place',
    lat: 28.633420,
    lng: 77.216640,
    phone: '+91 00000 00002',
    categories: ['Clothing Store'],
  ),
];

/// Searches [places] (the demo set by default) like the real service: within
/// the radius of any sample point, nearest first per point, deduped.
class FakePlaceSearch implements PlaceSearch {
  const FakePlaceSearch([this.places = demoPlaces]);

  final List<Place> places;

  @override
  Future<Result<List<Place>>> findPlacesAlong({
    required String tripId,
    required List<GeoPoint> samplePoints,
    int? radiusM,
  }) async {
    final radius = (radiusM ?? 80).toDouble();
    final found = <String, Place>{};
    for (final point in samplePoints) {
      final near =
          [
            for (final p in places)
              if (distanceM(point, p.geo) <= radius) p,
          ]..sort(
            (a, b) =>
                distanceM(point, a.geo).compareTo(distanceM(point, b.geo)),
          );
      for (final p in near) {
        found.putIfAbsent(p.placeId, () => p);
      }
    }
    return Ok([...found.values]);
  }
}

/// Local mode's friends (F9 without a backend), in memory until the app
/// closes: Asha, an accepted friend sharing a position next to Shop Y, a
/// request from Kabir, and Asha answering the first message of a search
/// shared with her. No one else has a friend code here.
class LocalSocialService implements SocialService {
  LocalSocialService({Clock clock = const SystemClock()})
    : _clock = clock,
      _friends = [
        Friend(
          id: 'demo-asha',
          name: 'Asha',
          state: FriendState.friends,
          location: FriendLocation(
            lat: 28.634,
            lng: 77.217,
            at: clock.now().subtract(const Duration(minutes: 4)),
          ),
        ),
        const Friend(
          id: 'demo-kabir',
          name: 'Kabir',
          state: FriendState.incoming,
        ),
      ];

  static const _myCode = 'K7Q2MX';
  final Clock _clock;
  final List<Friend> _friends;
  final _shares =
      <String, ({LostShare share, String friendId, String tripId})>{};
  SocialProfile? _profile;
  var _ids = 0;

  @override
  Future<Result<SocialOverview>> overview() async => Ok(
    SocialOverview(
      profile: _profile,
      friends: [..._friends],
      shares: [
        for (final (:share, friendId: _, tripId: _) in _shares.values)
          ShareSummary(
            id: share.id,
            itemName: share.snapshot.itemName,
            withName: share.friendName,
            mine: true,
            createdAt: share.createdAt,
          ),
      ],
    ),
  );

  @override
  Future<Result<SocialProfile>> setProfile({
    String? name,
    bool? sharing,
  }) async {
    final n = name?.trim() ?? _profile?.name ?? '';
    if (n.isEmpty || n.length > 40) {
      return Err.of(ErrorCode.validationError, 'Pick a name of 1 to 40.');
    }
    return Ok(
      _profile = SocialProfile(
        name: n,
        code: _myCode,
        sharing: sharing ?? _profile?.sharing ?? false,
      ),
    );
  }

  @override
  Future<Result<Friend>> addFriend(String code) async {
    final normal = normaliseFriendCode(code);
    if (_profile == null || normal == null || normal == _myCode) {
      return Err.of(ErrorCode.validationError, 'Not a code you can add.');
    }
    return Err.of(ErrorCode.friendCodeUnknown);
  }

  @override
  Future<Result<Friend>> acceptFriend(String friendId) async {
    final i = _friends.indexWhere(
      (f) => f.id == friendId && f.state == FriendState.incoming,
    );
    if (i < 0) return Err.of(ErrorCode.validationError, 'No such request.');
    final f = _friends[i];
    return Ok(
      _friends[i] = Friend(id: f.id, name: f.name, state: FriendState.friends),
    );
  }

  @override
  Future<Result<void>> removeFriend(String friendId) async {
    _friends.removeWhere((f) => f.id == friendId);
    _shares.removeWhere((_, s) => s.friendId == friendId);
    return const Ok(null);
  }

  @override
  Future<Result<void>> setPresence(GeoPoint position) async =>
      _profile?.sharing ?? false
      ? const Ok(null)
      : Err.of(ErrorCode.forbidden, 'Location sharing is off.');

  @override
  Future<Result<String>> shareLost({
    required String friendId,
    required String tripId,
    required ShareSnapshot snapshot,
  }) async {
    final me = _profile;
    final friend = _friends
        .where((f) => f.id == friendId && f.state == FriendState.friends)
        .firstOrNull;
    if (me == null) return Err.of(ErrorCode.validationError, 'No name yet.');
    if (friend == null) return Err.of(ErrorCode.notFriends);
    final id = 'demo-share-${++_ids}';
    _shares[id] = (
      share: LostShare(
        id: id,
        mine: true,
        ownerName: me.name,
        friendName: friend.name,
        createdAt: _clock.now(),
        snapshot: snapshot,
      ),
      friendId: friendId,
      tripId: tripId,
    );
    return Ok(id);
  }

  /// Messages "sent" in the future (Asha's reply) appear once their time
  /// comes, like the next poll of a real chat.
  @override
  Future<Result<LostShare>> share(String shareId) async {
    final share = _shares[shareId]?.share;
    if (share == null) return Err.of(ErrorCode.forbidden);
    final now = _clock.now();
    return Ok(
      share.copyWith(
        messages: [
          for (final m in share.messages)
            if (!m.at.isAfter(now)) m,
        ],
      ),
    );
  }

  @override
  Future<Result<ChatMessage>> sendMessage(String shareId, String text) async {
    final entry = _shares[shareId];
    if (entry == null) return Err.of(ErrorCode.forbidden);
    final body = text.trim();
    if (body.isEmpty || body.length > 500) {
      return Err.of(ErrorCode.validationError, 'A message is 1 to 500.');
    }
    final share = entry.share;
    final now = _clock.now();
    final message = ChatMessage(
      id: 'demo-m${++_ids}',
      mine: true,
      name: share.ownerName,
      text: body,
      at: now,
    );
    final place = share.snapshot.places.firstOrNull?.place.title;
    _shares[shareId] = (
      share: share.copyWith(
        messages: [
          ...share.messages,
          message,
          if (!share.messages.any((m) => m.mine))
            ChatMessage(
              id: 'demo-m${++_ids}',
              mine: false,
              name: share.friendName,
              text: place == null
                  ? "I'm nearby, I'll take a look."
                  : "I'm nearby, I'll check $place.",
              at: now.add(const Duration(seconds: 8)),
            ),
        ],
      ),
      friendId: entry.friendId,
      tripId: entry.tripId,
    );
    return Ok(message);
  }

  @override
  Future<Result<void>> endShare(String shareId) async {
    _shares.remove(shareId);
    return const Ok(null);
  }

  @override
  Future<Result<void>> deleteTripShares(String tripId) async {
    _shares.removeWhere((_, s) => s.tripId == tripId);
    return const Ok(null);
  }
}
