# Progress log

> Read this first when resuming. Updated after every commit.

## Current state

- **Current milestone:** none; M0-M9 are done and tagged on `main` (M9: friends on the map, ask a friend,
  chat; WhatsApp removed). `main` was pushed once (2026-12-19);
  local history was rewritten afterwards, so the next push is a force push (HANDOFF §1).
- **Next (owner):** `docs/HANDOFF.md`: push (§1), bootstrap and deploy the sandbox (§2), then the
  post-deploy checks (§10), the field test on a phone (§7) and the report checks (§9).
- **Blockers:** the sandbox is deployed (2026-12-19) but the account's Bedrock quotas are 0, so AI
  tagging fails until AWS raises them (HANDOFF §3); the phone checks against the sandbox are not run.

## Environment check (2026-12-18)

| Check | Result | Consequence |
|---|---|---|
| `flutter doctor` | Flutter 3.32.6 stable (Dart 3.8.1) at `D:\flutter\flutter` (not on PATH; added per command). Android SDK 35, build-tools 34/35/36, NDK 26/27, JDK 21 (Android Studio JBR). `!` some Android SDK licenses not accepted. | Builds use this SDK. Licenses are not accepted on the user's behalf (legal agreement); if a build needs them it is logged in HANDOFF. |
| `node -v` | v24.11.1 (npm 11.6.2) | OK (Lambda runtime is Node 22, set in `defineFunction`). |
| `aws sts get-caller-identity` | Works (IAM user, default region `ap-south-1`). | Sandbox deploy is attempted in `ap-south-1`. |
| Bedrock Nova Lite in ap-south-1 | `amazon.nova-lite-v1:0` is INFERENCE_PROFILE-only here; profile `apac.amazon.nova-lite-v1:0` is ACTIVE. | `BEDROCK_MODEL_ID=apac.amazon.nova-lite-v1:0`. |
| `.env.local` | **Missing** (no `MAP_API_KEY`). | Map falls back to a key-less style; real Amazon Location style URL is built when the key is present. Logged in HANDOFF. |
| Android devices | None connected. Three existing AVDs under `D:\.android\avd` (first check missed them: `emulator -list-avds` needs `ANDROID_AVD_HOME`). WHPX acceleration usable. | Dedicated AVD `jgr_api35` (API 35) created on `D:\android-avd` in M2 for emulator runs. |
| Disk | C: 37 GB free, D: 175 GB, E: 49 GB. | Emulator image goes on D:. |

## Milestones

| M | Status | Tag |
|---|---|---|
| M0 Foundation | Done | `m0-done` |
| M1 Auth and trips | Done | `m1-done` |
| M2 Live tracking | Done | `m2-done` |
| M3 Fitcheck and tagging | Done | `m3-done` |
| M4 Departure checks | Done | `m4-done` |
| M5 Lost Mode | Done | `m5-done` |
| M6 Places and contact | Done | `m6-done` |
| M7 Loss probability | Done | `m7-done` |
| M8 Hardening and evidence | Done | `m8-done` |

## Milestone entries

### M0 Foundation (2026-12-18)
- **Built:** Flutter Android scaffold (minSdk 26, very_good_analysis, layer folders, core
  `Result`/`AppError`/`Clock`/`AppConfig`/`Log`/`ValueEquality`), Amplify Gen 2 backend (email auth),
  TS toolchain (strict tsc, ESLint, Prettier, Vitest), offline `npm run synth`, CI workflow,
  push-deny settings, contract fixtures, architecture test, coverage gate tool,
  docs skeleton (SRS seeded from the product brief, ARCHITECTURE, API, ERROR_CODES, CONFIG, TEST_PLAN,
  TEST_REPORT, TRACEABILITY, DECISIONS, HANDOFF, ADR 0001-0008, 13 Mermaid diagrams).
- **Requirements:** NFR-8 (TC-21 passing), NFR-12 (matrix skeleton).
- **Tests:** Flutter 6 passed (architecture 5, smoke 1); Vitest 6 passed (fixtures). Analyze: 0 issues.
  `flutter build apk --debug` OK. `npm run check` OK.
- **Not verified:** sandbox deploy (account not CDK-bootstrapped; HANDOFF §2), CI on GitHub (needs a
  push), any device run (no emulator yet).
- **Decisions:** DECISIONS.md M0 #1-16; ADR-0008 (toolchain pinning).

### M1 Auth and trips (2026-12-18)
- **Built:** owner-scoped Trip/Item/Check/LostCase models (owner field locked), Trip entity + state
  machine, `core/json.dart` + `core/enum_wire.dart`, offline-first `RecordTripRepository` with
  idempotent sync (ADR-0009), sqflite + in-memory local stores, Amplify GraphQL adapter, auth gateways,
  TripController, SessionController (sign-out clears cache, refuses to drop unsynced data), home/trip
  screens, Authenticator wiring, bootstrap composition root (Amplify vs fake mode).
- **Requirements:** FR-2.2 Implemented; FR-1.1, FR-1.2, FR-2.1, FR-2.3 Partial (see SRS footnotes).
- **Tests:** Flutter 34 passed (TC-01, TC-18 Trip part, TC-27, TC-28 new); domain coverage 100 %;
  Vitest 6 passed; synth OK.
- **Not verified:** real Cognito sign-in and session persistence; sqflite store on a device.
- **Decisions:** ADR-0009; FR-1.2 kept Partial until a deployed sign-in is possible.

### M2 Live tracking (2026-12-18)
- **Built:** geo Lambda (pushPositions/getTripPath) + Location Tracker + IAM (workflow agent, then an
  adversarial reviewer: 1 major + 4 minor defects found and fixed); PathPoint + geo math; geolocator
  (foreground service) and replay sources; generated demo trace; sqflite/memory position buffers;
  Amplify path store + defensive AWSJSON codec; TrackingController (FR-3.3 filter, NFR-1 draw-first,
  20-point/15 s batching, exponential backoff, forced flush on Stop, startup flush, malformed-batch drop);
  trip screen with MapLibre path, pill, Stop, rationale, notifications-off warning; DeviceNotifier port.
- **Requirements:** FR-2.3, FR-3.1..3.5, NFR-1 Implemented; NFR-4, NFR-5, NFR-6, NFR-7 Partial;
  BR-1 Revised (notification visibility depends on the user's permission on Android 13+).
- **Tests:** Flutter 84 passed (domain coverage 100 %); Vitest 77 passed; synth OK; emulator (Android 15):
  TC-29 replay trip and TC-30 GPS trip passed; screenshot docs/screenshots/m2-replay-trip-map.png.
- **Not verified:** real AWS round trip; field test (battery, locked screen, airplane mode, app kill);
  notice rendering in the shade (posted and active per dumpsys, not drawn on the emulator).
- **Decisions:** DECISIONS #17-32.

### M3 Start fitcheck, item photos and tagging (2026-12-18)
- **Built:** storage resource; tag-fitcheck Lambda (workflow agent, adversarial review: 1 major + 7 minor
  findings, fixed: reserve-before-call ledger, replay, daily cap, error mapping, lenient parsing, no
  existence oracle, conditioned Bedrock grant); Item/ItemCategory/Check entities; A1 inventory builder;
  photo store + tagging adapters and fakes; FitcheckController; fitcheck and confirm screens (collapsed
  Skipped list, Try again); item thumbnails; trip start with items + START_FITCHECK check;
  `graphQLErrorCode` fix (timeouts no longer drop position batches).
- **Requirements:** FR-2.1, FR-4.1..4.5 Implemented; FR-4.6, NFR-9, NFR-11 Partial; NFR-7 still Partial.
- **Tests:** Flutter 133 passed (domain 100 %); Vitest 216 passed; synth OK; emulator TC-29 (full start
  flow) and TC-30 passed.
- **Not verified:** real Bedrock/S3 (no sandbox); NFR-2 latency; tagging quality on real photos.
- **Decisions:** DECISIONS #33-45, ADR-0010.
- **Process note:** the account's 5-hour usage limit stopped two workflows (the session ended once);
  work resumed from this log and the working tree, as designed.

### M4 Departure checks (2026-12-18)
- **Built:** findPlacesAlong (geo Lambda + IAM); A6 detector (medoid centre, band hysteresis, outside-run
  replay, stale-fix guard); Check answer/history and Item state machine; DepartureCheckController (raise,
  name with timeout, notify, answer, quick-answer inbox, restore by path replay); LocalNotifier with the
  background "All good" isolate; checklist with Lost Mode offer; trip screen pins, banner, chips, stay
  timer; settings.
- **Requirements:** FR-5.1-5.4, FR-5.6-5.8 Implemented; FR-5.5, NFR-2 Partial (A2 part in M5; field
  latency).
- **Tests:** Flutter 196 passed (domain 99.1 %); Vitest 245 passed; synth OK; emulator TC-36 passed with a
  real "All good" tap.
- **Found and fixed:** stays after walking lost (TC-17), jitter capture naming the wrong place (emulator),
  departure checks dead after sign-out (Riverpod 3 reuse), stale fixes, naming stalls, attach failure
  wedging detection, tap before the navigator.
- **Not verified:** real Places search results (sandbox not deployed), locked-screen timing, OEM battery
  killers.
- **Decisions:** DECISIONS #46-58.

### M5 Lost Mode (2026-12-19)
- **Built:** A2 lost window, A3 stop detection (stay points, medoid shared with A6), LostCase entity and
  repository, LostModeController (one open case per item, item LOST, window recomputed on new evidence,
  local path with server fallback, resolve FOUND / NOT_FOUND), Lost Mode screen (header, grey path with
  the red window segment, stop chips and pins, pending-check hint asking about the lost item, no-path
  banner), "I lost this" from the trip screen and past trips.
- **Requirements:** FR-6.1-6.3, FR-5.5, FR-4.6 Implemented; NFR-3 Partial (window 390 ms on the
  emulator; places in M6); NFR-9 Partial (final review in M8).
- **Tests:** Flutter 237 passed (domain 97.5 %); Vitest 245 passed; synth OK; emulator TC-38 passed twice
  after one unexplained first-run failure.
- **Not verified:** the server-path fallback against AWS; stop chips in the sped-up demo.
- **Decisions:** DECISIONS #59-66.

### M6 Places and contact (2026-12-19)
- **Built:** A5 place sampling (stops first, path every 100 m, 10 queries), place candidates (deduped,
  distance from the path, time nearby, 150 m drop, interim FR-8.1 order), `tel:` / `wa.me` links,
  `lostPlacesProvider` (keyed on the window, no automatic retry, snapshot saved on the LostCase), Lost
  Mode places list with Call and WhatsApp, loading / Retry / empty states.
- **Requirements:** FR-7.1-7.3 Implemented; FR-8.1 Partial (interim order); NFR-3 Partial (window
  390-409 ms, demo places 705-753 ms on the emulator; real place search not measured).
- **Tests:** Flutter 261 passed (domain 99.0 %); Vitest 245 passed; synth OK; emulator TC-38: run 1
  failed on an ambiguous finder, runs 2 and 3 passed; in run 3 a real tap on Call opened the Phone app.
- **Not verified:** real Amazon Location place search and its latency; WhatsApp on a device (not
  installed on the emulator); in run 3 two of the three Backs out of the Phone app were sent by hand.
- **Decisions:** DECISIONS #67-74.

### M7 Loss probability (2026-12-19)
- **Built:** A4 loss score in `candidatesAlong` (Σ dt · e^(−d/40 m), dt capped at 30 min, estimate =
  score / Σ), unlisted stops as candidates, "Estimate: N %" on the top 5 Lost Mode rows, estimate in the
  LostCase snapshot (older snapshots show none).
- **Requirements:** FR-8.1 Implemented; NFR-3 Partial (window 390-788 ms, demo places 705-1105 ms on the
  emulator).
- **Tests:** Flutter 272 passed (domain 99.0 %); Vitest 245 passed; synth OK; emulator TC-38: run 1
  failed on a tap race in the test (fixed), run 2 passed with A4 estimates and no manual steps.
- **Not verified:** A4 on real Amazon Location results (sandbox not deployed); unlisted stops on the
  device (the sped-up demo has no stop of 3 min in fix time, DECISIONS #65).
- **Decisions:** DECISIONS #75-80.

### M8 Hardening and evidence (2026-12-19)
- **Built:** past trip rows with time, length, distance and stays (FR-2.4); trip deletion (FR-2.5): geo
  Lambda `deleteTripData` (tracker history, ledger entry overwritten without item names) with its IAM,
  the app deleting local points, photos and records in a retryable order and taking down the trip's
  check notifications; "Delete trip" with a confirm dialog. Fixes: map updates after the map's screen
  closed (found on the emulator), the items sheet popping home when swiped away during a deletion, UTC
  dates in past trip titles. Final docs: DEMO_SCRIPT, LIMITATIONS, REPORT_OUTLINE (with the screenshot
  list and the worked lost case), class diagram from the code, final SRS / TRACEABILITY / TEST_REPORT.
- **Requirements:** FR-2.4, FR-2.5 Implemented; NFR-6, NFR-8, NFR-9, NFR-12 Implemented; NFR-7 and BR-5
  Partial (two-user check needs the sandbox); NFR-10 Partial (emulator only). Final count: FR 31
  Implemented, 2 Partial; NFR 5 Implemented, 7 Partial.
- **Tests:** Flutter 284 passed (domain 126, application 80, data 31, presentation 42, architecture 5;
  domain 99.0 %); Vitest 265 passed in 8 files; synth OK; emulator TC-38: run 1 found the map defect,
  runs 2 and 3 (run 3 on the final code) passed with the past trip row and the deletion on the device.
- **Not verified:** trip deletion and the two-user check against AWS (sandbox not deployed); a physical
  phone, API 26 and the field test; rendering of the Mermaid diagrams; the chapter-2 links of the report
  outline (found by search, not opened).
- **Decisions:** DECISIONS #81-91.

### Housekeeping (2026-12-19)
- **Built:** `package-lock.json` synced with `package.json` (CI's `npm ci` refused the old lockfile);
  local-only tool files kept out of the repository; README gains the full command list; docs refer to
  the product brief instead of a file that is no longer in the repository. Local history was rewritten,
  so the next push replaces `main` on GitHub (HANDOFF §1).
- **Tests:** fresh-clone replay of the CI steps: before the fix `npm ci` exit 1 and the Flutter steps
  exit 0; after it `npm ci` and `npm run check` exit 0 (Vitest 265, synth OK).
- **Not verified:** the GitHub Actions run after the next push.

### M9 Friends, shared searches and chat (2026-12-19)
- **Built:** WhatsApp button and message removed from Lost Mode places (FR-7.3 withdrawn; Call stays).
  `social` Lambda (11 custom operations, pure `logic.ts` over a `Db` port, `db.ts` for DynamoDB) over one
  table with TTL and a 4-action IAM grant. App: social entities and rules (`friends.dart`: rounding,
  freshness, ordering, the share snapshot, code normalisation), `SocialService` port with the Amplify
  adapter and the `LocalSocialService` demo world, `LocationSource.current()`, `FriendsController`,
  `PresenceController`, `ShareController`; Friends screen, "Ask a friend" sheet in Lost Mode, the
  shared-search screen with map, places and chat, the Friends button with a badge on Home; trip deletion
  also deletes the trip's searches; sign-out forgets friends. Fix found in the docs pass: positions are
  shown only while the friend's sharing is on (a send could race the switch).
- **Requirements:** FR-9.1-9.6 Implemented (footnotes 22-24: not against AWS); BR-11, BR-12 Implemented;
  FR-7.3 Not implemented (withdrawn). Final count: FR 36 Implemented, 2 Partial, 1 Not implemented
  (withdrawn); NFR 5 Implemented, 7 Partial.
- **Tests:** Flutter 340 passed (domain 139, application 102, data 39, presentation 55, architecture 5;
  domain 97.5 %); Vitest 330 passed in 11 files; synth OK (social IAM: GetItem, Query, PutItem,
  DeleteItem on the table); emulator friends_test: run 1 failed on an off-screen header in the test,
  run 2 passed (1 min 18 s, reply after 9 s, search ended).
- **Not verified:** the social Lambda and table against AWS and two users on two phones (sandbox not
  deployed, HANDOFF §10); push notifications (not built); the chat and presence over a real network.
- **Decisions:** DECISIONS #92-104, ADR-0011.

### Sandbox deployment (2026-12-19)
- **Built:** CDK bootstrap of ap-south-1 and the first `npm run sandbox` deploy (owner's approval).
- **Tests:** the deployed social Lambda answers (empty overview, AUTH_REQUIRED, FORBIDDEN); Bedrock
  Converse refused with ThrottlingException because every Bedrock quota in the account is 0; the app
  analyzes and builds with the real outputs.
- **Not verified:** anything on a phone against the sandbox (none connected); tagging (quota).

### M10 Stitch UI (2026-12-19)
- **Built:** the UI from the Stitch project "Pastel Pink Theme UI" (design system "Jhumka Rose &
  Coral"): `theme.dart` (colour, radius and motion tokens; bundled Plus Jakarta Sans, Lato, Spline
  Sans Mono with tabular figures), a new Home (rose header with the stacked wordmark and jhumka,
  Friends bell, search over past trips, All / Active / Past / Friends chips, Start trip or Active Trip
  and Lost Mode cards, latest items, past trips, Profile tab, notched nav with a spring centre button),
  the sign-in page with the portrait, `motion.dart` (launch Jhumka Wipe, sway, pop-in, slide-up,
  shimmer while tagging, radar pulse on "Tracking on", Found it sparkles; all finite and off with
  reduced motion), checklist rows that swipe to With me or Missing, token colours on the map, a rose
  Android launch background. Device tests run with `BACKEND=fake` now that the outputs file is real.
- **Requirements:** no FR status changed; NFR-6, NFR-8 and NFR-9 gain M10 tests; NFR-3 stays Partial
  with slower M10 timings recorded (footnote 15).
- **Tests:** Flutter 351 passed (11 new: motion 5, home_screen 4, checklist_screen 2; domain 97.5 %);
  Vitest 330 passed, synth OK; analyze and format clean; four mutation checks caught. Emulator
  lost_mode_test: runs 1-4 failed on test setup (Amplify mode, a tap during the banner's slide, a
  second emulator breaking the watcher), run 5 passed with one Back sent by hand after the slow first
  dialer launch. Hand walk-through of every changed screen (`docs/screenshots/m10-*.png`); the launch
  wipe seen in a profile build.
- **Not verified:** signing in on the new page (seen once, not used); the M10 UI on a physical phone,
  other screen sizes and TalkBack; why the Lost Mode window took 1026-1712 ms in the M10 runs. Not
  built: dashed path, Breadcrumb Rewind, curved-wave nav, carousel, checkmark morph (DECISIONS #114).
  The launcher icon is still Flutter's.
- **Decisions:** DECISIONS #105-116.
