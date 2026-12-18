# ADR-0009: Offline-first local record store with sync

- **Status:** Accepted (M1)

## Context
Trips, items, checks and lost cases must keep working without a network: departure checks are raised
while walking through markets with patchy 4G (A6 step 4), the "All good" notification action runs in a
background isolate without the UI (FR-5.3), sign-out must clear cached trip data (FR-1.2), and Lost Mode
must answer within 1 s (NFR-3). Amplify Gen 2 does not support DataStore, so there is no built-in
offline sync for Flutter.

## Decision
`RecordTripRepository` (data layer) implements the domain `TripRepository` port on top of a local
`LocalStore` (sqflite table `records(type, id, trip_id, json, dirty, remote, rev)`):

- Every write goes to the local store first (immediately visible) and is marked dirty.
- `sync()` pushes dirty records to AppSync: **create** when the record was never on the server, else
  **update**. One sync runs at a time; a request during a sync triggers one more pass.
- `rev` increments on each local write; a sync clears `dirty` only for the revision it sent, so a write
  made during a sync is not lost.
- `create` is idempotent: if a previous create reached the server but the response was lost, DynamoDB's
  condition check fails and the adapter retries as an update, so sync never gets stuck.
- `refresh()` = push, then pull every model; pulled records never overwrite a dirty local record.
- No remote (fake mode) ⇒ local-only persistence; the same code path runs in demos without AWS.

## Alternatives
- Direct AppSync calls with an outbox only: offline writes would be invisible until synced and the
  background isolate would need the network and auth.
- Amplify DataStore: not supported for Gen 2.
- Local-only storage: violates the AppSync/DynamoDB architecture and owner-scoped backup.

## Consequences
- Single-device last-writer-wins; no conflict resolution between two devices editing the same trip
  (acceptable: a trip is recorded on one phone).
- The sync logic is unit-tested against an in-memory store and a fake remote; the sqflite store is
  thin and covered by on-device runs only.
- Sign-out first tries to sync and refuses to drop unsynced changes unless the user confirms.
