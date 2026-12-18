import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/ports/auth_gateway.dart';
import 'package:jhumka_gira_re/domain/ports/path_store.dart';
import 'package:jhumka_gira_re/domain/ports/photo_store.dart';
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
  Future<Result<Uri>> viewUrl(String key) async =>
      Ok(Uri.file(key.startsWith('local:') ? key.substring(6) : key));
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
