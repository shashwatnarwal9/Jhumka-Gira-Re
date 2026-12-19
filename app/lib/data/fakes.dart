import 'dart:io';

import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/ports/auth_gateway.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';
import 'package:jhumka_gira_re/domain/ports/photo_store.dart';
import 'package:jhumka_gira_re/domain/ports/place_search.dart';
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

/// Demo tagging for fake mode: the PROMPT demo story's items.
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
