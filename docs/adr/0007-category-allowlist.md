# ADR-0007: Allowlist of losable item categories, enforced in the prompt and in the Lambda

- **Status:** Accepted (M0); implements BR-10.

## Context
A fitcheck photo shows clothes, shoes and a phone, which the user cannot "lose" in the sense this app
tracks, plus devices with their own finder apps. Listing them clutters the checklist and the AI may
misclassify.

## Decision
A fixed allowlist (EARRINGS, RING, NECKLACE, BANGLE_BRACELET, NOSE_PIN, WATCH, EYEWEAR, HAIR_ACCESSORY,
WALLET_PURSE, KEYS, BAG, CAP_HAT, SCARF_DUPATTA, UMBRELLA, BOTTLE, POWER_BANK, ID_CARD, OTHER_SMALL_ITEM)
is stated in the model prompt **and** applied by a server-side filter in the `tag-fitcheck` Lambda.
Everything else is returned in `skipped` and shown collapsed on the confirm screen. The user can still
add any item by hand.

## Alternatives
- Prompt only: one misbehaving model answer leaks clothing into the inventory.
- Client-side filter only: an old client could bypass it; harder to test centrally.
- Denylist: unknown categories would slip through.

## Consequences
- Defence in depth (TC-22); category enum shared by Dart (`item_category.dart`) and TypeScript.
- New categories need both lists and the GraphQL enum updated.
