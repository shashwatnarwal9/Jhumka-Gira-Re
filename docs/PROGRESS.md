# Progress log

> Read this first when resuming. Updated after every commit.

## Current state

- **Current milestone:** M3 Start fitcheck, item photos and tagging (branch `m3-fitcheck-tagging`)
- **Next:** M3 plan; item category + Item entity; A1 inventory builder (TDD); tag-fitcheck Lambda
  (Bedrock Converse, JSON extraction, category filter, retry, ledger, owner-sub check) via a workflow
  agent + reviewer; storage resource; photo store; fitcheck controller + screens.
- **Emulator:** `jgr_api35` (start: `emulator -avd jgr_api35 -no-window`).
- **Blockers:** sandbox deploy needs a one-time CDK bootstrap (HANDOFF §2); using offline synth + fakes.

## Environment check (2026-12-18)

| Check | Result | Consequence |
|---|---|---|
| `flutter doctor` | Flutter 3.32.6 stable (Dart 3.8.1) at `D:\flutter\flutter` (not on PATH; added per command). Android SDK 35, build-tools 34/35/36, NDK 26/27, JDK 21 (Android Studio JBR). `!` some Android SDK licenses not accepted. | Builds use this SDK. Licenses are not accepted on the user's behalf (legal agreement); if a build needs them it is logged in HANDOFF. |
| `node -v` | v24.11.1 (npm 11.6.2) | OK (Lambda runtime is Node 22, set in `defineFunction`). |
| `aws sts get-caller-identity` | Works (IAM user, default region `ap-south-1`). | Sandbox deploy is attempted in `ap-south-1`. |
| Bedrock Nova Lite in ap-south-1 | `amazon.nova-lite-v1:0` is INFERENCE_PROFILE-only here; profile `apac.amazon.nova-lite-v1:0` is ACTIVE. | `BEDROCK_MODEL_ID=apac.amazon.nova-lite-v1:0`. |
| `.env.local` | **Missing** (no `MAP_API_KEY`). | Map falls back to a key-less style; real Amazon Location style URL is built when the key is present. Logged in HANDOFF. |
| Android devices | None connected. Three existing AVDs under `D:\.androidvd` (first check missed them: `emulator -list-avds` needs `ANDROID_AVD_HOME`). WHPX acceleration usable. | Dedicated AVD `jgr_api35` (API 35) created on `D:ndroid-avd` in M2 for emulator runs. |
| Disk | C: 37 GB free, D: 175 GB, E: 49 GB. | Emulator image goes on D:. |

## Milestones

| M | Status | Tag |
|---|---|---|
| M0 Foundation | Done | `m0-done` |
| M1 Auth and trips | Done | `m1-done` |
| M2 Live tracking | Done | `m2-done` |
| M3 Fitcheck and tagging | Planned | |
| M4 Departure checks | Planned | |
| M5 Lost Mode | Planned | |
| M6 Places and contact | Planned | |
| M7 Loss probability | Planned | |
| M8 Hardening and evidence | Planned | |

## Milestone entries

### M0 Foundation (2026-12-18)
- **Built:** Flutter Android scaffold (minSdk 26, very_good_analysis, layer folders, core
  `Result`/`AppError`/`Clock`/`AppConfig`/`Log`/`ValueEquality`), Amplify Gen 2 backend (email auth),
  TS toolchain (strict tsc, ESLint, Prettier, Vitest), offline `npm run synth`, CI workflow,
  push-deny settings, contract fixtures, architecture test, coverage gate tool,
  docs skeleton (SRS seeded from PROMPT §4, ARCHITECTURE, API, ERROR_CODES, CONFIG, TEST_PLAN,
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
