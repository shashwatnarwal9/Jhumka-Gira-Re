/** BR-10 allowlist of small, losable item categories (mirrors app/lib/domain/entities/item_category.dart). */
export const ALLOWED_CATEGORIES = [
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
] as const;

/** Categories the AI may report but that are never tracked (shown as "Skipped"). */
export const EXCLUDED_CATEGORIES = [
  'CLOTHING',
  'FOOTWEAR',
  'PHONE',
  'SELF_TRACKED_DEVICE',
] as const;

export type AllowedCategory = (typeof ALLOWED_CATEGORIES)[number];

export const isAllowedCategory = (value: unknown): value is AllowedCategory =>
  typeof value === 'string' && (ALLOWED_CATEGORIES as readonly string[]).includes(value);
