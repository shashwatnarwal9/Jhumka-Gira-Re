# Report outline

Written in M8, extended in M9. Every fact below is taken from this repository; the file it comes from is
named so it can be checked and quoted. Numbers are from real runs recorded in `docs/TEST_REPORT.md`.

## 1. Introduction

- **Background:** small items (jhumkas, rings, watches, sunglasses, keys) get lost in markets, cafés and
  events; by the time the loss is noticed nobody knows *when* it happened, so nobody knows *where* to go
  back to (`docs/SRS.md` §1.2).
- **Problem identification:** location timelines record where you went, not where the item was last with
  you; Bluetooth tags need a tag on the item, which does not fit an earring or a ring (chapter 2).
- **Problem statement:** given a recorded path and a few moments where the user confirmed what they still
  had, find the stretch of path where an item went missing and the places along it, ranked, with a way
  to contact them.
- **Motivation:** everyday users, often in India, carrying small valuables through crowded places
  (`docs/SRS.md` §2.3); the name means "the jhumka fell".
- **Objectives** (numbered, checkable; status at the end of M9, see 7.5):
  1. Build a trip inventory from one fitcheck photo session, AI-tagging only losable categories
     (FR-4.1-4.6, BR-3, BR-10).
  2. Record the path live, without losing points offline (FR-3.1-3.5, NFR-1, NFR-5).
  3. Ask "Still have everything?" when the user leaves a stay of 10 min or more (FR-5.1-5.8, NFR-2).
  4. Compute and highlight the lost window from answered checks within 1 s (FR-6.1-6.3, NFR-3).
  5. List and rank the places along the window, with one-tap Call (FR-7.1, FR-7.2, FR-8.1).
  6. Keep every user's data private and deletable (NFR-6, NFR-7, BR-5, BR-8).
  7. Leave a software-engineering trail: SRS, design, ADRs, tests traced to requirements, domain line
     coverage of 90 % or more (NFR-8, NFR-12).
  8. Let friends help: see friends who share on a map, ask a nearby friend to look at the places, and
     chat about it, without exposing more than a rounded position or one lost window (FR-9.1-9.6,
     BR-11, BR-12).
- **Scope:** `docs/SRS.md` §1.2 (Must F1-F7 and F9, Should F8, the out-of-scope list).
- **Target users:** `docs/SRS.md` §2.3.
- **Contributions:** departure checks as evidence instead of repeated photos (ADR-0004); the lost window
  over answered checks only (A2, BR-6); a dwell-and-distance place score with unlisted stops (A4,
  DECISIONS #75-78); category allow-list enforced in the prompt and in the Lambda (ADR-0007);
  one-AI-call-per-trip ledger with conditional S3 writes (ADR-0010); offline-first record sync
  (ADR-0009); consent-first, rounded, short-lived friend presence and a shared search that is a copy of
  one window, not access to the trip (ADR-0011).
- **Organisation:** chapters 2-8 below.

## 2. Literature review and existing systems

Links found by web search on 2026-12-19; the build did not open the pages, so check each one before
citing it (HANDOFF §9). Only what the search results stated is used.

| System | How it finds an item | Fits a jhumka or a ring? | Says when it was lost? | Source |
|---|---|---|---|---|
| Apple AirTag and Find My | Bluetooth accessory located by a crowdsourced network of Apple devices that report its approximate location to the owner | Needs a tag attached to the item | No; shows where the tag is now | [Apple Support 104978](https://support.apple.com/en-hk/104978) |
| Samsung Galaxy SmartTag2 and SmartThings Find | Bluetooth LE and UWB tag; the Galaxy Find Network takes over out of range; needs a Galaxy phone with Android 11+ | Needs a tag | No | [Samsung SmartTag2](https://www.samsung.com/us/mobile-accessories/galaxy-smarttag2-black-ei-t5600bbegus/), [Samsung newsroom](https://news.samsung.com/global/introducing-new-samsung-galaxy-smarttag2-smarter-ways-to-keep-track-of-valuables) |
| Tile (Life360) | Bluetooth LE tag with no GPS; the phone supplies the location; last-seen place on a map; other users' phones report a lost tag | Needs a tag | Last seen, not when it left you | [Life360: how Tile trackers work](https://www.life360.com/blog/how-do-tile-trackers-work-long-distance) |
| Google Maps Timeline | A personal map of routes and places built from Location History | No item model | No; knows where you were, not what you had | [Google Maps Help 6258979](https://support.google.com/maps/answer/6258979?hl=en) |
| Delhi Police Lost Report | Online lost-article report with a digitally signed copy; a FOUND search by report number | Any item | No; a report after the fact | [NCeG case study](https://www.nceg.gov.in/assets/pdf/LostReportApplication_CaseStudy.pdf), [FOUND FAQ](https://lostfound.delhipolice.gov.in/FoundFAQ.pdf) |

**Gap:** tags need hardware on the item, timelines know nothing about items, and lost-and-found portals
start after the loss. None narrows *when* an untaggable item went missing. Jhumka Gira Re combines the
path with the user's own confirmations ("All good" when leaving a place) to bound that time.

## 3. Requirements analysis

- **FR and NFR tables with final status:** `docs/SRS.md` §3.2-3.3. FR: 33 (31 Implemented, 2 Partial:
  FR-1.1 and FR-1.2 need the deployed Cognito). NFR: 12 (5 Implemented: NFR-1, 6, 8, 9, 12; 7 Partial:
  NFR-2, 3, 4, 5, 7, 10, 11). The numbered status notes under each table explain every Partial and
  every deviation.
- **Business rules:** `docs/SRS.md` §3.4; BR-1 Revised (notification may be refused on Android 13+),
  BR-5 Partial (two-user check not run), the other eight Implemented (`docs/TRACEABILITY.md`).
- **Hardware and software requirements:** an Android 8.0+ phone with GPS and camera; development on
  Windows 11. Stack with pinned versions: `docs/TEST_REPORT.md` Environment (Flutter 3.32.6, Dart 3.8.1,
  flutter_riverpod 3.3.2, maplibre_gl 0.22.0, geolocator 14.0.2, flutter_local_notifications 20.1.0,
  amplify_flutter 2.6.5; Node 22 Lambdas, @aws-amplify/backend 1.25.1, aws-cdk-lib 2.268.0, TypeScript
  5.9.3, Vitest 5.1.2), ADR-0008 (toolchain pinning), `app/pubspec.yaml`, `package.json`.
- **Roles and permission matrix:** `docs/SRS.md` §3.5 with the enforcement table.
- **Use cases:** `docs/diagrams/use-case.mmd`, table and detailed UC-04, UC-05, UC-06 in
  `docs/SRS.md` §3.6.
- **Constraints, assumptions, dependencies:** `docs/SRS.md` §2.4-2.5.

## 4. System architecture and design

`docs/ARCHITECTURE.md` covers each item; diagrams are in `docs/diagrams/` (index in ARCHITECTURE §9).

- **Overall and frontend layers:** `architecture.mmd`; presentation → application → domain ← data,
  enforced by `app/test/architecture_test.dart` (TC-21).
- **Backend:** Amplify Gen 2 (Cognito, AppSync + DynamoDB models, two Lambdas, S3, Amazon Location
  Tracker and Places, Bedrock Nova Lite through the APAC inference profile); `amplify/backend.ts`.
- **Data model:** `er.mmd`; path points in the tracker, not DynamoDB (ADR-0003).
- **API:** `docs/API.md`, `docs/ERROR_CODES.md`, shared fixtures in `contracts/fixtures/`.
- **Authentication and authorization:** owner rules, identity-scoped S3, DeviceId from `sub`
  (`docs/SRS.md` §3.5).
- **Data flow:** `seq-position-push.mmd`, `seq-fitcheck-tagging.mmd`, `seq-departure-check.mmd`,
  `seq-lost-mode.mmd`, `seq-ask-friend.mmd` (M9).
- **Class diagram:** `class.mmd` (redrawn from the code in M8, F9 classes added in M9).
- **State machines:** `state-trip.mmd`, `state-item.mmd`, `state-check.mmd`.
- **Algorithms A1-A6 with formulas:** `docs/ARCHITECTURE.md` algorithm table. A4:
  score(c) = Σᵢ dtᵢ · e^(−d(pᵢ, c)/λ), λ = 40 m, dtᵢ = tᵢ₊₁ − tᵢ capped at 30 min (the last point up to
  the window end); candidates more than 150 m from every window point are dropped; estimate = score /
  Σ score. Activity diagram of A6: `activity-stay-leave.mmd`.
- **Deployment:** `deployment.mmd`; the sandbox commands in `docs/HANDOFF.md` §2.

## 5. Implementation

- **Process:** one branch per milestone, a plan first (`docs/plans/M0.md`-`M9.md`), TDD for the domain
  and the Lambda logic, Conventional Commits, local merge and tag per milestone (`docs/PROGRESS.md`).
- **Timeline (git tag dates, author time):** first commit 2026-12-18 00:13; `m0-done` 2026-12-18 05:25,
  `m1-done` 05:38, `m2-done` 10:50, `m3-done` 22:19, `m4-done` 22:58; `m5-done` 2026-12-19 05:49,
  `m6-done` 06:24, `m7-done` 06:43, `m8-done` 07:21, `m9-done` (this milestone). Regenerate with
  `git log -1 --format=%ad <tag>` for each tag.
- **Modules and key code excerpts** (one section per module):
  - Domain: `lost_window.dart` `lostWindow` (A2), `place_candidates.dart` `candidatesAlong` (A4),
    `departure_detector.dart` `onFix` (A6), `stop_detector.dart` `detectStops` (A3),
    `place_sampler.dart` `placeSamples` (A5), `inventory_builder.dart` `buildInventory` (A1),
    `trip.dart` state machine.
  - Application: `trip_controller.dart` `deleteTrip` (FR-2.5 order), `tracking_controller.dart` `flush`
    (buffer, backoff), `departure_check_controller.dart` `answer`, `lost_mode_controller.dart`.
  - Data: `record_trip_repository.dart` (offline-first sync, ADR-0009), `api_codec.dart` (AWSJSON as a
    string or an object), `local_notifier.dart` (background "All good").
  - Presentation: `trip_map.dart` (incremental lines, pins), `lost_mode_screen.dart`,
    `friends_screen.dart` and `share_screen.dart` (M9).
  - Friends (M9): `friends.dart` (`coarsen`, `friendsByDistance`, `buildShareSnapshot`),
    `friends_controller.dart` (`PresenceController` throttle, `ShareController` polling),
    `amplify/functions/social/logic.ts` (`getSocial`, `shareLost`, the participant check).
  - Backend: `amplify/functions/tag-fitcheck/logic.ts` (ledger reserve, one Converse call, BR-10
    filter), `amplify/functions/geo/logic.ts` (`deviceIdFor`, chunked pushes), `places.ts`,
    `delete.ts`.
- **Lines of code** (`wc -l` at `m9-done`; `m8-done` in brackets): `app/lib` 9556 (7720) without the
  generated `amplify_outputs.dart` (domain 2359, application 1651, data 2135, presentation 3038, core
  263, plus `main.dart` and `bootstrap.dart`); `app/test` 6970 (5856); `app/integration_test` 644
  (434); `amplify` sources 2183 (1456); backend tests 2869 (2134).

## 6. Testing and validation

- **Strategy:** `docs/TEST_PLAN.md` (failure-weighted, rules proven where they live, deterministic).
- **Environment:** `docs/TEST_REPORT.md` Environment; commands in `README.md`.
- **Results summary per test file (M9 final run):**

  | Suite | Files and counts | Total |
  |---|---|---|
  | Flutter domain | departure_detector 20, place_candidates 15, friends 13, inventory_builder 12, item 12, lost_window 11, trip 11, check 10, geo_math 9, place_sampler 6, stop_detector 6, departure_settings 4, lost_case 4, item_category 3, path_point 3 | 139 |
  | Flutter application | friends_controller 21, tracking 19, departure_check_controller 17, lost_mode_controller 16, fitcheck 13, trip 12, session 4 | 102 |
  | Flutter data | contract 19, record_trip_repository 13, replay_location_source 4, api_codec 3 | 39 |
  | Flutter presentation | lost_mode_screen 17, friends_screen 12, trip_screen 7, home 7, checklist 5, confirm_inventory 5, item_thumbnail 2 | 55 |
  | Flutter architecture | architecture_test 5 | 5 |
  | Vitest | tag-fitcheck logic 132, geo logic 66, social logic 47, places 28, geo delete 12, fixtures 10, social contract 10, geo contract 7, tag-fitcheck contract 7, data schema 6, social db 5 | 330 |
  | Device (emulator) | TC-29 replay trip, TC-30 GPS + foreground service, TC-36 departure check + All good, TC-38 Lost Mode to deletion, TC-47/TC-48 friends, ask a friend and chat | 5 tests |

  Domain line coverage 97.5 % (827/848); `flutter analyze`, `dart format`, tsc, eslint, prettier clean.
- **Test case table:** `docs/TEST_REPORT.md` (TC-01 to TC-48).
- **Security validation:** TC-06 (client device and user ids ignored for push, read and delete), TC-20
  offline part (owner-only schema), photo `owner-sub` checks with identical "not available" answers,
  synthesized IAM statements (TEST_REPORT M2, M3, M8, M9), errors never carry AWS messages (Vitest);
  friends (M9): positions only to accepted friends while sharing is on and only for 24 h, a shared
  search only to its two participants (FORBIDDEN, the same answer as for a missing one), identity only
  from `sub` (TC-43, TC-45, the social contract test); no secrets in git (`.gitignore`: `.env.local`, `amplify_outputs.dart`).
- **Testing not executed:** `docs/TEST_REPORT.md` "Not executed" (no AWS deployment, no field test, no
  physical phone, no two-user check, diagrams not rendered).

## 7. Results and discussion

### 7.1 Implemented features
F1-F9 per `docs/SRS.md` §3.2 (FR-7.3, WhatsApp, withdrawn in M9); the demo flow is `docs/DEMO_SCRIPT.md`.

### 7.2 Walkthrough with screenshots (screenshot list)

| File (`docs/screenshots/`) | Shows | Taken in |
|---|---|---|
| `m2-replay-trip-map.png` | Live path on the map, "Tracking on" pill, Stop | M2, TC-29 |
| `m4-departure-notification.png` | "You just left Cafe X after 1 min. Still have everything?" with All good | M4, TC-36 |
| `m5-lost-mode.png` | Lost Mode header and the red window over the grey path | M5, TC-38 run 2 |
| `m6-lost-mode-places.png` | Places along the window with Call and WhatsApp (interim order; WhatsApp removed in M9) | M6, TC-38 |
| `m6-call-dialer.png` | The Phone app opened by a real tap on Call, number filled, no call placed | M6, TC-38 run 3 |
| `m7-lost-mode-estimates.png` | A4 ranking with "Estimate: N %" | M7, TC-38 run 2 |
| `m8-past-trip.png` | Past trip row "19 Dec, 7:08 AM · 4 min · 1.1 km · 2 stays" | M8, TC-38 run 2 |
| `m8-delete-dialog.png` | "Delete this trip?" over the trip's items sheet | M8, TC-38 run 2 |
| `m9-friends-map.png` | Friends screen: code K7Q2MX, sharing on, Asha's pin "Seen 4 min ago", Kabir accepted | M9, TC-47/TC-48 run 2 |
| `m9-lost-mode-places.png` | Lost Mode with Call only (no WhatsApp) and the "Ask a friend" button | M9, TC-48 run 2 |
| `m9-ask-a-friend.png` | "Ask a friend to look": Asha (nearest, seen 4 min ago) first, then Kabir | M9, TC-48 run 2 |
| `m9-shared-search-chat.png` | Shared search: red window, place pins, "Chat with Asha", the message and Asha's reply | M9, TC-48 run 2 |

Not captured (HANDOFF §9): the fitcheck capture and confirm screens with "Skipped (2)", the checklist,
the settings screen, and anything on a physical phone.

### 7.3 Worked example of one lost case (emulator, TC-38 M8 run 2)
- Trip started 7:08 AM IST on 19 Dec 2026 with the START_FITCHECK check (every item present).
- Replayed walk at ×10 with `DWELL_MINUTES=1`: the Cafe X departure check was answered "All good" in the
  app; the Shop Y departure check was answered with "silver jhumka, left ear" missing.
- A2 window: from the Cafe X departure 01:39:55 UTC (7:09:55 AM IST) to the Shop Y departure 01:41:50 UTC
  (7:11:50 AM IST); L = Cafe X, M = Shop Y. Shown 809 ms after tapping Find it.
- A4 output (nearest distance from the window path, time within 80 m, estimate): Shop Y 2.5 m, 99 s,
  53.5 %; Shoe Mart 9.5 m, 102 s, 29.1 %; Bangle Stand 10.8 m, 11 s, 9.8 %; Book Stall 13.6 m, 10 s,
  4.8 %; Chai Corner 18.5 m, 6 s, 2.2 %; Cafe X 62.2 m, 1 s, 0.7 %.
- **A4 arithmetic, worked by hand** (the unit test `place_candidates_test.dart` "worked example"): a
  window of two points, 25 min at a café (0 m from it), then 1 min at a shop 80 m away, λ = 40 m:
  - café: 1500 s · e⁰ + 60 s · e⁻² = 1500 + 8.12 = 1508.12
  - shop: 1500 s · e⁻² + 60 s · e⁰ = 203.00 + 60 = 263.00
  - estimates: 1508.12 / 1771.12 = 85.15 % and 263.00 / 1771.12 = 14.85 % (the test checks both to
    within 0.05 points).
  The emulator numbers come from the same formula over the window's replayed fixes; Shop Y outranks
  Shoe Mart, which had 3 s more nearby, because e^(−2.5/40) = 0.94 against e^(−9.5/40) = 0.79.

### 7.4 Requirement-to-implementation mapping
`docs/TRACEABILITY.md` (every FR, NFR and BR with code paths, tests and status).

### 7.5 Achievement of objectives

| # | Status | Evidence |
|---|---|---|
| 1 | Met with the fake tagger on the device; Bedrock path tested with mocks | TC-07-09, TC-22, TC-23, TC-29 |
| 2 | Met on the emulator; offline and duplicate-free upload tested on the host | TC-03-05, TC-29, TC-32 |
| 3 | Met on the emulator; locked-screen latency not measured | TC-17, TC-24-26, TC-36 |
| 4 | Met: window in 390-809 ms in every emulator run that timed it (seven) | TC-10-13, TC-38 |
| 5 | Met with demo places; real place search not run | TC-14-16, TC-38 |
| 6 | Implemented; two-user AppSync check not run | TC-06, TC-19, TC-20 offline, TC-40 |
| 7 | Met | TC-21, coverage 97.5 %, this outline |
| 8 | Met in local mode on the emulator (demo friends); two real users on AWS not run | TC-41-48 |

### 7.6 Performance measurements
NFR-1 (fix drawn before upload; test), NFR-2 (notification posted at leave confirmation, about 30-40 s
after crossing 40 m at walking pace; naming capped at 8 s), NFR-3 (window 390-809 ms, demo places
705-1171 ms, `docs/SRS.md` footnote 15 and TEST_REPORT M5-M8). Battery, tagging latency and real
place-search latency were not measured.

### 7.7 Limitations
`docs/LIMITATIONS.md`.

### 7.8 Technical challenges and solutions (`docs/DECISIONS.md`)
- GPS jitter dragged a stay's mean centre to the wrong café; a dwell-weighted medoid fixed it (#48).
- Android 13+ shows no foreground-service notice without POST_NOTIFICATIONS; the app asks before
  tracking (#29-30, BR-1 revised).
- Concurrent tagging calls could each be billed; a conditional S3 ledger reserves the call first
  (ADR-0010).
- Without `s3:ListBucket` a missing S3 key answers 403; ledger lookups list the exact key (#82).
- Integration tests drop device taps unless told otherwise; real Call taps needed
  `shouldPropagateDevicePointerEvents` (#73).
- A map update in flight when its screen closed crashed into the destroyed map; updates now stop at
  dispose (#90).
- A position send racing "sharing off" could write after the delete and stay visible to friends;
  positions are now shown only while the friend's sharing is on, checked when reading (#104).
- Granting S3 to a function through `defineStorage` creates a stack cycle; grants live in `backend.ts`
  (`docs/ARCHITECTURE.md`).
- Nova Lite in ap-south-1 is reachable only through the APAC inference profile (`docs/PROGRESS.md`
  environment check).

## 8. Conclusion and future scope
- **Conclusion:** F1-F9 are built and tested on the host and on an emulator; the AWS backend is written,
  synthesized and tested with mocks but not deployed (HANDOFF §2).
- **Future scope:** deploy and run the not-executed checks (TC-20 with two users, real tagging, places
  and deletion); a field test on a phone; target SDK 36 for Play; queued deletions while offline; A4
  calibrated on real losses; conflict handling for edits on two phones; push notifications or AppSync
  subscriptions for friend requests and chat; blocking and reporting users; iOS (out of scope today).

## Appendices
- **A. API operations and error codes:** `docs/API.md`, `docs/ERROR_CODES.md`.
- **B. Data model, enums, configuration and environment variables:** `docs/diagrams/er.mmd`; enums in
  `app/lib/domain/entities/` (TripStatus, ItemStatus, ItemCategory, CheckType, CheckStatus, AnsweredVia,
  LostOutcome); `docs/CONFIG.md` (`--dart-define` values, Lambda environment).
- **C. Design-stage model versus final implementation:**

  | Design stage | Final | Why |
  |---|---|---|
  | `deleteTripData` deletes records, photos and history and returns counts (original brief) | The Lambda deletes the tracker history and the ledger's item names; the app deletes records and photos with the owner's permissions; result `{deleted: {history, ledger}}` | Least privilege; the Lambda cannot derive the photo prefix; the tracker reports no count (DECISIONS #83) |
  | WhatsApp button with a prefilled message for places (FR-7.3) | Removed in M9; Call only | The owner's request (#92) |
  | A4 in a separate `loss_scorer.dart` (class diagram v1) | Inside `candidatesAlong` | One pass computes distance, time nearby and score (#75, ADR-0005 amended) |
  | Candidates are listed places only | Stops with no place within 60 m become "Unlisted place where you stopped" | Small stalls are missing from place data (#76) |
  | A6 stay centre as a mean | Dwell-weighted medoid | One jitter fix dragged the mean ~50 m (#48) |
  | BR-1: notification always visible | Revised for Android 13+ when notifications are refused | The user can refuse them (#29-30) |
  | Records written straight to AppSync | Offline-first local store with a sync queue | NFR-5 in places with poor signal (ADR-0009) |
  | Tagging limit tracked with the Trip record | S3 ledger with conditional writes | The trip does not exist on the server while tagging (ADR-0010) |
  | Lost Mode reads the path from the server | The phone's buffer first, the server as fallback | Works offline and faster (#60) |
