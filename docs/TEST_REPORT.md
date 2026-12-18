# Test report

Only results from real runs in this repository are recorded here. Anything not run is listed under
"Not executed" with the reason.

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
| TC-21 | architecture_test | Forbidden imports (Flutter/AWS in domain/core, data from presentation, outward deps) are reported; real `lib/` has none | NFR-8 | violations listed; real tree clean | 4 synthetic cases report the expected violations; real tree: 0 violations | Pass |

## Not executed

| What | Reason |
|---|---|
| `npx ampx sandbox --once` (sandbox deploy) | The AWS account has no CDK bootstrap stack in ap-south-1 (or any region checked). Bootstrapping is an admin-level account change outside PROMPT's resource list; see `docs/HANDOFF.md` §2. Offline `npm run synth` used instead. |
| CI on GitHub Actions | Runs only after a push (the build never pushes). |
| Device / emulator runs (M0, M1) | No emulator was set up before M2. |
| Field test (real walk, locked screen, airplane mode, battery) | Needs a physical phone outdoors; see TEST_PLAN checklist. |
| Real AWS round trip of pushPositions/getTripPath | Sandbox not deployed (HANDOFF §2). |
| Real Cognito sign-in / session persistence (FR-1.1, FR-1.2) | Needs the deployed sandbox (HANDOFF §2). |
| sqflite store on device (`SqfliteLocalStore`) | Host tests use the in-memory store; sqflite needs a device. |
