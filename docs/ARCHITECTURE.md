# Architecture

Design of Jhumka Gira Re. Diagrams live in `docs/diagrams/*.mmd` (Mermaid); the index is at the end.
Decisions are in `docs/DECISIONS.md`; the ADRs it cites (ADR-NNNN) are kept locally in `docs/adr/`, not in git.

## 1. Overall architecture (three tiers)

Flutter app → AppSync GraphQL (Cognito user-pool auth) → DynamoDB models plus Lambda custom operations
→ the tagging model (NVIDIA's hosted Nemotron Nano Omni; Bedrock Nova Lite as a fallback), Amazon Location (Tracker, Places), S3, and (M9) a DynamoDB table for friends and shared
searches. Map tiles load straight from Amazon Location Maps
with a restricted API key.

```mermaid
flowchart LR
  App[Flutter app] -- JWT --> AppSync[AppSync GraphQL]
  App -- identity creds --> S3[(S3 photos)]
  App -- API key --> Maps[Location Maps]
  AppSync --> DDB[(DynamoDB, owner rules)]
  AppSync --> Tag[Lambda tag-fitcheck] --> NV[NVIDIA Nemotron Nano Omni<br/>or Bedrock Nova Lite]
  Tag --> S3
  AppSync --> Geo[Lambda geo] --> Tracker[Location Tracker]
  Geo --> Places[Location Places]
  AppSync --> Social[Lambda social] --> SocialTable[(DynamoDB social table)]
```

## 2. Flutter layering (one-way dependencies)

```mermaid
flowchart LR
  presentation --> application --> domain
  data --> domain
  bootstrap[bootstrap.dart<br/>composition root] -.-> data & application & presentation
```

| Layer | Contents | May import |
|---|---|---|
| `core/` | `Result`, `AppError`/`ErrorCode`, `Clock`, `AppConfig`, `Log`, `ValueEquality` | Dart SDK (no `dart:io`/`dart:ui`), `collection`, `meta` |
| `domain/` | entities, algorithms A1-A6, ports (interfaces) | `core/` and pure Dart packages |
| `application/` | Riverpod controllers / use cases, port providers | `domain/`, `core/`, `package:riverpod` (no Flutter) |
| `data/` | port implementations: Amplify API/S3/Auth, geolocator, replay, sqflite, notifications, fakes | `domain/`, `core/`, platform packages |
| `presentation/` | screens, widgets | `application/`, `domain/`, `core/`, Flutter UI packages; **never `data/`** |

`app/test/architecture_test.dart` (TC-21) fails the build on any forbidden import.

Ports defined in `domain/ports/`: `TripRepository` (records), `PathStore` (push/read path),
`PositionBuffer`, `LocationSource`, `PlaceSearch`, `TaggingService`, `PhotoStore`, `Notifier`,
`AuthGateway`, `SocialService` (M9). `bootstrap.dart` chooses Amplify adapters when `amplify_outputs.dart` is configured,
otherwise the in-memory fakes (demo/offline mode), and `GeolocatorLocationSource` vs
`ReplayLocationSource` from `LOCATION_SOURCE`.

## 3. Backend design (Amplify Gen 2)

- `amplify/auth/resource.ts`: Cognito, email + password.
- `amplify/data/resource.ts`: models Trip, Item, Check, LostCase with `allow.owner()`; custom operations
  `tagFitcheck`, `pushPositions`, `getTripPath`, `findPlacesAlong`, `deleteTripData` and (M9) the 11
  social operations (`docs/API.md`) returning `a.json()`, authenticated users only.
- `amplify/storage/resource.ts`: `fitchecks/{entity_id}/*` read/write/delete for the owning identity only.
- `amplify/functions/tag-fitcheck`, `amplify/functions/geo`: `handler.ts` (thin: parse, validate, map
  errors) + `logic.ts` (pure, AWS clients injected, Vitest + aws-sdk-client-mock).
- `amplify/storage/resource.ts`: bucket `jhumkaPhotos`, client access only to `fitchecks/{entity_id}/*`
  for the owning identity. `tagging-ledger/` has no client rule (Lambda only, ADR-0010).
- `amplify/backend.ts`: Location Tracker (`CfnTracker`, DistanceBased filtering) and least-privilege IAM,
  verified in the synthesized templates: geo → `geo:BatchUpdateDevicePosition`,
  `geo:GetDevicePositionHistory` and `geo:BatchDeleteDevicePositionHistory` on the tracker ARN (the
  tracker is shared, so the Lambda names only the DeviceId it derives from the caller's `sub`),
  `s3:PutObject` on `tagging-ledger/*` and `s3:ListBucket` conditioned on that prefix (deleteTripData,
  M8); tag-fitcheck → `s3:GetObject` on `fitchecks/*`,
  `s3:GetObject/PutObject/DeleteObject` on `tagging-ledger/*`, `s3:ListBucket` conditioned on the prefix
  `tagging-ledger/*`, `bedrock:InvokeModel` on the APAC Nova Lite inference profile, and on the
  foundation model only with `bedrock:InferenceProfileArn` equal to that profile. Environment variables `TRACKER_NAME`, `PHOTO_BUCKET`,
  `TAGGING_PROVIDER`, `NVIDIA_MODEL_ID`, `BEDROCK_MODEL_ID`, `MAX_ITEMS`, the `NVIDIA_API_KEY` secret, `MAX_TAGGINGS_PER_DAY`, `PLACES_RADIUS_M`; geo → `geo-places:SearchNearby` on `provider/default`. Granting S3 here (not
  via `defineStorage` `allow.resource`) avoids the known Gen 2 circular dependency between the data and
  function stacks.
- `amplify/functions/social` (M9): friends, presence, shared searches and chat over one DynamoDB table
  created in `backend.ts` (`pk`/`sk` strings, on demand, TTL attribute `expiresAt`, removed with the
  sandbox). `logic.ts` is pure over a small `Db` port (get, query by prefix, transactional write,
  put-if-absent); `db.ts` maps it to the DynamoDB document client (paginated queries, writes in
  TransactWriteItems of 100). IAM: `dynamodb:GetItem`, `Query`, `PutItem` and `DeleteItem` on this table
  only (verified in the synthesized template). Environment: `SOCIAL_TABLE`.
- Errors are returned as data `{ error: { code, message } }`; no stack traces leave a Lambda.

## 4. Data model

See `diagrams/er.mmd`. Records: **Trip**, **Item**, **Check**, **LostCase** (fields in `docs/SRS.md`
§3.7 and `docs/API.md`). Path points live in the Tracker, keyed by `DeviceId = <sub>_<tripId>`.

Social table (M9, one table, ADR-0011):

| pk | sk | Holds |
|---|---|---|
| `USER#<sub>` | `PROFILE` | name, code, sharing |
| `CODE#<code>` | `CODE` | sub (written with `attribute_not_exists`, so codes are unique) |
| `USER#<a>` | `FRIEND#<b>` | state REQUESTED / INCOMING / FRIENDS, the other's name, since |
| `USER#<sub>` | `PRESENCE` | lat, lng (3 decimals), at, expiresAt (24 h, TTL) |
| `SHARE#<id>` | `SHARE` | owner, friend, both names, tripId, itemName, snapshot, createdAt |
| `USER#<sub>` | `SHARE#<id>` | list row for each participant (itemName, other, withName, mine, tripId) |
| `SHARE#<id>` | `MSG#<at>#<id>` | sender, name, text, at |

## 5. State machines (enforced in `domain/entities`)

- Trip: (none) → ACTIVE → ENDED; delete only from ENDED (`diagrams/state-trip.mmd`).
- Item: WITH_ME ⇄ MISSING, MISSING → LOST, WITH_ME → LOST, LOST → FOUND (`diagrams/state-item.mmd`).
- Check: PENDING → ANSWERED; re-answering keeps the previous answer in history
  (`diagrams/state-check.mmd`). Illegal transitions throw `ILLEGAL_STATE_TRANSITION`.

## 6. Algorithms (pure Dart, `domain/algorithms/`)

| ID | File | Summary |
|---|---|---|
| A1 | `inventory_builder.dart` (+ Lambda `logic.ts`) | One Converse call with all photos; Lambda filters to allowed categories (BR-10), drops bad photo indexes, caps 25; app merges near-duplicates (same category, similar name), applies user edits. |
| A2 | `lost_window.dart` | Evidence = START_FITCHECK + ANSWERED departures, by time (departedAt). L = last with item present; M = first later with item missing. Window = [L, M] or [L, trip end / now]. PENDING ignored. |
| A3 | `stop_detector.dart` | Stay-point detection: a cluster is the run of consecutive points within R = 50 m of its first point (one stray point between two in-radius points is skipped); it is a stop when (first point after) − (first point in) ≥ 3 min, else the next point anchors a new try. The last cluster lasts until the window end. Centre = dwell-weighted medoid (shared with A6). |
| A4 | `place_candidates.dart` (`candidatesAlong`) | Candidates = the places from A5 (deduped) plus each stop with no place within 60 m. score(c) = Σ dtᵢ · exp(−d(pᵢ, c)/λ), dtᵢ = tᵢ₊₁ − tᵢ capped at 30 min (the last point up to the window end), λ = 40 m; drop candidates > 150 m from every window point; estimate = score / Σ score (0 when Σ = 0); order by score, then distance; the top 5 show "Estimate: N %". |
| A5 | `place_sampler.dart` | Stop centres first, then the window polyline every 100 m (and its end), thinned evenly to 10 samples; samples within 40 m merged; search radius 80 m; dedupe by placeId on the server and again in `place_candidates.dart` (A4). |
| A6 | `departure_detector.dart` | Event-driven stay/leave detection: stay = fixes within 40 m of a dwell-weighted **medoid** (each fix weighted by the time until the next one); leave = 2 consecutive accurate fixes beyond the leave distance (75 m), a fix in between breaks the run; arrivedAt = first stay fix within 40 m of the final centre, departedAt = first fix of the final outside run; qualifies at ≥ dwell (10 min); one event per stay; the next stay starts at the outside run, which is replayed into it; stale fixes ignored. Activity diagram: `diagrams/activity-stay-leave.mmd`. |

## 7. Position pipeline, offline and sync

Permissions on "Start" (visible screen): location (fine + coarse, rationale first) → notifications →
foreground service. geolocator stream (high accuracy, distanceFilter 10 m, foreground notification) →
drop accuracy > 50 m →
draw immediately (NFR-1) → append to the sqflite buffer → flush every 15 s or 20 points via
`pushPositions` → rows leave the pending set only after success (uploaded rows stay as the local path
cache) → exponential backoff on failure; a whole-call VALIDATION_ERROR drops the batch from the queue
(NFR-4, NFR-5). Leftover points are flushed at app start. The
Lambda chunks to the `BatchUpdateDevicePosition` limit and returns per-point errors. `getTripPath`
de-duplicates by sample time, so a re-sent batch never shows twice. On the map the newest point carries
the app's round portrait logo as the "you are here" marker, moved in place as points arrive (M12,
portrait since M13).

Trip records are offline-first: writes go to a local sqflite record cache marked dirty, then sync to
AppSync (create on first sync, update afterwards). The app picks each record id offline, so every model
declares `id` in the schema: with field rules on `owner`, the create resolver accepts only declared fields
(M12, DECISIONS #118). Reads come from the cache. The "All good" notification
action runs in a background isolate and only writes to a sqflite inbox; the main isolate applies it
(UC-05). Sign-out clears all local tables (FR-1.2).

## 8. Security and privacy

- Records: AppSync owner rules. Photos: identity-scoped S3 prefix plus `owner-sub` metadata checked by the
  Lambda. Path: DeviceId derived from `event.identity.sub`. Lambdas never accept user or device IDs from
  the client (NFR-7, BR-5).
- Least-privilege IAM scoped to the tracker ARN, the Bedrock inference profile,
  `geo-places:SearchNearby` and the `tagging-ledger/` prefix. No Lambda can read or write records or
  photos: deleting a trip (FR-2.5, BR-8) uses the owner's own permissions for those, and the geo Lambda
  deletes only the tracker history and the ledger's item names (DECISIONS #81-84).
- Tracking only while a trip is ACTIVE, with the foreground-service notification and an in-app
  "Tracking on" pill; Stop is one tap (NFR-6, BR-1).
- The map API key is restricted to map actions; no secrets in git.
- Friends (M9, BR-11, BR-12): location sharing is off by default; when on, the app sends one position
  rounded to 3 decimals at most every 5 min (on open or resume, and from trip fixes), never asks for the
  location permission just for this, and switching it off deletes the stored position. The social Lambda
  shows a position only to accepted friends and only for 24 h, and a shared search only to its two
  participants; it logs the operation, duration and error name only. A shared search is a copy of one
  lost window (at most 300 path points without timestamps and 5 places); friends never get access to
  the trip itself.

## 9. Diagram index

| File | Diagram |
|---|---|
| `architecture.mmd` | Overall architecture |
| `use-case.mmd` | Use cases UC-01..UC-15 |
| `er.mmd` | ER / data model |
| `class.mmd` | Class diagram (domain + application) |
| `state-trip.mmd`, `state-item.mmd`, `state-check.mmd` | State machines |
| `seq-position-push.mmd` | Sequence: position push |
| `seq-fitcheck-tagging.mmd` | Sequence: start fitcheck tagging with category filter |
| `seq-departure-check.mmd` | Sequence: departure check incl. "All good" |
| `seq-lost-mode.mmd` | Sequence: Lost Mode |
| `seq-ask-friend.mmd` | Sequence: ask a friend and chat (M9) |
| `activity-stay-leave.mmd` | Activity: stay and leave detection (A6) |
| `deployment.mmd` | Deployment: Amplify sandbox and Android device |
