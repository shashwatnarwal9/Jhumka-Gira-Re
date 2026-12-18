import 'package:flutter_test/flutter_test.dart';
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
}
