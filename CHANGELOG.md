# Changelog

All notable changes, newest first. One entry per milestone (tags `m<N>-done`).

## M13 Portrait logo
- App: the logo is now the portrait (a smiling woman in golden jhumkas and a pink saree) in a round
  badge: the launcher icon (an adaptive icon on Android 8+, round PNGs below it, replacing Flutter's
  default), the Home header and the live-position marker on the map. The swinging jhumka stays in the
  launch wipe and the "found it" sparkle.
- GitHub: the README opens with the portrait logo; `docs/readme/social-preview.png` is ready for the
  repository's social preview (HANDOFF §12).
- Tests: 1 widget test (the header shows the portrait logo).

## M12 Sample account, record sync fix, logo on the map
- Fix (backend): the deployed API refused every record the app created ("Unauthorized on [id]"): the
  app picks ids offline, and with field auth on `owner` the create resolver allows only declared
  fields. Trip, Item, Check and LostCase now declare `id`; planting another owner is still refused.
- App: the Home header names the app in plain text ("Jhumka Gira Re", no ringed letters); on a live
  trip the newest fix is drawn as the jhumka logo.
- Sample account `demo@jhumkagirare.example` on the sandbox with three ended trips in New Delhi
  (`scripts/seed_sample.py`).
- Tests: 4 Vitest cases (each model declares `id`), 1 widget test (plain header).

## M11 NVIDIA tagging
- Backend: photo tagging calls NVIDIA's hosted Nemotron 3 Nano Omni by default
  (`TAGGING_PROVIDER=nvidia`, key in the `NVIDIA_API_KEY` Amplify secret); Bedrock Nova Lite stays one
  setting away. Same one-call-per-trip ledger, retry, parsing and category filter.
- Tests: 16 new Vitest cases (request shape, reasoning stripped, cut-off retry, invalid output, 202
  polling, eight failure mappings, logs without the key, WebP/GIF refused).
- Docs: DECISIONS #117, API, ARCHITECTURE, CONFIG, HANDOFF §3, LIMITATIONS, SRS assumptions, diagrams.

## M10 Stitch UI
- App: the whole UI follows the Stitch design system "Jhumka Rose & Coral" (rose `#C43B70`, coral
  `#E88D5E`, blush background, white cards, Plus Jakarta Sans / Lato / Spline Sans Mono bundled, pill
  buttons, 20 px cards) through one theme file. Home is rebuilt: rose header with the stacked
  "Jhumk(a) / Gira (R)e" wordmark and the swaying jhumka, Friends bell with its badge, search over past
  trips, filter chips (All, Active, Past, Friends), "Start trip" / "Active Trip" and "Lost Mode" hero
  cards, the latest items, past trips, and a bottom bar with Home, a centre trip button and a Profile tab
  (departure checks, friends, sign out). Sign in and sign up show the portrait.
- Motion: launch "Jhumka Wipe" (rose curtain wiped away by the swinging jhumka), ring sway on launch and
  pull to refresh, spring press and ripple on Open, "Tracking on" radar pulse, the departure check card
  slides up, a shimmer over the photo while tagging, item cards pop in, checklist rows tilt and snap to
  With me / Missing on a swipe, Lost Mode places appear staggered, "Found it" bursts rose and coral
  sparkles. All finite; none when the system asks for reduced motion.
- Map colours follow the tokens (rose path, crimson lost stretch and missing pins, emerald all-good
  pins); the Android launch background is rose.
- Not built: the dashed path and its reverse "rewind" animation, the curved-wave nav shape, the
  confirm-items carousel (DECISIONS #114).

## M9 Friends, shared searches and chat
- App: a Friends screen (name, friend code, "Share my location with friends" switch, a map of friends
  who share with "Seen N min ago", requests to accept or decline, friends, searches) reached from a
  Friends button on Home with a badge for waiting requests (FR-9.1 to FR-9.4); "Ask a friend" in Lost
  Mode shares a copy of the lost window (item, times, path of at most 300 points, top 5 places) with a
  friend, nearest to the likeliest place first (FR-9.5); the shared-search screen shows the map, the
  places with Call and a chat refreshed every 5 s, and either side can end it (FR-9.6). Positions are
  rounded to 3 decimals and sent at most every 5 min, on open or resume and from trip fixes, only when
  sharing is on and the permission was already granted (BR-11). Deleting a trip deletes its searches;
  signing out forgets friends. Local mode has a demo world (Asha shares and answers; Kabir is a request).
- Backend: `social` Lambda with 11 custom operations over one DynamoDB table (TTL, on demand), IAM
  limited to GetItem, Query, PutItem and DeleteItem on it; error codes FRIEND_CODE_UNKNOWN and
  NOT_FRIENDS.
- Removed: the WhatsApp button and message for places (FR-7.3 withdrawn); Call stays.
- Fix found in review: a position send racing "sharing off" could stay visible; positions are now shown
  only while the friend's sharing is on.
- Tests: TC-41 to TC-48 (Lambda, domain, application, widget, contract), TC-16 revised; an emulator run
  from the Friends screen through Lost Mode to the chat (`integration_test/friends_test.dart`).
- Docs: SRS F9, BR-11, BR-12, UC-12 to UC-15; ADR-0011; API, ARCHITECTURE, diagrams, TRACEABILITY,
  TEST_PLAN, TEST_REPORT, LIMITATIONS, DEMO_SCRIPT.
- Housekeeping (before M9): `package-lock.json` back in sync so `npm ci` (CI) installs again.

## M8 Hardening and evidence
- App: past trips show time, length, distance and stays (FR-2.4); "Delete trip" in an ended trip's
  sheet behind a confirm dialog (FR-2.5): local points first, then the server path history and ledger
  entry, the photos, the records (server, then local) and the trip's check notifications; refused for
  ACTIVE trips; offline nothing on the server is touched and the trip stays listed.
- Backend: `deleteTripData` in the geo Lambda (tracker history of the sub-derived DeviceId, ledger entry
  overwritten without item names); IAM for it (BatchDeleteDevicePositionHistory, ledger PutObject,
  prefix-conditioned ListBucket).
- Fixes: map updates stop when the map's screen closes (found on the emulator); the items sheet no longer
  pops the home route when swiped away during a deletion; past trip titles use local time.
- Tests: TC-19 (Lambda, controller, repository), TC-20 offline part (generated schema), TC-39, TC-40;
  TC-38 on the emulator now ends the trip, reads its row and deletes it.
- Docs: final SRS statuses, TRACEABILITY with business rules, TEST_REPORT, DEMO_SCRIPT, LIMITATIONS,
  REPORT_OUTLINE with the screenshot list, class diagram redrawn from the code, ADR-0010 amended.

## M7 Loss probability
- App: A4 loss score in `candidatesAlong` (score = Σ dt · e^(−d/40 m), dt capped at 30 min, estimate =
  score / Σ score), replacing the interim order; stops with no place within 60 m listed as "Unlisted
  place where you stopped"; Lost Mode shows "Estimate: N %" on the top 5 rows; the estimate joins the
  LostCase snapshot (older snapshots show none).
- Tests: TC-14 and a hand-checked worked example (85.15 % / 14.85 %), unlisted stops, estimates summing
  to 1, zero-time windows, old snapshots; TC-38 on the emulator now checks estimates and prints the
  ranked candidates.

## M6 Places and contact
- App: A5 place sampling (stops first, path every 100 m, 10-query budget); place candidates with distance
  from the path and time spent nearby (the interim FR-8.1 order), deduped; `tel:` and `wa.me` links on
  places; `lostPlacesProvider` (keyed on the window, no automatic retry, candidate snapshot saved on the
  LostCase, resolved cases shown from the snapshot); Lost Mode lists places with Call and WhatsApp
  (message with item, place, date and window), loading, Retry and empty states.
- Tests: TC-15 (app side), TC-16, A5 and candidate unit tests, places controller and widget tests, TC-38
  extended with places and a real Call on the emulator.

## M5 Lost Mode
- App: A2 lost window (evidence = start fitcheck + answered checks; pending checks inside the window
  reported), A3 stop detection (stay points with a jitter skip; medoid shared with A6), LostCase entity
  and repository; LostModeController (one open case per item, item LOST, window recomputed when the
  evidence changes, local path with server fallback, resolve FOUND / NOT_FOUND); Lost Mode screen (header
  naming both checks, grey path with the window highlighted in red and fitted, stop chips and pins,
  pending-check hint that asks about the lost item, no-path banner, resolve buttons); "I lost this" from
  the trip screen's items and from past trips, with confirmation.
- Tests: TC-10, TC-11, TC-12, TC-13, TC-18 (LostCase), Lost Mode widget tests, TC-38 (emulator).

## M4 Departure checks
- Backend: `findPlacesAlong` in the geo Lambda (Places v2 SearchNearby with contacts, stored-use terms,
  parallel searches, dedupe, error mapping) and its IAM.
- App: A6 departure detector (medoid centre, band hysteresis, outside-run replay, stale-fix guard);
  departure checks with answer history; Item state machine; DepartureCheckController (raise, name with a
  timeout, notify, answer, "All good" inbox, restore after restart); departure notifications with All
  good / Check items (background isolate); checklist with the Lost Mode offer; stay pins, pending banner,
  stay chips and "here for N min" on the trip screen; settings screen.
- Fixes from tests, the emulator and self-review: stays after walking were lost; one jitter fix named the
  wrong place; detection died after sign-out; stale fixes; naming could stall the notification.
- Tests: TC-17, TC-18 (Item, Check), TC-24, TC-25, TC-26, TC-36 (emulator), TC-37.

## M3 Start fitcheck, item photos and tagging
- Backend: photo storage (identity-scoped), tag-fitcheck Lambda (one Converse call with all photos,
  JSON extraction with one stricter retry, BR-10 server filter, owner-sub photo check, once-per-trip
  ledger reserved before the call with result replay, daily cap), least-privilege S3 and Bedrock IAM;
  shared Lambda helpers. Built test-first by a workflow agent, adversarially reviewed, fixed.
- App: Item / ItemCategory / Check entities, A1 inventory builder (near-duplicate merge, BR-4
  validation), photo store and tagging adapters (+ fakes), FitcheckController (upload, single tagging
  call, manual entry, confirm), fitcheck and confirm screens (collapsed Skipped list, Try again), item
  thumbnails, trip start with items and the START_FITCHECK check.
- Fix: AppSync error types classified once (`graphQLErrorCode`); transient failures no longer drop
  position batches.
- Tests: TC-07, TC-08, TC-09, TC-22, TC-23, TC-33, TC-34, TC-35.

## M2 Live tracking
- Backend: geo Lambda (`pushPositions`, `getTripPath`) with sub-derived DeviceId, chunking, point-level
  rejection with chunk isolation, pagination with explicit 30-day start, de-duplication; Location Tracker
  (DistanceBased) with least-privilege IAM.
- App: PathPoint + geo math, geolocator source (foreground service), replay source + generated demo
  trace, sqflite position buffer, TrackingController (filter, draw, batch, backoff, final flush), map with
  chunked live path, "Tracking on" pill, one-tap Stop, permission rationale, notification permission
  before tracking, debug overlay.
- Tests: TC-02..TC-06, TC-29..TC-32 (two on an Android 15 emulator).

## M1 Auth and trips
- Backend: owner-scoped Trip, Item, Check, LostCase models (`owner` field locked against reassignment),
  user-pool default auth.
- App: Trip entity + state machine (TC-01, TC-18), offline-first record store with sync (ADR-0009),
  TripController (start/end/list), sign-out that clears local data (FR-1.2), Authenticator wiring,
  home and trip screens.

## M0 Foundation
- Flutter Android app scaffold (minSdk 26, strict analysis, layer folders, architecture test TC-21).
- Amplify Gen 2 backend scaffold (email auth), TypeScript strict + ESLint + Prettier + Vitest, offline
  `npm run synth` check.
- Docs: SRS (IEEE 830), architecture, API, error codes, config, test plan/report, traceability,
  decisions, handoff, ADR 0001-0008, Mermaid diagrams v1; CI workflow; contract fixtures.
