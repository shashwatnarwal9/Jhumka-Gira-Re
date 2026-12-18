# Changelog

All notable changes, newest first. One entry per milestone (tags `m<N>-done`).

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
