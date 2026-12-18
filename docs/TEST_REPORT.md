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

## Test case table

`TC-ID | Module | Scenario | Requirement(s) | Expected | Actual | Status`

| TC | Module | Scenario | Req. | Expected | Actual | Status |
|---|---|---|---|---|---|---|
| TC-01 | trip_test, trip_controller_test | Start a second trip while one is ACTIVE | FR-2.2, BR-2 | TRIP_ALREADY_ACTIVE; still one trip | Err(TRIP_ALREADY_ACTIVE); state keeps only `trip-1` | Pass |
| TC-18 (Trip) | trip_test | ENDED → ACTIVE, ENDED → ENDED | §5.6 | throws ILLEGAL_STATE_TRANSITION | AppError(ILLEGAL_STATE_TRANSITION) thrown for both | Pass |
| TC-27 | session_controller_test | Sign-out with synced data; with unsynced data (offline) | FR-1.2 | cache cleared after sync; refused until confirmed | cleared, server kept 1 record; refused with NETWORK_OFFLINE, cleared after confirm | Pass |
| TC-28 | trip_controller_test | Start trip | FR-2.1 | ACTIVE trip at clock time | ACTIVE, startedAt = fake clock time | Pass |
| TC-21 | architecture_test | Forbidden imports (Flutter/AWS in domain/core, data from presentation, outward deps) are reported; real `lib/` has none | NFR-8 | violations listed; real tree clean | 4 synthetic cases report the expected violations; real tree: 0 violations | Pass |

## Not executed

| What | Reason |
|---|---|
| `npx ampx sandbox --once` (sandbox deploy) | The AWS account has no CDK bootstrap stack in ap-south-1 (or any region checked). Bootstrapping is an admin-level account change outside PROMPT's resource list; see `docs/HANDOFF.md` §2. Offline `npm run synth` used instead. |
| CI on GitHub Actions | Runs only after a push (the build never pushes). |
| Device / emulator runs | No device connected and no AVD existed at M0 start. |
| Real Cognito sign-in / session persistence (FR-1.1, FR-1.2) | Needs the deployed sandbox (HANDOFF §2). |
| sqflite store on device (`SqfliteLocalStore`) | Host tests use the in-memory store; sqflite needs a device. |
