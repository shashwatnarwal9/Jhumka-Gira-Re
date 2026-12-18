import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';

void main() {
  const br10Allowed = [
    'EARRINGS',
    'RING',
    'NECKLACE',
    'BANGLE_BRACELET',
    'NOSE_PIN',
    'WATCH',
    'EYEWEAR',
    'HAIR_ACCESSORY',
    'WALLET_PURSE',
    'KEYS',
    'BAG',
    'CAP_HAT',
    'SCARF_DUPATTA',
    'UMBRELLA',
    'BOTTLE',
    'POWER_BANK',
    'ID_CARD',
    'OTHER_SMALL_ITEM',
  ];

  test('BR-10 every allowed category parses and round-trips', () {
    expect(ItemCategory.values, hasLength(br10Allowed.length));
    for (final wire in br10Allowed) {
      expect(ItemCategory.tryParse(wire)?.wire, wire);
    }
  });

  test('BR-10 excluded and unknown categories do not parse', () {
    for (final wire in [
      'CLOTHING',
      'FOOTWEAR',
      'PHONE',
      'SELF_TRACKED_DEVICE',
      'earrings',
      ' EARRINGS',
      '',
      null,
      42,
    ]) {
      expect(ItemCategory.tryParse(wire), isNull, reason: '$wire');
    }
  });

  test('every category has a human label', () {
    for (final c in ItemCategory.values) {
      expect(c.label, isNotEmpty);
    }
    expect(ItemCategory.bangleBracelet.label, 'Bangle / bracelet');
  });
}
