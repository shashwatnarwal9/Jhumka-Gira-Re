# ADR-0004: One start fitcheck plus departure checks instead of repeated photos

- **Status:** Accepted (M0); implements BR-3 and BR-6.

## Context
To narrow down when an item was lost, the app needs evidence of when the item was last with the user.
Asking for photos repeatedly is slow, costly (one AI call each) and users skip it.

## Decision
Take one fitcheck session at trip start (one fitcheck photo plus up to 5 item photos, one AI call).
Its confirmed result is the inventory. Afterwards, evidence comes from cheap **departure checks**: when
the user leaves a stay of 10 min or more, a notification asks "Still have everything?" with a one-tap
"All good". Lost windows are computed from these answers (A2).

## Alternatives
- A photo at every stop: strongest evidence, but many AI calls and high friction.
- Continuous BLE tags: needs hardware (out of scope).
- No checks, just the path: the whole trip becomes the search window.

## Consequences
- One AI call per trip (cost, NFR-11); enforced on the server (FITCHECK_ALREADY_TAKEN).
- Window precision depends on users answering checks; unanswered checks stay PENDING and are ignored,
  and Lost Mode tells the user how many pending checks would narrow the window.
