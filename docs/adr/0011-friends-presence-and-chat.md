# ADR-0011: Friends, shared searches and chat on one DynamoDB table, polled

- **Status:** Accepted (M9).

## Context
The owner asked (2026-12-19) to see friends on the map, to share a lost item's map with a nearby friend
so they can go and look, and to chat about it in the app. The existing records are AppSync models with
owner rules (BR-5), which only let a user read their own rows. Friends need the opposite in a narrow
way: a rounded position of an accepted friend, and a lost window shared with exactly one friend
(BR-11, BR-12). The brief's resource list has no push service, and adding one (FCM plus a server key,
or AppSync subscriptions with a second auth path) is a new external dependency.

## Decision
- **One Lambda, one table.** A `social` Lambda behind 11 authenticated-only custom operations reads and
  writes one DynamoDB table (`pk`/`sk`, on demand, TTL on `expiresAt`). Every rule (friends only,
  participants only, sharing on) is checked in `logic.ts` against the caller's own rows, with identity
  only from `event.identity.sub`; a `friendId` is only looked up under the caller's own key, and a share
  is used only after checking that the caller is one of its two participants.
  The table and the IAM grant (GetItem, Query, PutItem, DeleteItem on this table) are defined in
  `backend.ts`. Multi-row changes are one TransactWriteItems (chunks of 100).
- **Consent first.** A friend code makes a request; only the receiver can accept it. Nothing about a
  user's position reaches anyone before that.
- **Coarse, opt-in, short-lived presence.** Sharing is off by default. The app sends one position
  rounded to 3 decimals (about 110 m) at most every 5 min, on open or resume and from trip fixes, and
  never asks for the location permission just for this. The row expires after 24 h (TTL, and the
  Lambda also hides older rows because TTL deletion can lag); switching sharing off deletes it at once.
- **A copy, not access.** Asking a friend copies the lost window into the share: item name, window
  times, at most 300 path points without timestamps, and the top 5 places. The friend never gets access
  to the trip, its photos or the rest of the path. Ending the search, removing the friend or deleting
  the trip deletes the copy and its messages.
- **Polling instead of push.** The shared-search screen polls `getShare` every 5 s while it is open; the
  Friends screen and Home refresh on open and resume. No notifications for requests, searches or
  messages.
- **A demo world in local mode.** `LocalSocialService` holds one sharing friend near the demo route who
  answers in the chat, and one pending request, so the whole flow runs offline and on the emulator.

## Consequences
- A friend sees a new search or message only when they open the app; the chat feels slow compared with
  a messaging app (LIMITATIONS). Upgrade path: AppSync subscriptions on `sendMessage`, or FCM.
- Polling every 5 s while open is about 720 small Lambda calls an hour per open chat, inside the free
  tier for a demo; a long-lived chat at scale would need subscriptions.
- The table is outside the AppSync model layer, so owner rules do not protect it; the Lambda tests
  (TC-41 to TC-46) and the contract tests carry that weight instead.
- Names are copied into the edges and shares when they are made; a later rename does not update them.
- `RemovalPolicy.DESTROY`: deleting the sandbox deletes everyone's friends and searches (acceptable for
  a personal sandbox; a production stack would retain the table).
