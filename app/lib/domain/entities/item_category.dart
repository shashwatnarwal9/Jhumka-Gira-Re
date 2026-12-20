import 'package:jhumka_gira_re/core/enum_wire.dart';

/// BR-10 allowlist of small, losable item categories (mirrors
/// `backend/amplify/shared/categories.ts`). Excluded categories (clothing,
/// footwear, phone, self-tracked devices) are never items; they only appear
/// as raw strings in the "Skipped" list.
enum ItemCategory {
  earrings('Earrings'),
  ring('Ring'),
  necklace('Necklace'),
  bangleBracelet('Bangle / bracelet'),
  nosePin('Nose pin'),
  watch('Watch'),
  eyewear('Glasses / sunglasses'),
  hairAccessory('Hair accessory'),
  walletPurse('Wallet / purse'),
  keys('Keys'),
  bag('Bag'),
  capHat('Cap / hat'),
  scarfDupatta('Scarf / dupatta'),
  umbrella('Umbrella'),
  bottle('Bottle'),
  powerBank('Power bank'),
  idCard('ID card'),
  otherSmallItem('Other small item');

  const ItemCategory(this.label);

  final String label;

  /// The category for an exact wire name, or null (excluded or unknown).
  static ItemCategory? tryParse(Object? wire) {
    for (final c in values) {
      if (c.wire == wire) return c;
    }
    return null;
  }
}
