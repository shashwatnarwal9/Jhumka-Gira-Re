import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';

DraftItem draft(
  String name,
  ItemCategory category, {
  List<int> photos = const [0],
  double confidence = 0.8,
  bool manual = false,
}) => DraftItem(
  name: name,
  category: category,
  sourcePhotoIndexes: photos,
  confidence: confidence,
  addedManually: manual,
);

void main() {
  group('mergeNearDuplicates (A1)', () {
    test('TC-23 the same watch in the fitcheck and an item photo is one item '
        'with two source photos', () {
      final merged = mergeNearDuplicates([
        draft('steel analog watch', ItemCategory.watch, confidence: 0.7),
        draft(
          'Steel watch (analog)',
          ItemCategory.watch,
          photos: const [1],
          confidence: 0.9,
        ),
      ]);
      expect(merged, hasLength(1));
      expect(merged.single.sourcePhotoIndexes, [0, 1]);
      expect(
        merged.single.name,
        'Steel watch (analog)',
        reason: 'higher confidence',
      );
    });

    test('different categories are never merged', () {
      final merged = mergeNearDuplicates([
        draft('silver jhumka', ItemCategory.earrings),
        draft('silver ring', ItemCategory.ring),
      ]);
      expect(merged, hasLength(2));
    });

    test('left and right earrings of a pair stay separate items', () {
      final merged = mergeNearDuplicates([
        draft('silver jhumka, left ear', ItemCategory.earrings),
        draft('silver jhumka, right ear', ItemCategory.earrings),
      ]);
      expect(merged, hasLength(2));
    });

    test('dissimilar names in the same category stay separate', () {
      final merged = mergeNearDuplicates([
        draft('house keys', ItemCategory.keys),
        draft('car keys', ItemCategory.keys, photos: const [1]),
      ]);
      expect(merged, hasLength(2));
    });

    test(
      'three near-duplicates collapse into one, indexes sorted and unique',
      () {
        final merged = mergeNearDuplicates([
          draft('black sunglasses', ItemCategory.eyewear, photos: const [2]),
          draft('Black Sunglasses', ItemCategory.eyewear, photos: const [0, 2]),
          draft('black sunglasses.', ItemCategory.eyewear, photos: const [1]),
        ]);
        expect(merged, hasLength(1));
        expect(merged.single.sourcePhotoIndexes, [0, 1, 2]);
      },
    );

    test('keeps the original order of first appearance', () {
      final merged = mergeNearDuplicates([
        draft('keys', ItemCategory.keys),
        draft('watch', ItemCategory.watch),
        draft('Keys', ItemCategory.keys),
      ]);
      expect(merged.map((d) => d.category), [
        ItemCategory.keys,
        ItemCategory.watch,
      ]);
    });
  });

  group('buildInventory (BR-4)', () {
    var n = 0;
    String newId() => 'item-${++n}';
    setUp(() => n = 0);
    const keys = ['fitchecks/me/t1/fitcheck.jpg', 'fitchecks/me/t1/item-1.jpg'];

    test('maps photo indexes to keys and creates WITH_ME items', () {
      final result = buildInventory(
        tripId: 't1',
        drafts: [
          draft(
            '  silver jhumka  ',
            ItemCategory.earrings,
            photos: const [0, 1],
          ),
          draft('keys', ItemCategory.keys, photos: const [1, 7]),
        ],
        photoKeys: keys,
        newId: newId,
      );
      final items = result.valueOrNull!;
      expect(items.map((i) => i.id), ['item-1', 'item-2']);
      expect(items.first.name, 'silver jhumka');
      expect(items.first.sourcePhotoKeys, keys);
      expect(items.last.sourcePhotoKeys, [keys[1]], reason: 'index 7 dropped');
      expect(items.every((i) => i.status == ItemStatus.withMe), isTrue);
      expect(items.every((i) => i.tripId == 't1'), isTrue);
    });

    test('manual items carry no photos and are flagged', () {
      final items = buildInventory(
        tripId: 't1',
        drafts: [
          draft(
            'blue umbrella',
            ItemCategory.umbrella,
            photos: const [],
            manual: true,
          ),
        ],
        photoKeys: keys,
        newId: newId,
      ).valueOrNull!;
      expect(items.single.addedManually, isTrue);
      expect(items.single.sourcePhotoKeys, isEmpty);
    });

    test('an empty inventory is refused with NO_TRACKABLE_ITEMS', () {
      final result = buildInventory(
        tripId: 't1',
        drafts: const [],
        photoKeys: keys,
        newId: newId,
      );
      expect(result.errorOrNull?.code, ErrorCode.noTrackableItems);
    });

    test('a blank or overlong name is refused with VALIDATION_ERROR', () {
      for (final name in ['   ', 'x' * 81]) {
        final result = buildInventory(
          tripId: 't1',
          drafts: [draft(name, ItemCategory.keys)],
          photoKeys: keys,
          newId: newId,
        );
        expect(result.errorOrNull?.code, ErrorCode.validationError);
      }
    });
  });

  test('value types compare by value; copyWith keeps untouched fields', () {
    const a = DraftItem(
      name: 'ring',
      category: ItemCategory.ring,
      description: 'gold band',
      wornOn: 'right hand',
      sourcePhotoIndexes: [0],
    );
    expect(a.copyWith(name: 'gold ring').description, 'gold band');
    expect(
      a.copyWith(category: ItemCategory.otherSmallItem).wornOn,
      'right hand',
    );
    // Built at runtime (not const), so == really compares props.
    final rebuilt = a.copyWith(name: 'ring');
    expect(identical(rebuilt, a), isFalse);
    expect(rebuilt, a);
    expect(rebuilt.hashCode, a.hashCode);
    expect(a.copyWith(confidence: 0.9), isNot(a));
    final category = ['CLOTHING'].single;
    expect(
      SkippedItem(name: 'jeans', category: category),
      // ignore: prefer_const_constructors, a runtime instance is the point.
      SkippedItem(name: 'jeans', category: 'CLOTH${'ING'}'),
    );
    expect(
      TaggingResult(items: [rebuilt], skipped: const [], modelId: category),
      // ignore: prefer_const_constructors, a runtime instance is the point.
      TaggingResult(items: const [a], skipped: const [], modelId: 'CLOTHING'),
    );
  });

  test('names with no comparable tokens are never merged', () {
    expect(similarNames('!!!', 'keys'), isFalse);
  });
}
