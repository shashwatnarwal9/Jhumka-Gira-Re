# Traceability matrix

FR → code (paths relative to `app/lib/` unless they start with `amplify/`) → test cases → status.
Status is only **Implemented** when the listed tests pass in a real run recorded in
`docs/TEST_REPORT.md`. Updated at the end of every milestone.

| FR | Milestone | Code | Test cases | Status |
|---|---|---|---|---|
| FR-1.1 | M1 | presentation/app.dart (Authenticator), data/amplify_auth_gateway.dart, amplify/auth/resource.ts | home_screen_test (fake mode); real sign-in not executed | Partial |
| FR-1.2 | M1 | application/session_controller.dart, data/record_trip_repository.dart, data/sqflite_local_store.dart | TC-27 session_controller_test, record_trip_repository_test (clearLocal) | Partial |
| FR-2.1 | M1 | domain/entities/trip.dart, application/trip_controller.dart, presentation/screens/home_screen.dart | TC-28 trip_controller_test (startTrip), home_screen_test | Partial |
| FR-2.2 | M1 | domain/entities/trip.dart (Trip.start), application/trip_controller.dart | TC-01 (trip_test, trip_controller_test) | Implemented |
| FR-2.3 | M1, M2 | domain/entities/trip.dart, application/trip_controller.dart, application/tracking_controller.dart | TC-18, TC-31 | Implemented |
| FR-2.4 | M8 | application/trip_controller.dart, presentation/screens/home_screen.dart | TBD (new TC) | Planned |
| FR-2.5 | M8 | application/trip_controller.dart, amplify/functions/geo (deleteTripData) | TC-19 | Planned |
| FR-3.1 | M2 | application/tracking_controller.dart, data/geolocator_location_source.dart, presentation/screens/permission_screen.dart | TC-02 (application + widget) | Implemented |
| FR-3.2 | M2 | data/geolocator_location_source.dart (AndroidSettings foreground notification), AndroidManifest | TC-30 (emulator: FGS type location, notice posted) | Implemented |
| FR-3.3 | M2 | domain/algorithms/geo_math.dart (isUsableFix), application/tracking_controller.dart, presentation/widgets/trip_map.dart | TC-03, TC-29 | Implemented |
| FR-3.4 | M2 | data/position_buffer.dart, application/tracking_controller.dart, data/amplify_path_store.dart, amplify/functions/geo/logic.ts | TC-04, TC-05, TC-32 | Implemented |
| FR-3.5 | M2 | data/replay_location_source.dart, assets/demo_traces/bazaar_walk.json, tool/make_demo_trace.dart | replay_location_source_test, TC-29 | Implemented |
| FR-4.1 | M3 | application/fitcheck_controller.dart, data/amplify_photo_store.dart | TC-09 | Planned |
| FR-4.2 | M3 | amplify/functions/tag-fitcheck/logic.ts, domain/algorithms/inventory_builder.dart | TC-07, TC-23 | Planned |
| FR-4.3 | M3 | amplify/functions/tag-fitcheck/logic.ts, domain/entities/item_category.dart, presentation/screens/confirm_inventory_screen.dart | TC-22 | Planned |
| FR-4.4 | M3 | application/fitcheck_controller.dart, presentation/screens/confirm_inventory_screen.dart | TC-08 | Planned |
| FR-4.5 | M3 | application/fitcheck_controller.dart, amplify/functions/tag-fitcheck/logic.ts | TC-09 | Planned |
| FR-4.6 | M3 | presentation/widgets/item_thumbnail.dart | TBD (new TC) | Planned |
| FR-5.1 | M4 | domain/algorithms/departure_detector.dart | TC-17 | Planned |
| FR-5.2 | M4 | application/departure_check_controller.dart, data/local_notifier.dart | TC-17 | Planned |
| FR-5.3 | M4 | data/local_notifier.dart, application/departure_check_controller.dart | TC-24 | Planned |
| FR-5.4 | M4 | presentation/screens/checklist_screen.dart, application/departure_check_controller.dart | TC-26 | Planned |
| FR-5.5 | M4 | domain/algorithms/lost_window.dart, presentation/screens/trip_screen.dart | TC-12, TC-25 | Planned |
| FR-5.6 | M4 | presentation/screens/checklist_screen.dart | TC-26 | Planned |
| FR-5.7 | M4 | presentation/widgets/trip_map.dart | TBD (new TC) | Planned |
| FR-5.8 | M4 | presentation/screens/settings_screen.dart | TBD (new TC) | Planned |
| FR-6.1 | M5 | domain/algorithms/lost_window.dart, application/lost_mode_controller.dart | TC-10, TC-11, TC-18 | Planned |
| FR-6.2 | M5 | presentation/screens/lost_mode_screen.dart | TBD (new TC) | Planned |
| FR-6.3 | M5 | domain/entities/lost_case.dart, application/lost_mode_controller.dart | TBD (new TC) | Planned |
| FR-7.1 | M6 | domain/algorithms/place_sampler.dart, amplify/functions/geo/logic.ts | TC-13, TC-15 | Planned |
| FR-7.2 | M6 | presentation/widgets/place_tile.dart | TC-16 | Planned |
| FR-7.3 | M6 | domain/algorithms/contact_links.dart, presentation/widgets/place_tile.dart | TC-16 | Planned |
| FR-8.1 | M7 | domain/algorithms/loss_scorer.dart | TC-14 | Planned |

## Non-functional requirements and rules

| Req. | Evidence (planned) | Status |
|---|---|---|
| NFR-1 | tracking_controller_test "NFR-1 drawn before any upload"; TC-29 on emulator | Implemented |
| NFR-2 | Tagging latency and notification delay measured in M8 | Planned |
| NFR-3 | Lost Mode timing measured in M8 | Planned |
| NFR-4 | distanceFilter 10 m (geolocator settings), 20-point and backoff tests; battery field test not executed | Partial |
| NFR-5 | TC-04, TC-32, getTripPath de-duplication (Vitest); app-kill survival not executed | Partial |
| NFR-6 | trip_screen_test (pill, Stop, notifications-off warning), TC-30 (FGS + notice); delete in M8 | Partial |
| NFR-7 | Owner rules + locked `owner` field (synth), TC-06 (DeviceId from sub), tracker IAM limited to 2 actions on its ARN (synth); photo owner check (M3) | Partial |
| NFR-8 | TC-21 architecture test, coverage gate ≥ 90 % (M1: 100 %) | Implemented |
| NFR-9 | Tap counts in DEMO_SCRIPT (M8) | Planned |
| NFR-10 | minSdk 26; emulator run | Planned |
| NFR-11 | Photo compression (1600 px, q75); one AI call per trip (TC-09) | Planned |
| NFR-12 | This matrix | Planned |
| BR-1..BR-10 | See test cases referenced in docs/TEST_PLAN.md | Planned |
