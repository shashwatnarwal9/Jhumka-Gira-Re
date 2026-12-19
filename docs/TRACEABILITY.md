# Traceability matrix

FR → code (paths relative to `app/lib/` unless they start with `amplify/`) → test cases → status.
Status is only **Implemented** when the listed tests pass in a real run recorded in
`docs/TEST_REPORT.md`. Updated at the end of every milestone.

| FR | Milestone | Code | Test cases | Status |
|---|---|---|---|---|
| FR-1.1 | M1 | presentation/app.dart (Authenticator), data/amplify_auth_gateway.dart, amplify/auth/resource.ts | home_screen_test (fake mode); real sign-in not executed | Partial |
| FR-1.2 | M1 | application/session_controller.dart, data/record_trip_repository.dart, data/sqflite_local_store.dart | TC-27 session_controller_test, record_trip_repository_test (clearLocal) | Partial |
| FR-2.1 | M1, M3 | domain/entities/trip.dart, application/fitcheck_controller.dart (confirm), application/trip_controller.dart, presentation/screens/fitcheck_screen.dart, confirm_inventory_screen.dart | TC-28, fitcheck_controller_test (confirm), home_screen_test (3-tap start), TC-29 (emulator, full start flow) | Implemented |
| FR-2.2 | M1 | domain/entities/trip.dart (Trip.start), application/trip_controller.dart | TC-01 (trip_test, trip_controller_test) | Implemented |
| FR-2.3 | M1, M2 | domain/entities/trip.dart, application/trip_controller.dart, application/tracking_controller.dart | TC-18, TC-31 | Implemented |
| FR-2.4 | M8 | presentation/screens/home_screen.dart (`_PastTripTile`, `distanceLabel`), application/trip_controller.dart (`tripChecksProvider`), domain/entities/trip.dart (`distanceM`) | TC-39 (home_screen_test), TC-38 (M8 run: the row on the emulator) | Implemented |
| FR-2.5 | M8 | domain/entities/trip.dart (`canDelete`), application/trip_controller.dart (`deleteTrip`), data/record_trip_repository.dart (`deleteTrip`), data/amplify_records.dart, data/amplify_path_store.dart, data/amplify_photo_store.dart, data/sqflite_local_store.dart, presentation/widgets/trip_items_sheet.dart, amplify/functions/geo/delete.ts, amplify/data/resource.ts, amplify/backend.ts (IAM) | TC-19 (delete.test.ts, trip_controller_test, record_trip_repository_test), TC-40 (home_screen_test), trip_screen_test (no Delete on an ACTIVE trip), contract fixture `delete_trip_data.json`, TC-38 (M8 run: deleted on the emulator in local mode) | Implemented |
| FR-3.1 | M2 | application/tracking_controller.dart, data/geolocator_location_source.dart, presentation/screens/permission_screen.dart | TC-02 (application + widget) | Implemented |
| FR-3.2 | M2 | data/geolocator_location_source.dart (AndroidSettings foreground notification), AndroidManifest | TC-30 (emulator: FGS type location, notice posted) | Implemented |
| FR-3.3 | M2 | domain/algorithms/geo_math.dart (isUsableFix), application/tracking_controller.dart, presentation/widgets/trip_map.dart | TC-03, TC-29 | Implemented |
| FR-3.4 | M2 | data/position_buffer.dart, application/tracking_controller.dart, data/amplify_path_store.dart, amplify/functions/geo/logic.ts | TC-04, TC-05, TC-32 | Implemented |
| FR-3.5 | M2 | data/replay_location_source.dart, assets/demo_traces/bazaar_walk.json, tool/make_demo_trace.dart | replay_location_source_test, TC-29 | Implemented |
| FR-4.1 | M3 | presentation/widgets/photo_picker.dart (1600 px, q75), application/fitcheck_controller.dart, data/amplify_photo_store.dart (identity path + owner-sub), amplify/storage/resource.ts | TC-09 (6th photo), fitcheck_controller_test (upload keys, upload failure) | Implemented |
| FR-4.2 | M3 | amplify/functions/tag-fitcheck/logic.ts (one Converse call, JSON extraction), domain/algorithms/inventory_builder.dart (merge) | TC-07, TC-23 (Lambda + inventory_builder_test), contract tests | Implemented |
| FR-4.3 | M3 | tag-fitcheck/logic.ts (keepAllowed), data/api_codec.dart (parseTaggingResult), domain/entities/item_category.dart, presentation/screens/confirm_inventory_screen.dart | TC-22, contract_test (BR-10 third line), TC-33 (Skipped collapsed) | Implemented |
| FR-4.4 | M3 | application/fitcheck_controller.dart (manual entry, edits), presentation/screens/confirm_inventory_screen.dart | TC-08 (Lambda + controller), TC-33 (remove/add/Try again) | Implemented |
| FR-4.5 | M3 | application/fitcheck_controller.dart, tag-fitcheck/logic.ts (ledger, ADR-0010) | TC-09 (client and Lambda: second call, race, concurrency, daily cap) | Implemented |
| FR-4.6 | M3 (M4, M5) | presentation/widgets/item_thumbnail.dart (item strip, checklist, items sheet, Lost Mode header) | TC-34, lost_mode_screen_test (FR-6.2 case) | Implemented |
| FR-5.1 | M4 | domain/algorithms/departure_detector.dart (A6: medoid centre, band hysteresis, outside-run replay) | TC-17 (13 detector cases), TC-37 (demo trace), departure_check_controller_test | Implemented |
| FR-5.2 | M4 | application/departure_check_controller.dart (raise, name, notify), data/local_notifier.dart, amplify/functions/geo/places.ts | departure_check_controller_test (one named check, one notification, offline name, naming timeout), TC-36 (emulator) | Implemented |
| FR-5.3 | M4 | data/local_notifier.dart (background handler → quick_answers), application/departure_check_controller.dart (applyQuickAnswers) | TC-24, TC-36 (emulator) | Implemented |
| FR-5.4 | M4 | presentation/screens/checklist_screen.dart, presentation/app.dart (tap routing), application/departure_check_controller.dart (answer) | checklist_screen_test (answer, notification tap, launch), TC-26 | Implemented |
| FR-5.5 | M4 (M5) | application/departure_check_controller.dart (pending), presentation/screens/trip_screen.dart (banner, chips), domain/algorithms/lost_window.dart (PENDING not evidence) | TC-25 (application + widget), TC-12 (domain, application, widget) | Implemented |
| FR-5.6 | M4 | presentation/screens/checklist_screen.dart (offer), presentation/screens/lost_mode_screen.dart | TC-26 (widget: offer → Lost Mode) | Implemented |
| FR-5.7 | M4 | presentation/widgets/trip_map.dart (pins), presentation/screens/trip_screen.dart (sheets) | trip_screen_test (pins, stay sheet) | Implemented |
| FR-5.8 | M4 | domain/entities/departure_settings.dart, data/settings_store.dart, application/settings_controller.dart, presentation/screens/settings_screen.dart | departure_settings_test, controller test (dwell 3), home_screen_test (settings screen) | Implemented |
| FR-6.1 | M5 | domain/algorithms/lost_window.dart, application/lost_mode_controller.dart | TC-10, TC-11, TC-12 (lost_window_test, lost_mode_controller_test), TC-38 | Implemented |
| FR-6.2 | M5 | presentation/screens/lost_mode_screen.dart, presentation/widgets/trip_map.dart (highlight, fit), domain/algorithms/stop_detector.dart (A3) | lost_mode_screen_test (header, segment, pins, no-path, pending), TC-13, TC-38 (emulator screenshot) | Implemented |
| FR-6.3 | M5 | domain/entities/lost_case.dart, data/record_trip_repository.dart, application/lost_mode_controller.dart, presentation/widgets/trip_items_sheet.dart | TC-18 (lost_case_test, controller, widget), TC-38 | Implemented |
| FR-7.1 | M6 | domain/algorithms/place_sampler.dart (A5), domain/algorithms/place_candidates.dart, application/lost_mode_controller.dart (`lostPlacesProvider`), amplify/functions/geo/places.ts | place_sampler_test, place_candidates_test, TC-15 (Vitest + app), lost_mode_controller_test (places group), lost_mode_screen_test (F7 group), TC-38 (demo places, `docs/screenshots/m6-lost-mode-places.png`) | Implemented |
| FR-7.2 | M6 | domain/entities/place_candidate.dart (`telUri`), presentation/screens/lost_mode_screen.dart, presentation/widgets/open_url.dart | TC-16 (domain + widget), TC-38 (a real tap on Call opened the Phone app with the number, `docs/screenshots/m6-call-dialer.png`) | Implemented |
| FR-7.3 | M6 | domain/entities/place_candidate.dart (`whatsAppUri`), presentation/screens/lost_mode_screen.dart (`whatsAppMessage`) | TC-16 (domain + widget) | Implemented |
| FR-8.1 | M7 (interim order in M6) | domain/algorithms/place_candidates.dart (A4 in `candidatesAlong`, unlisted stops), application/lost_mode_controller.dart (window stops to A4), presentation/screens/lost_mode_screen.dart ("Estimate: N %" on the top 5) | place_candidates_test (A4 group: worked example, TC-14, unlisted stops, sum to 1, zero time, old snapshot), lost_mode_controller_test (A4 stops), lost_mode_screen_test (FR-8.1 rows, old snapshot, percent), TC-38 | Implemented |

## Non-functional requirements and rules

| Req. | Evidence (planned) | Status |
|---|---|---|
| NFR-1 | tracking_controller_test "NFR-1 drawn before any upload"; TC-29 on emulator | Implemented |
| NFR-2 | Notification posted at leave confirmation (TC-36); naming capped at 8 s (controller test); latency field measurement pending | Partial |
| NFR-3 | TC-38: window shown 390-788 ms and demo places 705-1105 ms after Find it (emulator; window in four runs, places in three); real Amazon Location latency not measured | Partial |
| NFR-4 | distanceFilter 10 m (geolocator settings), 20-point and backoff tests; battery field test not executed | Partial |
| NFR-5 | TC-04, TC-32, getTripPath de-duplication (Vitest); app-kill survival not executed | Partial |
| NFR-6 | trip_screen_test (pill, Stop, notifications-off warning), TC-30 (FGS + notice), TC-19 and TC-40 (delete removes everything; refused for ACTIVE; offline keeps the trip) | Implemented |
| NFR-7 | TC-20 offline part (resource.test.ts: every model owner-only, `owner` read/delete only, custom operations signed-in only), TC-06 (DeviceId from sub for push and delete), photo owner-sub check + identical not-available answer (Vitest), least-privilege IAM (synthesized templates, M8 deletion grants included); the two-user AppSync check is not executed | Partial |
| NFR-8 | TC-21 architecture test, coverage gate ≥ 90 % (M8: 99.0 %, 693/700), `flutter analyze` and eslint clean | Implemented |
| NFR-9 | home_screen_test (start trip in 3 taps; past trip → I lost this → Find it), checklist_screen_test (notification → item → Save; All good), lost_mode_screen_test (item → I lost this → Find it), TC-36 (All good in 1 tap on the emulator) | Implemented |
| NFR-10 | minSdk 26 (android/app/build.gradle.kts); device runs on one API 35 emulator (TC-29, TC-30, TC-36, TC-38); no physical device | Partial |
| NFR-11 | photo_picker (1600 px, q75); TC-09 one AI call per trip + daily cap (Vitest); cost not measured | Partial |
| NFR-12 | This matrix: every FR row names its code and passing tests | Implemented |

| Rule | Tests | Status |
|---|---|---|
| BR-1 | TC-02, TC-30, trip_screen_test (pill, notifications-off warning) | Revised (SRS §3.4) |
| BR-2 | TC-01 | Implemented |
| BR-3 | TC-09 (client and Lambda) | Implemented |
| BR-4 | TC-33, fitcheck_controller_test (nothing saved before confirm) | Implemented |
| BR-5 | TC-06, TC-20 offline part, photo owner-sub tests (tag-fitcheck logic.test.ts); two-user AppSync check not executed | Partial |
| BR-6 | TC-10, TC-11, TC-12 | Implemented |
| BR-7 | TC-16 (links open only on a tap), TC-38 (Call tapped on the emulator) | Implemented |
| BR-8 | TC-19, TC-40, TC-38 (M8 run) | Implemented |
| BR-9 | TC-17 | Implemented |
| BR-10 | TC-22, contract_test (BR-10 third line) | Implemented |
