# Test report

Only results from real runs in this repository are recorded here. Anything not run is listed under
"Not executed" with the reason. Screenshot paths (`docs/screenshots/...`) refer to the local copies;
they are not published in git.

## Environment

| Item | Value |
|---|---|
| OS | Windows 11 Home 10.0.26300 |
| Flutter / Dart | 3.32.6 stable / 3.8.1 |
| Node / npm | 24.11.1 / 11.6.2 (Lambda runtime: Node 22) |
| Key packages | flutter_riverpod 3.3.2, maplibre_gl 0.22.0, geolocator 14.0.2, flutter_local_notifications 20.1.0, amplify_flutter 2.6.5, very_good_analysis 9.0.0; @aws-amplify/backend 1.25.1, aws-cdk-lib 2.268.0, vitest 5.1.2, typescript 5.9.3 |

## Runs

### M0 (2026-12-18)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `dart format --output=none --set-exit-if-changed lib test tool` (app) | clean |
| `flutter test` (app) | 6 passed, 0 failed (`architecture_test.dart` 5, `presentation/app_smoke_test.dart` 1) |
| `flutter build apk --debug` (app) | Built `app-debug.apk` (Gradle 333 s; non-fatal Kotlin incremental-cache warning caused by project and pub cache on different drives) |
| `npm run typecheck` / `lint` / `format:check` (root) | clean |
| `npm test` (root) | 6 passed, 0 failed (`contracts/fixtures.test.ts`: fixture string/object forms agree) |
| `npm run synth` (root) | cloud assembly synthesized (auth stack) |
| `npm run check` (root) | exit 0 (typecheck + eslint + prettier + vitest + synth) |

### M1 (2026-12-18)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `dart format --output=none --set-exit-if-changed lib test tool` (app) | clean |
| `flutter test --coverage` (app) | 34 passed, 0 failed: architecture 5, domain/entities/trip 11, data/record_trip_repository 9, application/trip_controller 6, application/session_controller 2, presentation/home_screen 1 |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 100.0 % (54/54) |
| `npm run check` (root) | exit 0; Vitest 6 passed; synth OK with Trip/Item/Check/LostCase models (owner-reassignment warning resolved by locking the `owner` field) |

### M2 (2026-12-18)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `flutter test --coverage` (app) | 84 passed, 0 failed (architecture 5, domain 23, data 25, application 26, presentation 5) |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 100.0 % (82/82) |
| `npm run check` (root) | exit 0: tsc, eslint, prettier, Vitest 77 passed (geo logic 66, geo contract 5, fixtures 6), synth OK |
| Synthesized IAM (cdk.out) | geo function: `geo:BatchUpdateDevicePosition`, `geo:GetDevicePositionHistory` on the tracker ARN only |
| `flutter test integration_test/replay_trip_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=30 --dart-define=DEV_OVERLAY=true` | 1 passed (49 s); screenshot `docs/screenshots/m2-replay-trip-map.png` |
| `flutter test integration_test/gps_trip_test.dart -d emulator-5554` (location + notifications granted with `adb shell pm grant`, fixes via `adb shell cmd location providers set-test-provider-location gps`) | 1 passed (22 s); `dumpsys activity services`: `GeolocatorLocationService isForeground=true types=0x00000008` (location); `dumpsys notification`: active record on channel "Trip tracking", flags `ONGOING_EVENT|NO_CLEAR|FOREGROUND_SERVICE`, importance LOW |

Device: Android emulator `jgr_api35` (Android 15 / API 35, google_apis_playstore x86_64, WHPX), key-less
MapLibre demo style (no `MAP_API_KEY`).

Observations:
- The emulator's notification shade did not draw the (LOW-importance) tracking notice although the
  notification manager lists it as active; to be confirmed on a physical device (field test list).
- Without `POST_NOTIFICATIONS` (first GPS run) the notice is not posted at all on Android 13+; fixed by
  requesting the permission before tracking (DECISIONS #29).
- The geo Lambda's adversarial review (workflow) found 1 major + 4 minor defects, all fixed before these
  runs (DECISIONS #26).

### M3 (2026-12-18)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `dart format --output=none --set-exit-if-changed lib test tool integration_test` (app) | clean |
| `flutter test --coverage` (app) | 133 passed, 0 failed (new: item_category, item, check, inventory_builder, fitcheck_controller, api_codec, confirm_inventory_screen, item_thumbnail tests) |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 100.0 % (268/268) |
| `npm run check` (root, run from `/E/...`: Vitest fails to start from a lowercase `e:` path) | exit 0: tsc, eslint, prettier, Vitest 216 passed (tag-fitcheck logic 132, tag-fitcheck contract 7, geo logic 66, geo contract 5, fixtures 6), synth OK |
| Synthesized IAM, tag-fitcheck role | `s3:GetObject` on `fitchecks/*`; `s3:GetObject/PutObject/DeleteObject` on `tagging-ledger/*`; `s3:ListBucket` with `s3:prefix` `tagging-ledger/*`; `bedrock:InvokeModel` on the APAC Nova Lite profile, and on the foundation model only with `bedrock:InferenceProfileArn` = that profile |
| `flutter test integration_test/replay_trip_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=30` (permissions granted on install) | 1 passed (51 s): full start flow on the device (Start trip → fitcheck with a stand-in photo → Tag my items with the fake tagger → confirm → tracking) |
| `flutter test integration_test/gps_trip_test.dart -d emulator-5554` (before the final Dart changes) | 1 passed (26 s) |

Observations:
- The first replay re-run failed: on a fresh install Android 13+ shows the POST_NOTIFICATIONS dialog when
  tracking starts, and the test also checked the pill before tracking had started. Fixed in the test
  (wait for the pill; grant on install); the app behaviour is correct (Android asks the user).
- The tag-fitcheck adversarial review (1 major, 7 minor findings) and its fixes are summarised in
  DECISIONS #41-42.

### M4 (2026-12-18)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `dart format --output=none --set-exit-if-changed lib test tool integration_test` (app) | clean |
| `flutter test --coverage` (app) | 196 passed, 0 failed, counted per file from `flutter test --reporter json`: domain 84 (departure_detector 20, check 10, item 12, departure_settings 4, trip 11, inventory_builder 12, geo_math 9, item_category 3, path_point 3), application 60 (tracking 19, departure_check_controller 17, fitcheck 13, trip 8, session 3), data 27, presentation 20 (trip_screen 6, checklist 5, confirm 5, home 2, thumbnail 2), architecture 5 |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 99.1 % (456/460) |
| `npm run check` (root, from `/E/...`) | exit 0: tsc, eslint, prettier, Vitest 245 passed (tag-fitcheck logic 132, geo logic 66, places 28, geo contract 7, tag-fitcheck contract 7, fixtures 6), synth OK |
| `aws geo-places search-nearby --region ap-south-1 --query-position 77.2167 200 ...` (deliberately invalid) | `ValidationException: 'QueryPosition[1]' must be between -90 and 90`: Places v2 is served in ap-south-1 and the credentials reach it; no search performed |
| `flutter test integration_test/departure_check_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1` with the watcher script granting permissions and tapping "All good" through uiautomator | 1 passed (2 min 9 s): check raised after ~104 s and named "Cafe X"; notification posted ("You just left Cafe X after 1 min. Still have everything?", screenshot `docs/screenshots/m4-departure-notification.png`); the watcher tapped the real "All good" action; the app recorded the check ANSWERED via NOTIFICATION_ACTION with every item present (`ALL_GOOD_PATH notification tap`) |

Observations:
- The first TC-36 run failed: the stay was named "Juice Bar". Reproduced on the host by replaying the demo
  trace (TC-37): one jitter fix followed by a long silence dragged the dwell-weighted mean ~50 m. Fixed with
  a dwell-weighted medoid (DECISIONS #48); the second device run named Cafe X.
- That run's `uiautomator` dump failed because Git Bash rewrote `/sdcard/...` into a Windows path
  (`MSYS_NO_PATHCONV=1` fixes it); the second run tapped the action.

### M5 (2026-12-18/19)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `dart format --output=none --set-exit-if-changed lib test tool integration_test` (app) | clean |
| `flutter test --coverage` (app) | 237 passed, 0 failed, counted per file from `flutter test --reporter json`: domain 105 (departure_detector 20, lost_window 11, stop_detector 6, lost_case 4, check 10, item 12, trip 11, inventory_builder 12, geo_math 9, departure_settings 4, item_category 3, path_point 3), application 70 (tracking 19, departure_check_controller 17, fitcheck 13, lost_mode_controller 10, trip 8, session 3), data 27, presentation 30 (lost_mode_screen 9, trip_screen 7, checklist 5, confirm 5, home 2, thumbnail 2), architecture 5 |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 97.5 % (594/609); uncovered: the `props` getters of `LostWindow` and `Stop` and the two M4 lines |
| `npm run check` (root, from `/E/...`) | exit 0: tsc, eslint, prettier, Vitest 245 passed (backend unchanged in M5), synth OK |
| `flutter test integration_test/lost_mode_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1` with a watcher granting permissions on install (run 1) | failed after 5 min 10 s: `No pending check at Cafe X`. This run had no diagnostics yet (see below) |
| same, run 2 (diagnostics added) | 1 passed (4 min 9 s): pending checks at Cafe X and Shop Y; Cafe X answered All good and Shop Y with the jhumka missing, both in the app; Lost Mode header "Lost between 11:30 PM (left Cafe X, all good) and 11:32 PM (left Shop Y, missing)" over the grey path with the window in red (screenshot `docs/screenshots/m5-lost-mode.png`); one open LostCase, item LOST; Found it resolved it FOUND |
| same, run 3 (timing probe added) | 1 passed (4 min 6 s): `LOST_MODE_WINDOW_MS 390`, i.e. the window text appeared 390 ms after tapping Find it (includes up to ~0.4 s of test polling) |

Observations:
- Run 1 is not explained: it failed before the wait reported anything, and runs 2 and 3 (same app code,
  fresh install each time) passed. The permission watcher granted after 57 polls in run 1 and 50-53 in the
  others. A late POST_NOTIFICATIONS grant on first launch (the M4 issue) is plausible but not shown. On
  timeout the wait now prints the departures, the tracking state and the fix count.
- No stop chips appear in the sped-up demo: at ×10 the 15-min Shop Y stay is 90 s of fix time, below A3's
  3 min (DECISIONS #65). Stops are covered by TC-13 and the Lost Mode widget tests.

### M6 (2026-12-19)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `dart format --output=none --set-exit-if-changed lib test tool integration_test` (app) | clean (118 files) |
| `flutter test --coverage --reporter json` (app) | 261 passed, 0 failed, counted per file: domain 120 (departure_detector 20, item 12, inventory_builder 12, lost_window 11, trip 11, check 10, geo_math 9, place_candidates 9, place_sampler 6, stop_detector 6, departure_settings 4, lost_case 4, item_category 3, path_point 3), application 75 (tracking 19, departure_check_controller 17, lost_mode_controller 15, fitcheck 13, trip 8, session 3), data 27, presentation 34 (lost_mode_screen 13, trip_screen 7, checklist 5, confirm 5, home 2, thumbnail 2), architecture 5 |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 99.0 % (676/683); below 100 %: stop_detector 92.6 %, departure_detector 96.3 %, lost_window 97.8 %, check 99.2 % |
| `npm run check` (root, from `/E/...`) | exit 0: tsc, eslint, prettier, Vitest 245 passed in 6 files (backend unchanged in M6), synth OK |
| `flutter test integration_test/lost_mode_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1` with the watcher (run 1) | failed after 3 min 45 s: the finder for "silver jhumka, left ear" matched both the checklist row and the trip screen's item chip during the route transition. The test now looks for the `SwitchListTile` |
| same, run 2 | 1 passed (4 min 32 s): `LOST_MODE_WINDOW_MS 409`, `PLACES_MS 753`, demo places listed with Shop Y. The watcher's `adb shell input tap` on Call never reached the app: integration tests drop device pointer events unless `shouldPropagateDevicePointerEvents` is set (the binding printed "Some possible finders for the widgets at Offset(315.4, 582.9)" instead of tapping) |
| same, run 3 (device taps propagated during the Call step; app lifecycle recorded) | 1 passed (6 min 34 s): `LOST_MODE_WINDOW_MS 403`, `PLACES_MS 705`. The real tap on Shop Y's Call opened `com.google.android.dialer` with +910000000002 filled in and no call placed (`docs/screenshots/m6-call-dialer.png`); the test asserted the app went paused and came back resumed. The watcher's one Back only closed the dialpad; two more Backs were sent by hand, and the watcher now repeats Back until the app is in front. Found it then resolved the case FOUND |

Observations:
- With the interim order, Shoe Mart (9 m from the path) is listed above Shop Y (2 m): both show "1 min
  nearby" in the sped-up demo and the time nearby differs by seconds
  (`docs/screenshots/m6-lost-mode-places.png`). A4 (M7) weighs distance.
- The finder output at the end of run 2's log is the test binding's debug print for the dropped device
  tap, not a failure.

### M7 (2026-12-19)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `dart format --output=none --set-exit-if-changed lib test tool integration_test` (app) | clean (118 files) |
| `flutter test --coverage --reporter json` (app) | 272 passed, 0 failed, counted per file: domain 126 (place_candidates 15, the other domain files as in M6), application 76 (lost_mode_controller 16), data 27, presentation 38 (lost_mode_screen 17), architecture 5 |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 99.0 % (693/700) |
| `npm run check` (root, from `/E/...`) | exit 0: tsc, eslint, prettier, Vitest 245 passed in 6 files (backend unchanged in M7), synth OK |
| `flutter test integration_test/lost_mode_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1` with the watcher (run 1) | failed after 1 min 50 s: `tap(find.text('Answer'))` found no widget. The test saw the pending check in the controller state and tapped before the trip screen had been pumped with the banner. The test now waits for the banner itself |
| same, run 2 | 1 passed (4 min 35 s), no manual steps: `LOST_MODE_WINDOW_MS 788`, `PLACES_MS 1105`; A4 order Shop Y 53.5 % (2.5 m, 99 s nearby), Shoe Mart 29.1 % (9.5 m, 102 s), Bangle Stand 9.8 %, Book Stall 4.8 %, Chai Corner 2.2 %, Cafe X 0.7 % (62 m); "Estimate: N %" on the top rows (`docs/screenshots/m7-lost-mode-estimates.png`); the real tap on Shop Y's Call opened the Phone app, the watcher pressed Back three times and the app came back (lifecycle paused → resumed); Found it resolved the case |

Observations:
- A4 now lists Shop Y (2.5 m from the path) above Shoe Mart (9.5 m) although Shoe Mart had 3 s more
  nearby: the distance decay e^(−d/40 m) separates them, as intended.
- The window and places timings (788 ms, 1105 ms) are higher than in M6 (403 ms, 705 ms) on the same
  emulator; both stay inside NFR-3 (1 s, 8 s). Single runs; no load control.

### M8 (2026-12-19)

| Command (in) | Result |
|---|---|
| `flutter analyze` (app) | No issues found |
| `dart format --output=none --set-exit-if-changed lib test tool integration_test` (app) | clean (118 files) |
| `flutter test --coverage --reporter json` (app) | 284 passed, 0 failed, counted per file: domain 126 (as in M7), application 80 (departure_check_controller 17, tracking 19, lost_mode_controller 16, fitcheck 13, trip 12, session 3), data 31 (record_trip_repository 13, contract 12, api_codec 3, replay_location_source 3), presentation 42 (lost_mode_screen 17, trip_screen 7, home 6, checklist 5, confirm 5, thumbnail 2), architecture 5 |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 99.0 % (693/700) |
| `npm run check` (root, from `/E/...`) | exit 0: tsc, eslint, prettier, Vitest 265 passed in 8 files (tag-fitcheck logic 132, geo logic 66, places 28, geo delete 12, geo contract 7, tag-fitcheck contract 7, fixtures 7, data schema 6), synth OK |
| Synthesized IAM, geo role (`npm run synth` output) | `geo:BatchUpdateDevicePosition`, `geo:GetDevicePositionHistory`, `geo:BatchDeleteDevicePositionHistory` on the tracker ARN; `s3:PutObject` on `<bucket>/tagging-ledger/*`; `s3:ListBucket` on the bucket with `StringLike s3:prefix tagging-ledger/*`; `geo-places:SearchNearby` on `provider/default` |
| `flutter test integration_test/lost_mode_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1` with the watcher (run 1, M5-M8 steps) | failed after 4 min 37 s. The M5-M7 steps passed again (`LOST_MODE_WINDOW_MS 732`, `PLACES_MS 1059`, Shop Y 53.2 %, the real Call tap opened the Phone app, lifecycle paused → resumed). Leaving Lost Mode closed the trip screen underneath while its map was being updated, and the app raised an uncaught `PlatformException` ("Calling getSourceAs when a newer style is loading/has loaded") from `TripMap._syncPins`. Fixed in the app (DECISIONS #90) |
| same, run 2 | 1 passed (4 min 54 s), no manual steps: `LOST_MODE_WINDOW_MS 809`, `PLACES_MS 1171`; A4 order Shop Y 53.5 %, Shoe Mart 29.1 %, Bangle Stand 9.8 %, Book Stall 4.8 %, Chai Corner 2.2 %, Cafe X 0.7 %; Call opened the Phone app and three Backs brought the app back; Stop, then the past trip row "19 Dec, 7:08 AM · 4 min · 1.1 km · 2 stays" (`docs/screenshots/m8-past-trip.png`); Delete trip → "Delete this trip?" (`docs/screenshots/m8-delete-dialog.png`) → Delete → "Trip deleted"; afterwards the sqflite store had no trip, items, checks or lost cases for it, the position buffer no points, and its photo file was gone (`TRIP_DELETED 1 photos`: the device flow takes no item photo). The sheet's swipe-away guard and the local-time title were committed after this run (host tests cover them) |
| same, run 3 (the final M8 code, commit `b4ca0ed`) | 1 passed (4 min 48 s), no manual steps: `LOST_MODE_WINDOW_MS 807`, `PLACES_MS 1136`; Shop Y 53.3 %, Shoe Mart 29.1 %, Bangle Stand 9.8 %, Book Stall 4.9 %, Chai Corner 2.2 %, Cafe X 0.7 %; Call opened the Phone app, three Backs brought the app back; "19 Dec, 7:16 AM · 4 min · 1.1 km · 2 stays"; Delete trip removed the records, points and photo file as in run 2 |

Observations:
- `SqfliteLocalStore` and `SqflitePositionBuffer` run in every device test since M2 (`bootstrap.dart` uses
  them with the fake backend); runs 2 and 3 checked their `deleteTrip` on the device.
- The window and places timings stay inside NFR-3 (1 s, 8 s) but vary between runs on the same emulator
  (window 390-809 ms, places 705-1171 ms since M5); no load control.

### Housekeeping (2026-12-19)

The first push ran CI on GitHub and it failed (red mark on the commit; the run's log is in the private
repository and was not read here). The workflow's steps were replayed on fresh clones (Windows host,
`TZ=UTC` for Node):

| Command (in) | Result |
|---|---|
| `npm ci` (fresh clone of the pushed commit) | exit 1: "`npm ci` can only install packages when your package.json and package-lock.json [...] are in sync [...] Missing: @opentelemetry/core@2.0.0 from lock file"; every backend step after it fails |
| `flutter pub get`, `dart run tool/ensure_outputs.dart`, `dart format`, `flutter analyze`, `flutter test --coverage`, `dart run tool/coverage_gate.dart` (same clone, app) | exit 0 each |
| `npm install --package-lock-only`, then `npm ci` (fresh clone of the fix) | exit 0 |
| `npm run check` (same clone) | exit 0: Vitest 265 passed in 8 files, synth OK |

### M9 (2026-12-19)

| Command (in) | Result |
|---|---|
| `npm run check` (root, from `/E/...`) | exit 0: tsc, eslint, prettier, Vitest 330 passed in 11 files (tag-fitcheck logic 132, geo logic 66, social logic 47, places 28, geo delete 12, fixtures 10, social contract 10, geo contract 7, tag-fitcheck contract 7, data schema 6, social db 5), synth OK |
| `npm ci`, then `TZ=UTC npm run check` (fresh clone of `m9-friends` at `cd0602f`, as CI runs it) | exit 0 each: 1065 packages installed from the lockfile; Vitest 330 passed, synth OK |
| Synthesized template (`npm run synth` output) | social role: `dynamodb:GetItem`, `dynamodb:Query`, `dynamodb:PutItem`, `dynamodb:DeleteItem` on the social table only; table `PAY_PER_REQUEST`, TTL on `expiresAt` enabled, deletion policy Delete |
| `dart format --output=none --set-exit-if-changed lib test tool integration_test` (app) | clean (129 files) |
| `flutter analyze` (app) | No issues found |
| `flutter test --coverage --reporter json` (app) | 340 passed, 0 failed, counted per file: domain 139 (friends 13 new), application 102 (friends_controller 21, session_controller 4), data 39 (contract 19, replay_location_source 4), presentation 55 (friends_screen 12, home_screen 7), architecture 5 |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 97.5 % (827/848) |
| `flutter test integration_test/friends_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay` (local mode, app code of commit `deff168`), run 1 | failed after 56 s: the test looked for "You asked Asha to look", the header at the top of the reversed chat list, which was scrolled off the emulator's screen. The app was right (the widget test finds the header); the expectation was removed from the device test |
| same, run 2 | 1 passed (1 min 18 s), no manual steps: Friends screen with name Riya and code K7Q2MX, sharing switched on, Asha's pin "Seen 4 min ago", Kabir's request accepted (`docs/screenshots/m9-friends-map.png`); a seeded ended trip in Lost Mode with "Lost between … (left Cafe X, all good) and … (left Shop Y, missing)", Call buttons and no WhatsApp button (`m9-lost-mode-places.png`); "Ask a friend to look" with Asha first (`m9-ask-a-friend.png`); the shared search opened, the message sent, and Asha's demo reply shown 9 s later (`m9-shared-search-chat.png`); End search → back in Lost Mode with no searches left |

Mutation checks (each change made by hand, the named tests failed, then the code was restored and they
passed): social Lambda without the participant check, without rounding, or with positions for pending
requests; app without rounding (2 failed), without the 5-minute throttle (3), without the permission
check (1), deleting a trip while ignoring a failed share deletion (1), sending while sharing is off (1),
sign-out keeping the friends list (1), the chat clearing the text on a failed send (1), the friends map
showing every position (caught once the "older than 24 h" widget test was added).

Found in the docs pass: a position send that passed the "sharing on" check could land after "sharing
off" deleted the row and stay visible to friends for up to 24 h. The test "a send that lands after
switching off is still not shown" was written first and failed (1 failed of 47); `getSocial` now checks
the friend's sharing flag when reading; the contract fixture gained the friends' profile rows (Kabir
sharing, so his INCOMING edge alone hides his position). Vitest then 330 passed (the run above).

### Sandbox deployment (2026-12-19, approved by the owner)

| Command (in) | Result |
|---|---|
| `npx aws-cdk@latest bootstrap aws://<account>/ap-south-1` (root) | `CDKToolkit` created; environment bootstrapped |
| `npm run sandbox` (root) | deployed in 337 s; AppSync endpoint in ap-south-1; `app/lib/amplify_outputs.dart` written (git-ignored) |
| `aws lambda invoke` on the deployed social Lambda (three events) | `getSocial` for a new identity → `{"profile":null,"friends":[],"shares":[]}` (table, env and IAM work); no identity → AUTH_REQUIRED; `getShare` of a search not shared with the caller → FORBIDDEN |
| `aws bedrock-runtime converse` with `apac.amazon.nova-lite-v1:0` (one 5-token request) | ThrottlingException "Too many tokens per day". Service Quotas in ap-south-1: Nova Lite cross-region requests per minute 0 (not adjustable), tokens per minute 0, tokens per day 0; no Bedrock model in the region has a non-zero daily token quota. Tagging cannot run until AWS raises it (HANDOFF §3) |
| `flutter analyze`, `flutter build apk --debug` (app, with the real `amplify_outputs.dart`) | No issues found; APK built |

### M10 (2026-12-19)

| Command (in) | Result |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test tool integration_test` (app) | clean (132 files) |
| `flutter analyze` (app) | No issues found |
| `flutter test --coverage` (app) | 351 passed, 0 failed (M9's 340 plus 11: motion 5, home_screen 4, checklist_screen 2) |
| `dart run tool/coverage_gate.dart` (app) | domain/ line coverage 97.5 % (827/848); M10 changed no domain code |
| `flutter build apk --debug` (app) | built |
| `TZ=UTC npm run check`, then `TZ=UTC npx vitest run` (root; M10 changed no backend code) | exit 0, synth OK; Vitest 330 passed in 11 files |
| `flutter run` on emulator-5554 (local mode, replay, debug), driven by hand with `adb` taps and screenshots | Home with the stacked wordmark, chips, Start trip / Lost Mode cards (`docs/screenshots/m10-home.png`), the Active Trip card and latest-items strip (`m10-home-active-trip.png`), the Profile tab (`m10-profile.png`), Friends, Fitcheck, Your items, the trip screen with the "Tracking on" pill, the departure banner, the checklist with a real swipe marking the jhumka Missing (`m10-checklist-missing.png`), Lost Mode with places and estimates, the "Found it" sparkles (`m10-found-it-sparkles.png`), the Past filter (`m10-past-trips.png`; rose path and crimson pins after the colour change) |
| `flutter run --profile` on emulator-5554 | the Jhumka Wipe curtain seen sliding off Home in the frames. In debug builds the first frame takes longer than the wipe, so the wipe starts after the first frame and holds the curtain 450 ms |
| `flutter test integration_test/lost_mode_test.dart -d emulator-5554 --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1` with the watcher (run 1) | failed after 48 s: no "Stop" after starting a trip. The app ran in Amplify mode (`BACKEND=auto` with the real `amplify_outputs.dart` since the sandbox deployment); the exact cause in that mode was not established |
| same (run 2, screenshots every 3 s) | failed after 37 s: the app opened on the new sign-in screen (portrait, title, Email, Password, Sign In, "Forgot your password?", "Create an account"), so no trip could start. The device tests now pass `--dart-define=BACKEND=fake` (DECISIONS #116) |
| same with `--dart-define=BACKEND=fake` (run 3) | failed after 4 min 52 s. Both departure checks fired; the Shop Y "Answer" tap missed (hit-test warning: it landed on the map) because the banner was still sliding up. The test now waits 1 s after the banner appears; the helper resumes a trip through the "Active Trip" card and scrolls the past-trip row into view |
| same (run 4) | failed after 5 min 21 s at `CALL_LIFECYCLE []`: an offline `emulator-5560` (not started by this work) appeared, so the watcher's `adb` commands failed with "more than one device/emulator" and the Call was never tapped. The steps before passed: Cafe X and Shop Y checks, Lost Mode window `LOST_MODE_WINDOW_MS 1712`, `PLACES_MS 2938`, six candidates with Shop Y first (52.3 %). The watcher now sets `ANDROID_SERIAL` |
| same (run 5) | 1 passed (18 min 9 s) with one manual step: the Phone app opened from the real Call tap, but it was slow on its first launch and the watcher's two Back presses left it in front, so the test stalled with the app in the background; one more Back was sent by hand with `adb` and the test went on. `LOST_MODE_WINDOW_MS 1026`, `PLACES_MS 1558`, `CALL_LIFECYCLE` inactive → hidden → paused → hidden → inactive → resumed, Found it, Stop, `PAST_TRIP 19 Dec, 4:51 PM · 17 min · 1.1 km · 2 stays`, the delete dialog, `TRIP_DELETED 1 photos` |

Mutation checks (each change made by script, the named test failed, then the file was restored from a
copy): the launch wipe absorbing taps instead of ignoring them (the wipe test failed), the sparkles never
removing themselves (sparkle test), the Home search ignoring the query (search test), the checklist
treating a 10 px drag as a swipe (short-swipe test).

The NFR-3 window times in runs 4 and 5 (1712 ms, 1026 ms) are slower than the 390-809 ms of M5-M8 and
over the 1 s target; the second emulator was on the machine during both runs and the cause was not
isolated (SRS footnote 15).

### Release build and tagging check (2026-12-20, after M13)

- **Secret and deploy:** `NVIDIA_API_KEY` stored as the sandbox secret (SSM SecureString at the path
  `ampx` uses; the interactive `ampx sandbox secret set` would not take piped input). `npm run sandbox`
  from `main` (c36f35d): deployment completed in 109 s. The tagging Lambda now reports
  `TAGGING_PROVIDER=nvidia` and the secret reference; `amplify_outputs.dart` did not change.
- **Tagging today:** a direct request to NVIDIA with the app's portrait image returned 503 "content
  safety screening is temporarily unavailable" three times (11:20-11:33). Bedrock Nova Lite returned
  ThrottlingException "Too many tokens per day". So no photo was tagged; the app falls back to adding
  items by hand until one of them answers.
- **Release APK** (`flutter build apk --release`, map key only as a define): built, 113 MB; `aapt`
  shows label "Jhumka Gira Re", minSdk 26, target 35 and the adaptive icon; the compiled code holds
  the live user pool id and the map key, and no NVIDIA key.
- **Not verified:** the APK on a device or emulator; a tagged photo end to end.

### M13 (2026-12-20)

- **Portrait logo:** the round badge, launcher icons (legacy PNGs and an adaptive icon), README logo and
  social preview were generated from the owner's portrait art and inspected as images.
- **Suites (branch `m13-portrait-logo`):** Flutter 353 passed (1 new), analyze and format clean; the new
  header test fails with the old header (jhumka image). Prettier clean on the docs.
- **Build:** `flutter build apk --debug` succeeded, so the adaptive-icon XML, colour and foreground
  resources compile.
- **Not verified:** the icon on a launcher and the map marker on a device (no emulator run); the
  GitHub social preview needs the manual upload in HANDOFF §12.

### M11 NVIDIA tagging (2026-12-20)

| Command (in) | Result |
|---|---|
| `TZ=UTC npx vitest run amplify/functions/tag-fitcheck/logic.test.ts` before the change (the new NVIDIA block written first) | 15 failed, 133 passed: the tests ran against the Bedrock path |
| same after the change | 148 passed |
| `npx tsc --noEmit -p amplify`, `npx prettier --check`, `npx eslint amplify` (root) | clean, except one `no-non-null-assertion` error in the owner's uncommitted edit of `amplify/data/resource.test.ts`, which is not part of this change |
| `TZ=UTC npx vitest run` (root) | 350 passed in 11 files (16 new NVIDIA cases, plus the 4 `id` cases from the owner's working copy that M12 later committed); the contract test sets `TAGGING_PROVIDER=bedrock` for its Nova Lite fixture |
| `npm run synth` (root) | synth ok, with the `NVIDIA_API_KEY` secret on tag-fitcheck |
| Live: the real `tagFitcheck` (S3 faked) against `integrate.api.nvidia.com` with the app's portrait image | 503 after 837 ms, returned as NETWORK_OFFLINE with the log `{"service":"nvidia","httpStatus":503}` (no key, no photo data) |
| Live: raw requests (NVIDIA's own sample with its example image URL; our base64 photo; ours with thinking off) | each 503 `content safety screening is temporarily unavailable`; the same for nemotron-3.5-super-vl, qwen4-35b-a3b and inkling-2-mini with the same key; the key itself lists 33 models |
| Retry loop every 2 min, 10:27-11:06 | 20 tries, all 503 with the same message; NVIDIA's API did not recover, so no image was tagged |

### M12 (2026-12-20)

- **Deployed API, before the fix:** as the sample user, `createTrip` with a client id returned
  "Unauthorized on [id]" whatever the selection set; without an id it succeeded. The generated
  `Mutation.createTrip` auth resolver listed the owner's allowed fields without `id`.
- **Fix deployed** (`npm run sandbox`, 121 s; the deploy ran from the shared working folder, which then
  also held the unfinished `m11-nvidia-tagging` work). After it: `createTrip` with a client id
  succeeded for every selection set; a create that sets `owner` to another value returned "Not
  Authorized to access createTrip on type Mutation".
- **Sample data:** `scripts/seed_sample.py` wrote 3 trips, 9 items, 7 checks; `pushPositions` accepted
  30, 32 and 42 points with none rejected; read back through `listTrips` / `listItems` / `listChecks`
  / `getTripPath` with the same counts.
- **Suites (branch `m12-sample-data`):** Vitest 334 passed (4 new), synth OK, typecheck, ESLint and
  Prettier clean; Flutter 352 passed (1 new), analyze and format clean; the new header test fails on
  the old wordmark.
- **Not verified:** the logo marker on a device (the symbol size of 0.35 is a guess) and the app syncing
  records to the deployed API end to end (the seed used the same GraphQL operations as the app).

## Test case table

`TC-ID | Module | Scenario | Requirement(s) | Expected | Actual | Status`

| TC | Module | Scenario | Req. | Expected | Actual | Status |
|---|---|---|---|---|---|---|
| TC-01 | trip_test, trip_controller_test | Start a second trip while one is ACTIVE | FR-2.2, BR-2 | TRIP_ALREADY_ACTIVE; still one trip | Err(TRIP_ALREADY_ACTIVE); state keeps only `trip-1` | Pass |
| TC-18 (Trip) | trip_test | ENDED → ACTIVE, ENDED → ENDED | §5.6 | throws ILLEGAL_STATE_TRANSITION | AppError(ILLEGAL_STATE_TRANSITION) thrown for both | Pass |
| TC-27 | session_controller_test | Sign-out with synced data; with unsynced data (offline) | FR-1.2 | cache cleared after sync; refused until confirmed | cleared, server kept 1 record; refused with NETWORK_OFFLINE, cleared after confirm | Pass |
| TC-28 | trip_controller_test | Start trip | FR-2.1 | ACTIVE trip at clock time | ACTIVE, startedAt = fake clock time | Pass |
| TC-02 | tracking_controller_test, trip_screen_test | Location denied / prompt denied / permanently denied / services off | FR-3.1 | no tracking; rationale or settings offered | Err(LOCATION_PERMISSION_DENIED / …PERMANENTLY_DENIED / LOCATION_SERVICES_OFF), stream not listened, rationale + "Allow location"/"Open settings" shown | Pass |
| TC-03 | geo_math_test, tracking_controller_test | Fix with 80 m accuracy | FR-3.3 | discarded | not drawn, not buffered; 50 m kept | Pass |
| TC-04 | tracking_controller_test | 40 fixes offline, reconnect | FR-3.4, NFR-5 | all uploaded once, buffer empty | 1 failed attempt during backoff, then 40 unique points in one upload, pending 0 | Pass |
| TC-05 | geo logic.test.ts | pushPositions with 23 points | FR-3.4 | batches within the 10-update limit | 3 BatchUpdateDevicePosition calls (10, 10, 3), accepted 23 | Pass |
| TC-06 | geo logic.test.ts | Client sends deviceId/userId | NFR-7, BR-5 | ignored; DeviceId from identity.sub | every update uses `<sub>_<tripId>` | Pass |
| TC-29 | replay_trip_test (emulator) | Replayed trip | FR-3.5, FR-3.3, NFR-1 | tracked and drawn | tracking on, >10 points, all ≤ 50 m, Stop returns home | Pass |
| TC-30 | gps_trip_test (emulator) | GPS trip with injected fixes | FR-3.2, NFR-6 | FGS type location; fixes reach the path | FGS isForeground types=0x8; ≥ 3 points; notice active in NotificationManager | Pass |
| TC-31 | trip_controller_test | End trip | FR-2.3 | tracking stops, flush, distance stored | stream cancelled, tracking off, distance 22.2 m for 3 fixes | Pass |
| TC-32 | trip_controller_test, tracking_controller_test | Leftover points at startup; whole-call VALIDATION_ERROR | FR-3.4, NFR-5 | uploaded at startup; batch dropped from queue, kept locally | 1 point uploaded on build; pending 0, local path 20, later uploads continue | Pass |
| TC-07 | tag-fitcheck logic.test.ts | Model answer wrapped in prose / a code fence; one unusable item among 11; long names | FR-4.2 | parsed; bad items dropped individually | prose and fenced JSON parsed; 11 of 12 kept from one call; names cut to 80 chars | Pass |
| TC-08 | tag-fitcheck logic.test.ts, fitcheck_controller_test | Invalid schema twice; cut off at max_tokens | FR-4.4 | TAGGING_INVALID_OUTPUT after one stricter retry; manual entry offered | exactly 2 Converse calls, second carries the stricter / "cut off" instruction; app switches to manual entry and can still start the trip | Pass |
| TC-09 | tag-fitcheck logic.test.ts, fitcheck_controller_test | Second fitcheck; 6th item photo; concurrent calls; daily cap | FR-4.1, FR-4.5, BR-3 | FITCHECK_ALREADY_TAKEN; TOO_MANY_PHOTOS; one billed call | client and server refuse the second call; 6th photo refused with zero AWS calls; 3 concurrent calls → 1 Converse call; cap → RATE_LIMITED with zero calls | Pass |
| TC-22 | tag-fitcheck logic.test.ts | Model returns t-shirt, jeans, sneakers, phone, AirPods, jhumka, keys | FR-4.3, BR-10 | only jhumka and keys kept | jhumka + keys in items; the other five in skipped with their categories | Pass |
| TC-23 | tag-fitcheck logic.test.ts, inventory_builder_test | The same watch in two photos | FR-4.2 | one item, two source photos | Lambda keeps the merged entry with [0, 1]; app merges two near-identical watch names into one item with [0, 1] | Pass |
| TC-33 | confirm_inventory_screen_test | Skipped collapsed; remove/add; Try again after a transient failure; no retry once spent | FR-4.3, FR-4.4, BR-4 | as described | all 5 widget cases pass | Pass |
| TC-34 | item_thumbnail_test | Thumbnail of an item's source photo; manual item placeholder | FR-4.6 | photo / placeholder | file image of the source photo; placeholder icon | Pass |
| TC-35 | api_codec_test | AppSync error types | FR-3.4, NFR-5 | outages retryable, malformed requests not | 7 transient types → NETWORK_OFFLINE; Unauthorized → FORBIDDEN; validation/unknown → VALIDATION_ERROR | Pass |
| TC-17 | departure_detector_test, departure_check_controller_test | 9-min stay; 12-min stay then leave; 40 m jitter; one vs two fixes beyond 75 m; band fix breaking a run; inaccurate and stale fixes; two stays; walking only; restart | FR-5.1, FR-5.2, BR-9 | no check / exactly one check; jitter never leaves | all 13 detector cases and the controller cases pass (one check per stay, none for 9 min or walking) | Pass |
| TC-18 (Item, Check) | item_test, check_test | Every Item transition outside the diagram; re-answering START_FITCHECK; present and missing overlap | §5.6 | ILLEGAL_STATE_TRANSITION / VALIDATION_ERROR | all illegal pairs throw (incl. FOUND → MISSING); legal ones pass | Pass |
| TC-24 | departure_check_controller_test, TC-36 | "All good" recorded in the background | FR-5.3 | ANSWERED, all present, via NOTIFICATION_ACTION, without opening the app | host: applied from the inbox; emulator: real action tapped, check ANSWERED via NOTIFICATION_ACTION | Pass |
| TC-25 | departure_check_controller_test, trip_screen_test | Notification permission denied | FR-5.5 | check created, PENDING, shown in the app | no notification; PENDING check named; banner with Answer opens the checklist | Pass |
| TC-26 | departure_check_controller_test, checklist_screen_test | Mark an item missing | FR-5.4, FR-5.6 | item MISSING; Lost Mode offered | MISSING saved; dialog "silver jhumka is missing"; Find it opens Lost Mode | Pass |
| TC-36 | departure_check_test (emulator) | Replayed demo trip, DWELL_MINUTES=1 | FR-5.1-5.3 | named PENDING check + notification; All good answers it | see the M4 run above | Pass |
| TC-37 | departure_detector_test | Demo trace through A6 at speeds 1 and 10 | FR-5.1, FR-5.2 | stays named Cafe X and Shop Y | both speeds: [Cafe X, Shop Y] (was [Juice Bar, Shop Y] before the medoid fix) | Pass |
| TC-10 | lost_window_test, lost_mode_controller_test, lost_mode_screen_test | Present at start, All good leaving Cafe X, missing leaving Shop Y | FR-6.1, BR-6 | window from the Cafe X departure to the Shop Y departure | domain: 40 → 92 min, L = Cafe X, M = Shop Y; controller: case saved with that window, item LOST, keys untouched; screen: header names both checks, red segment shorter than the path, blue and red pins | Pass |
| TC-11 | lost_window_test, lost_mode_controller_test, lost_mode_screen_test, home_screen_test | No later missing mark | FR-6.1 | ends now on an active trip, at the trip end on an ended one | `endsNow` with end = clock time; ended trip ends at `endedAt`; "Lost since <trip start time> (trip start)" + "Last confirmed at the trip start."; a past trip shows "(trip end)" | Pass |
| TC-12 | lost_window_test, lost_mode_controller_test, lost_mode_screen_test | PENDING check inside the window | FR-5.5, BR-6 | not evidence; offered; answering narrows the window | start stays at the trip start, the check is in `pendingInside`; answered from Lost Mode with the LOST item present, the start moves to 30 min and the hint disappears; item stays LOST | Pass |
| TC-13 | stop_detector_test | Stops of 12 and 25 min; walking only; 2-min pause; one jitter fix in a stop; stop in progress | A3 | two stops; none; none; one; counted to the given end | 2 stops within 30 m of 300 m / 700 m lasting 12-13 / 25-26 min; none; none; one stop of 14-15 min; `departedAt` = end | Pass |
| TC-18 (LostCase) | lost_case_test, lost_mode_controller_test, lost_mode_screen_test | Resolve a case twice; FOUND vs NOT_FOUND | FR-6.3, §5.6 | second resolve refused | second resolve throws / returns Err(ILLEGAL_STATE_TRANSITION); FOUND → item FOUND; NOT_FOUND → item stays LOST, reopening shows the closed case and opens no second one | Pass |
| TC-38 | lost_mode_test (emulator) | Replayed demo trip; answers in the app; Lost Mode; (M6) places and a real Call tap | FR-6.1-6.3, FR-5.6, FR-7.1, FR-7.2, NFR-3 | window Cafe X → Shop Y; open case; item LOST; window within 1 s; places listed; Call opens the dialer; resolve FOUND | see the M5, M6, M7 and M8 runs above (M5: run 1 failed, runs 2 and 3 passed; M6: run 1 failed on a finder, runs 2 and 3 passed, the Call tap reached the app in run 3; M7: run 1 failed on a tap race in the test, run 2 passed with A4 estimates and no manual steps; M8: run 1 found an app defect after Lost Mode (fixed), runs 2 and 3 passed including the past trip row and the deletion; M10: runs 1-4 failed on test setup (Amplify mode, a tap during the banner's slide, a second emulator), run 5 passed with one Back sent by hand) | Pass |
| TC-15 | place_candidates_test (M6), geo/places.test.ts (M4) | The same place returned for two overlapping samples | FR-7.1 | listed once | app: `cafe` returned twice → one candidate of two; Lambda: three overlapping searches (a b / b c / a c d) → a, b, c, d once each (M4) | Pass |
| TC-16 (revised M9) | place_candidates_test, lost_mode_screen_test | Phone `+91 (11) 2345-6789`; a local `011 2345 6789`; no phone; a phone without digits | FR-7.2, FR-7.3 (withdrawn) | `tel:` with the digits (and `+` only when dialled with one); no Call without a phone; no WhatsApp button | `tel:+911123456789`, `tel:01123456789`; no link for none / `n/a`; the widget shows Call only on the row with a phone, opens `tel:+911123456789`, and finds no WhatsApp button | Pass |
| TC-14 | place_candidates_test | A café 30 m off the path where the user stayed 25 min vs a shop 5 m off the path walked past; the worked example (25 min at a café, then 1 min at a shop 80 m away) | FR-8.1 | café first; 85.15 % / 14.85 % by hand | café first with an estimate above 0.8 although the shop is nearer; worked example within 0.05 points of the hand calculation; estimates sum to 1; zero-time window gives 0 | Pass |
| TC-19 | geo delete.test.ts, trip_controller_test, record_trip_repository_test | Delete an ENDED trip; ACTIVE; offline; a photo that cannot be deleted; a Lambda call with client ids, bad trip ids, throttling, access denied | FR-2.5, BR-8 | everything of that trip gone and nothing of another; refusals delete nothing more | Lambda: history of `<sub>_<tripId>` deleted, ledger overwritten with `{status: "deleted"}`, no entry → no write, no history → not an error, 6 bad ids refused with zero AWS calls, throttled → RATE_LIMITED with the ledger untouched, no AWS message leaks; app: server history, both photos, server and local records, points and the pending check's notification gone, the other trip kept; ACTIVE → ILLEGAL_STATE_TRANSITION, nothing touched; offline → NETWORK_OFFLINE, server copy kept, unsent points never uploaded, retry works; failed photo → records kept | Pass |
| TC-20 (offline part) | amplify/data/resource.test.ts | Generated schema | BR-5, NFR-7 | every model owner-only; `owner` read/delete only; custom operations signed-in only; every model declares `id` (M12) | all 10 cases pass (4 models, owner fields, 16 custom operations since M9, 4 declared ids) | Pass (two-user check: not executed) |
| TC-39 | home_screen_test | Past trip of 42 min, 1234 m, two stays | FR-2.4 | "· 42 min · 1.2 km · 2 stays" | shown | Pass |
| TC-40 | home_screen_test, trip_screen_test | Delete trip: Cancel; Delete; offline; sheet swiped away during the deletion; ACTIVE trip's sheet | FR-2.5, NFR-6 | asks first; Cancel keeps; Delete removes; offline keeps and says retry; home stays; no Delete for ACTIVE | as expected in all five cases | Pass |
| TC-41 | social logic.test.ts, friends_test, friends_controller_test, friends_screen_test | Pick a name; a taken code; codes in another case or spacing; unknown, own and malformed codes; adding before a name | FR-9.1, FR-9.2 | a 6-character code kept on rename; codes unique; refusals | code K7Q2MX kept on rename; a taken code skipped; ` b3n r8t ` finds B3NR8T; FRIEND_CODE_UNKNOWN, VALIDATION_ERROR for own/malformed/no name; the app refuses a malformed code without a call | Pass |
| TC-42 | social logic.test.ts, friends_controller_test, friends_screen_test | Request, accept, ask back, ask twice, remove, decline | FR-9.2 | consent before friendship; removal ends both sides and their searches | REQUESTED/INCOMING, then FRIENDS on both sides; the sender cannot accept; asking back accepts; twice changes nothing; removal deletes both rows and only the searches between the two | Pass |
| TC-43 | social logic.test.ts, friends_test, friends_controller_test, friends_screen_test | Presence while off, on, switched off, racing the switch, after 24 h; app throttle and permission | FR-9.3, FR-9.4, BR-11 | refused while off; rounded; friends only; gone when off; at most one send per 5 min, none without permission | FORBIDDEN and nothing stored while off; 28.633421 → 28.633 with a 24 h expiry; a pending request sees none; switch-off deletes it; a late write stays hidden; hidden after 24 h 1 s; one send per 5 min, none when off, none without permission | Pass |
| TC-44 | friends_test, friends_screen_test, contract_test | Pins and the ask order | FR-9.4, FR-9.5 | accepted + fresh only; nearest first, then by name | pins only for accepted friends under 24 h; nearest-first ordering with stale and missing positions by name; get_social.json parses with no position on the INCOMING edge | Pass |
| TC-45 | social logic.test.ts, friends_test, contract_test, social contract.test.ts | Share with a friend, a pending request and a stranger; unknown snapshot fields; big snapshots | FR-9.5, BR-12 | friends only; participants only; known fields within limits | NOT_FRIENDS for a pending request; FORBIDDEN for a third user (same as a missing share) with no snapshot; extra fields dropped; path thinned to 300 with both ends kept, top 5 places; the app's snapshot equals the Lambda's fixture | Pass |
| TC-46 | social logic.test.ts, friends_controller_test, contract_test | Messages, limits, a failed send, ending | FR-9.6 | oldest first; 1 to 500 characters; last 200; failure changes nothing; end deletes everything | oldest first with names and `mine`; empty and 501 characters refused; the last 200 returned; a failed send keeps the state; end removes the share, its messages and both list rows | Pass |
| TC-47 | friends_screen_test, home_screen_test, friends_test (emulator) | Friends screen states and the Home badge | FR-9.1-9.4 | name first, code, pins, requests, switch, errors, badge | all 7 widget cases and the badge "1" pass; on the emulator the code, the switch, Asha's pin and Kabir's acceptance were seen | Pass |
| TC-48 | friends_controller_test, friends_screen_test, friends_test (emulator) | Ask a friend from Lost Mode, chat, end | FR-9.5, FR-9.6 | the friend gets the window and places; chat works; end closes it for both | host: the snapshot carries the window, path and places; a failed send keeps the typed text; ending closes it; no friends → how to add some; device: run 1 failed on a test expectation, run 2 passed (reply after 9 s, search ended) | Pass |
| TC-21 | architecture_test | Forbidden imports (Flutter/AWS in domain/core, data from presentation, outward deps) are reported; real `lib/` has none | NFR-8 | violations listed; real tree clean | 4 synthetic cases report the expected violations; real tree: 0 violations | Pass |

## Not executed

| What | Reason |
|---|---|
| `npx ampx sandbox --once` (sandbox deploy) | Done on 2026-12-19 after the owner approved the bootstrap (see "Sandbox deployment"). The rows below that need the app on a phone against the sandbox are still not executed: no phone was connected. |
| CI on GitHub Actions after the lockfile fix | The first push's run failed; the fresh-clone replay (Housekeeping) found the cause and the fix passes there. The run after the next push has not been seen here (private repository, no GitHub CLI on this machine). |
| Device / emulator runs (M0, M1) | No emulator was set up before M2. |
| Field test (real walk, locked screen, airplane mode, battery) | Needs a physical phone outdoors; see TEST_PLAN checklist. |
| Real AWS round trip of pushPositions/getTripPath | Sandbox not deployed (HANDOFF §2). |
| Real Bedrock tagging, real S3 upload and presigned photo URLs, NFR-2 tagging latency | Sandbox not deployed; Nova Lite request acceptance (temperature 0) to be confirmed on the first call (HANDOFF §3). |
| Real Cognito sign-in / session persistence (FR-1.1, FR-1.2) | Needs the deployed sandbox (HANDOFF §2). |
| Lost Mode's server-path fallback against AWS (`getTripPath`) | Sandbox not deployed; covered on the host with `FakePathStore` (Ok and offline). |
| A3 stops in the sped-up device demo | The demo trace is compressed 10× (DECISIONS #65); stops are covered by TC-13 and widget tests. |
| Real place search (`findPlacesAlong` → Amazon Location) and its latency (NFR-3, places within 8 s) | Sandbox not deployed (HANDOFF §2). The emulator used the demo `FakePlaceSearch`; the Lambda logic is covered by Vitest with mocked clients (TC-15). |
| TC-20 two-user check (user B cannot read user A's trip through AppSync) | Needs two Cognito users on the deployed sandbox (HANDOFF §2, §9). The schema rules are checked offline (TC-20 offline part). |
| Trip deletion against AWS (`deleteTripData` on the real tracker and bucket, Amplify Storage `remove`, model `delete*` mutations) | Sandbox not deployed; covered by Vitest with mocked clients, host tests with fakes and the emulator in local mode (TC-19, TC-38 M8). |
| A physical Android phone; Android 8.0 (API 26) | Only the API 35 emulator was available (NFR-10). |
| Friends against AWS (F9): the social Lambda and table deployed, two users on two phones, the 5 s chat and presence over the network | Sandbox not deployed (HANDOFF §2, §10). Covered by Vitest with an in-memory table and mocked DynamoDB clients, host tests with `LocalSocialService`, and the emulator in local mode (TC-48). |
| Push notifications for friend requests, searches and messages | Not built (ADR-0011, LIMITATIONS). |
| M10 motions not built: the dashed path, the Lost Mode "Breadcrumb Rewind", the curved-wave nav, the confirm-items carousel, the checkmark morph | Not built (DECISIONS #114), so nothing to run. |
| Signing in on the new sign-in screen; the sign-up, confirm-code and reset steps on the device | The screen was seen once (M10 run 2); signing in needs a test account and Bedrock tagging is blocked by quota (HANDOFF §3). |
| The M10 UI on a physical phone, other screen sizes, TalkBack | Only the API 35 emulator (1080 x 2400) was used. |
| A tagging answer from NVIDIA (item names from a real photo, NFR-2 latency, whether `enable_thinking: false` is accepted) and tagging through the deployed Lambda | NVIDIA's hosted API answered 503 "content safety screening is temporarily unavailable" for every model from 10:27 to 11:06 on 2026-12-20; the secret is not set on the sandbox yet (HANDOFF §3). |
| Rendering the Mermaid diagrams | No Mermaid renderer is installed here; the `.mmd` files were checked by reading only. GitHub renders them after the push. |
