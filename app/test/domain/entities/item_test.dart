import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';

void main() {
  const item = Item(
    id: 'i1',
    tripId: 't1',
    name: 'silver jhumka, left ear',
    category: ItemCategory.earrings,
    description: 'silver dome jhumka',
    wornOn: 'left ear',
    sourcePhotoKeys: ['fitchecks/x/t1/fitcheck.jpg'],
  );

  test('new items are WITH_ME and not manual by default', () {
    expect(item.status, ItemStatus.withMe);
    expect(item.addedManually, isFalse);
  });

  test('round-trips through the GraphQL wire format', () {
    final json = item.toJson();
    expect(json['category'], 'EARRINGS');
    expect(json['status'], 'WITH_ME');
    expect(Item.fromJson(json), item);
  });

  test('decodes missing optional fields', () {
    final decoded = Item.fromJson(const {
      'id': 'i2',
      'tripId': 't1',
      'name': 'keys',
      'category': 'KEYS',
      'status': 'WITH_ME',
    });
    expect(decoded.description, '');
    expect(decoded.sourcePhotoKeys, isEmpty);
  });

  test('rejects an excluded category from the server', () {
    expect(
      () => Item.fromJson(const {
        'id': 'i3',
        'tripId': 't1',
        'name': 'white t-shirt',
        'category': 'CLOTHING',
        'status': 'WITH_ME',
      }),
      throwsFormatException,
    );
  });

  group('Item state machine (5.6)', () {
    Item withStatus(ItemStatus status) => Item(
      id: 'i1',
      tripId: 't1',
      name: 'silver jhumka',
      category: ItemCategory.earrings,
      status: status,
    );

    const legal = [
      (ItemStatus.withMe, ItemStatus.missing),
      (ItemStatus.missing, ItemStatus.withMe),
      (ItemStatus.missing, ItemStatus.lost),
      (ItemStatus.withMe, ItemStatus.lost),
      (ItemStatus.lost, ItemStatus.found),
    ];

    for (final (from, to) in legal) {
      test('${from.name} -> ${to.name} is allowed', () {
        expect(withStatus(from).transitionTo(to).status, to);
      });
    }

    test('TC-18 every other transition throws ILLEGAL_STATE_TRANSITION', () {
      for (final from in ItemStatus.values) {
        for (final to in ItemStatus.values) {
          if (legal.contains((from, to))) continue;
          expect(
            () => withStatus(from).transitionTo(to),
            throwsA(
              isA<AppError>().having(
                (e) => e.code,
                'code',
                ErrorCode.illegalStateTransition,
              ),
            ),
            reason: '${from.name} -> ${to.name}',
          );
        }
      }
    });

    test('TC-18 FOUND -> MISSING throws', () {
      expect(
        () => withStatus(ItemStatus.found).transitionTo(ItemStatus.missing),
        throwsA(isA<AppError>()),
      );
    });

    test('items still to check are WITH_ME or MISSING', () {
      expect(withStatus(ItemStatus.withMe).isTracked, isTrue);
      expect(withStatus(ItemStatus.missing).isTracked, isTrue);
      expect(withStatus(ItemStatus.lost).isTracked, isFalse);
      expect(withStatus(ItemStatus.found).isTracked, isFalse);
    });
  });
}
