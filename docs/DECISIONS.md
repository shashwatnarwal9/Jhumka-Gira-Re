# Decision log

Small decisions, newest last. Big ones are promoted to ADRs (`docs/adr/`, kept locally, not in git; cited as ADR-NNNN).
Format: **decision** - options considered - reason.

## M0 (2026-12-18)

1. **Use the installed Flutter 3.32.6 / Dart 3.8.1; do not upgrade.** - upgrade to latest stable /
   keep. - Upgrading changes the user's machine; everything needed resolves on 3.32.6 (ADR-0008).
2. **Pin `maplibre_gl: 0.22.0`.** - 0.27.1 (latest resolvable) / 0.22.0 / `flutter_map`. - 0.23+
   needs compileSdk 36 + AGP 8.9.1 and android-36 is not installed; `flutter_map` would drop the
   prescribed MapLibre + Amazon Location vector style (ADR-0008).
3. **No `permission_handler`.** - add it / use plugin APIs. - 13.x needs compileSdk 37; geolocator
   (`checkPermission`/`requestPermission`) and flutter_local_notifications
   (`requestNotificationsPermission`) cover what we need.
4. **`application/` uses `package:riverpod` (pure Dart); `presentation/` uses `flutter_riverpod`.** -
   flutter_riverpod everywhere / split. - Keeps controllers free of Flutter so the architecture test can
   forbid Flutter imports in `application/` and controller tests stay plain Dart.
5. **Value equality via a 10-line `ValueEquality` mixin (`collection`'s `DeepCollectionEquality`).** -
   `equatable` / `freezed` / hand-written `==`. - No new dependency, no code generation.
6. **`very_good_analysis` 9.0.0 with `public_member_api_docs` off.** - flutter_lints / VGA. - Strict lint
   set as the brief asks; doc comments on every public member are noise in an app.
7. **`amplify_outputs.dart` stub via `tool/ensure_outputs.dart`; empty config ⇒ fake backend.** - commit
   a placeholder / stub tool / runtime asset. - The real file is git-ignored; the stub keeps CI and fresh
   clones compiling and gives an offline demo mode.
8. **Backend M0 = auth only; the scaffold's guest-access Todo model removed.** - keep the template /
   remove. - The template allows guest CRUD, which contradicts BR-5; real models land in M1.
9. **JS client library `aws-amplify` removed from `package.json`.** - The client is Flutter.
10. **Local synthesis (`npm run synth`) as a deploy substitute.** - deploy only / synth too. - ap-south-1
    is not CDK-bootstrapped (see decision 11); synthesizing the cloud assembly with a fake account still
    catches wiring errors, IAM typos and cross-stack cycles. Part of `npm run check` and CI.
11. **Do not CDK-bootstrap the AWS account autonomously; sandbox deploy recorded as Not executed.** -
    bootstrap ap-south-1 / skip. - No region in the account is bootstrapped. Bootstrapping creates
    admin-level IAM roles, a staging bucket and an ECR repo (outside the brief's resource list), and
    the Amplify CLI itself defers it to an admin in the console. Step added to `docs/HANDOFF.md`.
12. **Region ap-south-1, Bedrock model `apac.amazon.nova-lite-v1:0`.** - us-east-1 on-demand /
    apac profile. - The AWS CLI default region is ap-south-1 (closest to target users); Nova Lite is
    INFERENCE_PROFILE-only there (checked with `aws bedrock list-foundation-models`).
13. **Map style URL `https://maps.geo.<region>.amazonaws.com/v2/styles/<style>/descriptor?key=`;
    key-less fallback `https://demotiles.maplibre.org/style.json`.** - The v2 descriptor answers HTTP 200
    in ap-south-1 (an unknown style gives 400). Without `.env.local` the demo style keeps the map usable.
14. **Not accepting Android SDK licenses on the user's behalf.** - It is a legal agreement; the debug
    build works with the installed components.
15. **Skip the "add WindowManager" workaround from the flutter_local_notifications README.** - It is a
    speculative fix for a crash we have not seen; add it only if it appears.
16. **Reduced research fan-out.** - The first parallel research workflow hit the account's 5-hour usage
    limit after one of five topics. APIs are now verified against the installed package sources
    (pub cache, `node_modules` type definitions) and cheap live probes, which is more exact for the pinned
    versions anyway.

## M2 (2026-12-18)

17. **Uploaded points stay in the local `positions` table (flag `uploaded`); the "buffer" is the set of
    not-yet-uploaded rows.** - delete after upload / keep with a flag. - Same no-loss guarantee (rows
    leave the pending set only after a successful push), plus a complete on-device path for Lost Mode
    (NFR-3, works offline) without an extra download. The server path (`getTripPath`) is used when the
    local path is missing (other device, reinstall).
18. **Only validation failures are per-point `rejected`; transient errors fail the whole push.** - The
    client drops rejected points (retrying cannot help) and retries everything else with backoff;
    duplicates from a retried partial batch are removed by `getTripPath` (dedupe by sample time).
19. **Unknown/transient service errors map to NETWORK_OFFLINE.** - The fixed error list has no generic
    server error; NETWORK_OFFLINE already means "retry later" in the app.
20. **Exponential backoff 15 s → 30 s → … capped at 5 min; trip end forces a final flush.** - NFR-4
    battery: no tight retry loops; FR-2.3 still flushes on Stop.
21. **Stop on the trip screen ends the trip in one tap (no confirm dialog).** - NFR-6 "Stop is one tap";
    the trip and its path stay in history.
22. **Tracking auto-starts when the trip screen is visible; a missing permission shows the rationale
    first, and the system prompt only on "Allow location".** - Android 14 requires the location
    foreground service to start from a visible activity; Android guidance asks for in-context rationale.
23. **Do not `await StreamSubscription.cancel()` in `TrackingController.stop()`.** - Delivery stops
    synchronously; some cancel futures are bound to the root zone and never resume inside
    `testWidgets`' fake-async zone (this hung the Stop flow in widget tests).
24. **Demo trace generated by a committed script (`app/tool/make_demo_trace.dart`).** - Reproducible
    asset: Connaught Place inner circle, 12 min café stay, 15 min shop stay, jitter incl. one 50 m fix,
    one 80 m fix while walking.
25. **Dedicated emulator AVD `jgr_api35` (Android 15, x86_64) on `D:\android-avd`.** - The machine has
    three existing AVDs under `D:\.android\avd` (missed by the first check because `emulator -list-avds`
    needs `ANDROID_AVD_HOME`); a separate AVD keeps test installs out of the user's emulators. Delete
    with `avdmanager delete avd -n jgr_api35`.
26. **geo Lambda built by a workflow agent (TDD) and adversarially reviewed by a second agent.** The
    review found no cross-user path and five real defects, all fixed:
    (1, major) one invalid point could fail a whole push after earlier chunks were stored, and the
    client would retry that batch forever → per-point bounds (accuracy ≤ 10,000,000 m, sample age ≤ 30
    days), a chunk refused as invalid is re-sent point by point, and the client drops a whole-call
    VALIDATION_ERROR batch (points stay in the local path); (2) `sub_tripId` could exceed the 100-char
    DeviceId limit → tripId capped at 63 chars plus a length check; (3) item ConflictError/AccessDeniedError
    were whole-call retryable errors → Conflict counts as stored, AccessDenied maps to FORBIDDEN;
    (4) unused `geo:BatchDeleteDevicePositionHistory` grant removed until M8 (the tracker is shared, IAM
    cannot scope deletes per user); (5) AWS error names and item codes are now logged (never messages
    or coordinates).
27. **Leftover points are flushed at app start.** - Points of a trip that ended offline were only sent on
    the next trip's first flush; `TripController.build` now triggers a flush.
28. **The geo handler routes on the top-level `fieldName`.** - The synthesized Amplify resolver passes
    `fieldName` at the top level (no `info`); routing on `info.fieldName` would refuse every real call.
29. **Ask for notification permission right after location, before the foreground service starts.** -
    Found on the emulator: without `POST_NOTIFICATIONS` Android 13+ posts no tracking notice at all.
    Order follows Android guidance (location, then notifications). If refused, tracking still runs and the
    trip screen says the notice is hidden.
30. **BR-1 revised.** - BR-1 says location is recorded only while the notice is showing; on Android 13+
    the user can hide it by refusing notifications, and FR-5.5 explicitly expects the app to work without
    notifications. Tracking stays tied to an ACTIVE trip, the in-app pill, the status-bar location icon
    and the system Task Manager entry.
31. **Emulator GPS via the platform test provider, not `adb emu geo fix`.** - The emulator console token
    file on this machine is not text, so console auth fails; `adb shell cmd location providers
    set-test-provider-location gps` (after `appops set com.android.shell android:mock_location allow`)
    feeds both the GPS and fused providers. Integration tests grant runtime permissions with `pm grant`.
32. **Domain port renamed `DeviceNotifier`.** - `Notifier` clashes with Riverpod's `Notifier` class.

## M3 (2026-12-18)

33. **The trip id is generated when the fitcheck starts; photos are uploaded under it; nothing is saved
    until "Start trip" (BR-4).** - The tagging Lambda and the S3 keys need the id before the trip exists.
34. **One tagging attempt per fitcheck on the client.** - Permanent failures (invalid output, tagging
    failed, already taken) consume it and switch to manual entry (FR-4.4); transient ones (offline,
    throttled) do not, so the user can retry. The server ledger (ADR-0010) is the real guard.
35. **Third BR-10 line in the client codec.** - `parseTaggingResult` moves any category the app does not
    track into "Skipped", after the prompt and the Lambda filter.
36. **Item thumbnails show the whole source photo.** - Nova returns no bounding boxes; cropping would
    need a second model call (BR-3 allows one).
37. **The fitcheck screen opens the camera immediately.** - "Start trip" → shutter → "Tag my items" →
    "Start trip": three in-app taps (NFR-9).
38. **A1 name similarity: token Jaccard ≥ 0.6, and "left"/"right" pieces never merge.** - Jhumkas come
    in pairs and one can be lost; the model already merges cross-photo duplicates, the app only catches
    near-identical names.
39. **`bootstrap(overrides:)` for integration tests.** - The camera app cannot be driven from a test; the
    picker is replaced by one that writes a 1x1 PNG.
40. **Equality tests use runtime instances.** - `const` instances are canonicalized, so `==`
    short-circuits on `identical` and never compares props (found via the coverage gate).
41. **tag-fitcheck hardened after an adversarial review (ADR-0010 revised).** The review found no
    cross-user path but one major defect: BR-3 was enforced as "one result per trip", so concurrent calls
    and repeated invalid answers each made billed Bedrock calls. Fixed: reserve the ledger slot with a
    conditional write before calling Bedrock; the slot is spent once the model answers and released only
    when Bedrock fails before answering; a `done` entry replays its result for the same photo keys; a
    per-user cap of 20 taggings per 24 h bounds the minting of new trip ids. Minor fixes: transient
    Bedrock errors → NETWORK_OFFLINE (retry, slot released) instead of a permanent fallback; ledger
    AccessDenied/NoSuchBucket → FORBIDDEN instead of a retry loop; `maxTokens` 4096 with compact JSON and
    a "cut off" retry; items validated one by one (bad ones dropped, names cut to 80, percentages scaled);
    missing and not-owned photos answer identically; the foundation-model grant only through the profile.
    The fix was applied by a workflow agent whose final report and verifier were lost to the account's
    usage limit; the lead verified it by reading the code, running the suites (Vitest 216 passed) and
    dumping the synthesized IAM statements.
42. **Implementation choices kept from the tag-fitcheck agent:** the ledger is checked with
    `ListObjectsV2` (a prefix-conditioned `s3:ListBucket` reliably turns a missing key into "absent", a
    HEAD might answer 403); the Lambda timeout is 25 s, inside AppSync's 30 s resolver limit, so the Lambda
    finishes or dies before the client gives up; the per-photo limit is 3,750,000 bytes (safe under either
    reading of "3.75 MB"); a photo GET answering AccessDenied counts as "not available" (no ListBucket on
    `fitchecks/`).
43. **AppSync error types are classified in one place (`graphQLErrorCode`).** Found while tracing M3
    error paths: every error type except `Unauthorized` was VALIDATION_ERROR, so a Lambda timeout or
    throttle on `pushPositions` would have dropped a position batch from the upload queue. Timeouts,
    throttling and internal failures are now NETWORK_OFFLINE (retried with backoff); only unknown or
    validation types are VALIDATION_ERROR (dropped, so a permanently bad request never blocks the queue).
44. **"Try again" on the confirm screen after a transient tagging failure.** The AI call is not spent
    then (server and client agree); without the button the only retry path was an unlabelled Back.
45. **Accepted residual risk:** a Lambda killed mid-call leaves its ledger entry `pending`, so that trip
    falls back to manual entry; and new trip ids still allow more taggings within the daily cap. Both are
    documented in ADR-0010 with their upgrade paths.

## M4 (2026-12-18)

46. **A6 definitions** (the brief leaves them open): stay radius 40 m; a fix between 40 m and the leave
    distance is "outside" but breaks a run of far fixes (2 consecutive fixes beyond 75 m confirm a leave);
    `arrivedAt` = first stay fix within 40 m of the final centre, `departedAt` = first fix of the final
    outside run (A3's "first point after the cluster"); qualifies when `departedAt - arrivedAt >= dwell`.
47. **Outside-run replay** (found by the TC-17 tests): stays form and break every ~120 m while walking; a
    stop made just after leaving a walking stay happened inside that stay's unconfirmed outside run and
    was lost. The next stay now starts at the first fix of the outside run and the run is replayed into it.
48. **Dwell-weighted medoid centre** (found on the emulator, TC-36 first run: the cafe stay was named
    "Juice Bar"): a still phone with a 10 m filter only reports when GPS drifts, so a single drifted fix
    followed by a long silence captured that dwell and dragged a weighted mean ~50 m. The medoid is a real
    observed position and robust to one biased fix. Regression test TC-37 replays the shipped demo trace.
49. **Stale fixes ignored** (self-review): Android may deliver an older cached fix; its negative time
    difference would subtract dwell weight.
50. **"All good" = background isolate + `quick_answers` inbox**: flutter_local_notifications 20.1.0 always
    starts a separate FlutterEngine for `showsUserInterface: false` actions (read in its source), so the
    handler only records the tap (retrying on a momentary SQLite lock); the app applies it on attach, on
    resume and every 10 s during a trip. The tap itself is the durable record.
51. **"All good" does not clear MISSING items**: it marks WITH_ME items present; an item already marked
    missing stays missing until the user corrects it in the checklist (avoids a habitual tap undoing a
    loss).
52. **`findPlacesAlong` built in M4** (needed to name a stay, A6 step 4); `IntendedUse: 'Storage'` because
    names are stored (Places terms; verified in the SDK documentation). A5 sampling stays in M6. Places v2
    confirmed available in ap-south-1 with a deliberately invalid request (server-side validation error,
    no search performed).
53. **Notification text without the length twice**: "You just left the place you stayed 14 min." rather
    than the brief's template "…the place you stayed 14 min after 14 min".
54. **Naming capped at 8 s** (self-review): FR-5.2 allows 60 s; a hanging place search must not hold the
    notification (the serialised work queue would also stall).
55. **Detection survives an app restart by replaying the trip's recorded path**; events whose
    `departedAt` matches an existing check are not raised again; fixes arriving during the replay are
    queued, then applied in order.
56. **Riverpod 3 reuses Notifier objects on invalidation** (found by a sign-out test): `build()` runs again
    on the same object, so `onDispose` resets every field (a stale "already registered" flag silently
    disabled departure checks after sign-out). Sign-out now also resets departure detection.
57. **Self-review instead of agents for M4**: the Workflow tool was switched off in this session and
    subagents need an explicit request; the lead traced the risky paths itself (attach/replay/queue,
    detach, sign-out, the background isolate, tap routing) and fixed five defects (DECISIONS 49, 54, 56 and
    the attach-failure and tap-before-navigator cases).
58. **Settings ranges**: dwell 1-60 min (slider 1-30), leave distance 50-300 m (slider 50-200); corrupt
    stored values fall back to the defaults; changes apply from the next trip; defaults come from
    `DWELL_MINUTES` / `LEAVE_DISTANCE_M`.

## M5 (2026-12-19)

59. **A3 is stay-point detection** (Li et al. 2008), not the running-centroid clustering first drafted in
    the M5 plan. The centroid version failed TC-13: its centre drifted 30 m along the walk, and a 2-min
    pause plus the walk through a 100 m-wide cluster passed as a 3-min stop. Now a cluster is the run of
    points within 50 m of its first point; if it is not a stop, the next point anchors a new try. One
    stray point between two in-radius points is skipped (GPS jitter). The centre is the dwell-weighted
    medoid, moved to `geo_math.weightedMedoid` and shared with A6.
60. **Lost Mode reads this phone's path first, the server second** (the UC-06 draft had the reverse).
    The local buffer also holds points not uploaded yet and needs no network. `getTripPath` is used when
    the phone has no path (e.g. after a reinstall). With neither, the NO_PATH_IN_WINDOW banner shows and
    the window times still apply. ponytail: a partial local path is not merged with the server copy; add
    that when trips can span devices.
61. **One LostCase per item, reused.** Opening Lost Mode reuses the item's newest case and opens a new one
    only when there is none. The case's window is saved again only when its evidence (last-present /
    first-missing check ids) changes. Otherwise an active trip's moving "now" end would save on every
    visit. A resolved case is shown read-only.
62. **NOT_FOUND keeps the item LOST; FOUND sets FOUND** (§5.6 has no way back to WITH_ME). Per that state
    machine, a FOUND item is no longer on departure checklists.
63. **Answering an older pending check from Lost Mode asks about the LOST item too** (UC-06 2b). The
    checklist takes `includeItemIds`, so the answer can record the item present or missing and A2 can
    narrow the window. The item's status is not changed. Ordinary checks never list LOST items, so a check
    raised after the loss cannot record a stale "present".
64. **"I lost this" asks for confirmation** in the items sheet: opening Lost Mode sets the item LOST, which
    cannot be undone. The checklist's missing-item offer ("Find it") already is that confirmation.
65. **A3 keeps its fixed 3 min under replay.** At REPLAY_SPEED=10 the demo trace's 15-min Shop Y stay is
    90 s of fix time, so the sped-up demo shows no stop chips (unit and widget tests cover stops).
    Scaling A3 by the replay speed would put a demo concern into the domain.
66. **Self-review for M5** (no workflow tool in this session). Traced: two screens opening the same case
    (one shared autoDispose family instance, one build), answering from Lost Mode while marking another
    item missing (a second Lost Mode screen; the first one recomputes on return), "All good" quick
    answers (they never include LOST items), and `ref` use after async gaps. No new defects; the A3 rework
    (#59) came from the red tests.

## M6 (2026-12-19)

67. **A5 budget**: stop centres first, then the window polyline every 100 m (start, every step, the end if
    more than 50 m past the last sample), thinned evenly to the 10 queries; a sample within 40 m of an
    earlier one is dropped. ponytail: 10 searches of 80 m leave gaps on windows longer than ~1.6 km.
68. **Interim FR-8.1 order** until A4 (M7): time spent within 80 m of the place (each window point's time
    to the next, capped at 30 min, the last one up to the window end), then distance from the path.
    Places more than 150 m from every window point are dropped (A4's rule, applied already).
69. **Places live in their own provider**, keyed on the window through `selectAsync`. The window shows
    at once and places follow (NFR-3: 1 s vs 8 s). Resolving the case does not search again; a new window
    (answered pending check) does. Neither places nor Lost Mode use Riverpod 3's automatic retry (ten
    tries by default): a places try is up to 10 billed searches and Lost Mode's refusals are final. Retry
    is the user's button (UC-06 6a).
70. **Candidate snapshot**: saved into the open LostCase after each successful search. A resolved case
    shows its snapshot without searching. Resolving re-reads the case first, so the snapshot is never
    overwritten by the copy Lost Mode loaded before the search finished.
71. **Contact links**: `tel:` keeps a leading `+` only when the number had one. `wa.me` takes the digits
    only and the text encoded with `Uri.encodeComponent` (spaces as `%20`, not form-style `+`). Numbers are
    assumed international (Places returns them that way). ponytail: no default country code for local
    numbers.
72. **Opening links** goes through `openUrlProvider` (`launchUrl`, external application). No `<queries>`
    manifest entry is needed because `canLaunchUrl` is never called; a `false` result shows "No app on
    this phone can open that."
73. **Device taps in integration tests**: Flutter's live test binding drops device pointer events by
    default, so TC-38 turns `shouldPropagateDevicePointerEvents` on only around the Call step and off
    again before the test ends (the binding checks that). The tap is `adb shell input tap` at the
    button's physical pixels, a real input event through the hit test. The test asserts the app went
    `paused` and came back `resumed`, i.e. another app covered it.
74. **Self-review for M6** (no workflow tool in this session). Traced: a search finishing after the case
    was resolved (the snapshot goes into the resolved case, the outcome is kept), a new window during a
    search (the provider runs again for it), a resolve whose read and save straddle the search's
    snapshot save (that snapshot is lost and the closed case later shows "No places found"; accepted,
    the two saves are milliseconds apart), and numbers without a leading `+` (no country code is
    guessed, #71). No new defects.

## M7 (2026-12-19)

75. **A4 lives in `candidatesAlong`** (`place_candidates.dart`), which already dedupes the places and drops
    the far ones, instead of a separate `loss_scorer.dart`: one pass over the window computes the
    distance, the time nearby and the score. ADR-0005 amended.
76. **Unlisted stops**: a stop (A3) with no place within 60 m of its centre becomes a candidate with id
    `stop:<arrival time>`, the title "Unlisted place where you stopped", no address and no phone (so no
    Call or WhatsApp). An earlier unlisted stop counts as a place, so two stops at the same spot give
    one candidate.
77. **Estimates on screen**: every candidate stays listed (FR-7.1); the top 5 show "Estimate: N %"
    (whole percent, "<1 %" when it rounds to 0). A zero estimate is not shown: snapshots saved before
    A4 have none, and a window with no time in it has nothing to divide.
78. **Silence is dwell**: with the 10 m distance filter a phone that is still sends no fixes, so the
    last point before a silence carries that time (capped at 30 min) in A4 as in A3. A trace that ends
    in a long silence therefore makes its end a strong candidate (in the controller fixture it outranks
    a café 20 m off the path). That is A4 as specified ("long dwell dominates"), not a bug.
79. **Device tests wait for what they tap.** TC-38 run 1 of M7 read the pending check from the controller
    state and tapped "Answer" before the trip screen had been pumped with the banner. A tap on a widget
    that appears after a state change now waits for that widget (`pumpUntilFound`).
80. **Self-review for M7** (no workflow tool in this session). Traced: Σ score = 0 (no division, no
    estimate shown), duplicate stops at one spot (one candidate, #76), a stop exactly 60 m from a place
    (it counts as that place's, the rule is "within 60 m"), an M6 snapshot reopened after M7 (no
    estimates, #77), and the WhatsApp text for an unlisted stop (no phone, so no button). No new
    defects.

## M8 (2026-12-19)

81. **The ledger entry of a deleted trip is overwritten, not deleted** (`{status: "deleted"}`): its item
    names go (BR-8), but it still counts toward the 20-a-day tagging cap, so deleting trips cannot reset
    the cap. The overwrite refreshes LastModified, so it counts for 24 h from the deletion (stricter,
    never looser). ADR-0010 amended.
82. **The ledger entry is found with `ListObjectsV2` on its exact key**, not a HEAD: without
    `s3:ListBucket` a missing key answers 403, not 404. The geo role gets `s3:ListBucket` conditioned on
    `tagging-ledger/*` and `s3:PutObject` on `tagging-ledger/*` (checked in the synthesized template).
83. **The app deletes the records and photos itself**, with the owner-scoped model mutations and Amplify
    Storage `remove`; `deleteTripData` only deletes what no client can reach (tracker history, ledger
    item names) and returns `{deleted: {history, ledger}}`. The original brief had one Lambda delete everything
    and return counts; that Lambda would need DynamoDB and photo-delete grants (photos sit under an
    identity ID the Lambda cannot derive, ADR-0010), and the tracker API reports no count.
84. **Deletion order** (`TripController.deleteTrip`): the trip's local points first (so a flush running
    for another trip cannot re-upload them after the server delete; the offline test proves it), then
    `deleteTripData`, the photos, the records (`refresh()` first so records from another phone go too;
    LostCases, Checks, Items, then the Trip; an already-missing record counts as deleted), the local
    records, and last the notifications of the trip's unanswered checks. Any failure stops there and
    leaves the trip listed; a retry repeats the steps, all of which are idempotent.
85. **No tombstone queue**: deleting needs a connection (ponytail comment in
    `RecordTripRepository.deleteTrip`). Offline nothing on the server is touched and the sheet says
    "Couldn't delete this trip. Check your connection and try again." (the generic NETWORK_OFFLINE text
    promises a sync, which a deletion does not do).
86. **`Trip.canDelete` (M1) instead of the planned `assertDeletable()`**: the controller turns it into
    ILLEGAL_STATE_TRANSITION ("End the trip before deleting it."), and the sheet offers Delete only for
    ENDED trips (`deletable`), so an ACTIVE trip's sheet has no Delete (widget test).
87. **FR-2.4 row**: stays = the trip's departure checks, answered or not (each is one stay of 10+ min);
    distance = `Trip.distanceM`, stored at trip end from the local path; metres under 1 km, otherwise km
    with one decimal; the stays part is left out until the checks have loaded.
88. **TC-20 is split**: the offline part checks the generated schema (every model owner-only, `owner`
    read and delete only, custom operations for signed-in users); the two-user check against AppSync
    needs the deployed sandbox (HANDOFF).
89. **Deleting a trip takes down its check notifications** (self-review): an ended trip keeps its
    unanswered checks and their notifications (they stay answerable), and those notifications name the
    places. Without this a deleted trip's "You just left Cafe X…" stayed in the shade.
90. **Map updates stop when the map's screen closes** (found by M8 device run 1). The trip screen stays
    mounted under Lost Mode and keeps syncing its map while the trip moves; closing it in the middle of a
    sync made the in-flight `addCircle` fail on the destroyed map ("Calling getSourceAs when a newer
    style is loading/has loaded"), an uncaught error in the app. `TripMap` now stops at the next step
    after `dispose` and ignores a platform error only once it is unmounted.
91. **Self-review for M8** (no workflow tool in this session). Traced: a deletion that fails halfway, then
    a retry (records already gone → ConditionalCheckFailed → counted as deleted; S3 deletes are
    idempotent; no tracker history → ResourceNotFound is not an error); an "All good" queued for a
    deleted trip (its check is missing → skipped and cleared); a tapped notification of a deleted check
    ("This check no longer exists."); tagging again under a deleted trip's id (FITCHECK_ALREADY_TAKEN,
    the entry is not `done`); the sheet swiped away during a deletion (fixed: it used to pop the home
    route; widget test). Accepted: a record of another trip that can never sync blocks deletion,
    because `refresh()` pushes first (pre-existing sync behaviour; the user sees the failure message).

## M9 Friends, shared searches and chat

92. **WhatsApp removed** (owner request, 2026-12-19). `Place.whatsAppUri`, the WhatsApp button and its
    message builder are deleted; Call stays. FR-7.3 is marked Not implemented (withdrawn) rather than
    deleted, so the SRS keeps its history; TC-16 now asserts that no WhatsApp button is shown.
93. **Friends live in one DynamoDB table behind one `social` Lambda** (ADR-0011), not in AppSync models:
    owner rules cannot express "an accepted friend may read my rounded position" or "the two
    participants may read this search". The table is created in `backend.ts` (`pk`/`sk`, on demand, TTL
    on `expiresAt`, `RemovalPolicy.DESTROY` like the rest of the sandbox); the table name reaches the
    Lambda as `SOCIAL_TABLE`.
94. **Narrow IAM for the social Lambda.** `grantReadWriteData` would add Scan, BatchWriteItem,
    ConditionCheckItem and more; the Lambda gets `dynamodb:GetItem`, `Query`, `PutItem` and `DeleteItem`
    on its table only (TransactWriteItems is authorised per Put and Delete). Checked in the synthesized
    template.
95. **Optional AppSync arguments may arrive as `null`.** `setProfile(name, sharing)` treats `null` as
    "keep the current value" (a test was written first and seen failing), and the app omits null
    variables (`{'name': ?name}`).
96. **Polling, not push** (ADR-0011): the shared-search screen polls every 5 s while open; Home and the
    Friends screen refresh on open and resume. A poll that overlaps a send is dropped (a send counter),
    so a reply in flight never hides the message just sent.
97. **Presence is a foreground, opt-in reading** (BR-1 note, BR-11). With sharing on, the app reads one
    position on open or resume (`LocationSource.current()`, low accuracy, 20 s limit) and reuses trip
    fixes while a trip records; nothing is added to any path and nothing runs in the background outside
    a trip. It sends only if the permission was already granted (it never prompts for this), rounds to 3
    decimals, and throttles attempts (not successes) to one per 5 min, so a failing network is not
    retried on every fix. Turning sharing on sends at once (forced).
98. **A shared search is a copy** of one lost window: item name (80 characters), window times, the path
    thinned evenly to 300 points keeping both ends, no timestamps, and the 5 most likely places (titles
    120, addresses 200, a phone longer than 40 characters dropped, estimates clamped to 0..1). The Lambda
    applies the same limits and keeps only known fields. Place ids may be up to 500 characters (Places
    v2 ids are long opaque strings).
99. **Who to ask first**: accepted friends whose position is under 24 h old, nearest to the likeliest
    place (the top estimate, or the window's last point when no places were found), then everyone else
    by name. Pending requests are not listed (the Lambda would refuse them with NOT_FRIENDS anyway).
100. **Local mode has a demo world** (`LocalSocialService`): Asha (a friend sharing a position 4 min old
     near the demo route) and Kabir (a pending request); Asha answers the first message in a search
     after 8 s ("I'm nearby, I'll check <top place>."). Unknown codes give FRIEND_CODE_UNKNOWN, as the
     Lambda would. It makes the feature demonstrable without a deployed backend.
101. **The maps reuse `lostMapBuilderProvider`** (the Lost Mode map with pins) for the friends map and
     the shared search, with two new pin kinds (friend, place); a map with pins and no path fits the
     pins. No second map widget.
102. **Signing out forgets friends**: `friendsControllerProvider` and `presenceControllerProvider` are
     invalidated with the other per-user state, so another account never sees the previous friends or
     sends a position on their behalf.
103. **Deleting a trip deletes its shared searches** after its path data and before its photos and
     records (BR-8); a failure stops there and keeps the trip listed for a retry, like the other steps.
104. **Self-review for M9.** Found: a position send already past its "sharing on" check could write
     after "sharing off" deleted the row, leaving the position visible to friends for up to 24 h.
     `getSocial` now also reads the friend's profile and shows a position only while their sharing is on
     (BR-11 enforced where it is read; the test was written first and seen failing; the contract fixture
     gained the friends' profile rows). Traced: a friend removed while a search is open (the next poll
     gets FORBIDDEN → "This search has ended."); two users adding each other (the second add accepts
     the first; two adds at the same moment are two transactions, the later one wins and leaves one
     consistent request); a code collision on allocation (conditional put, next code); the chat list is
     reversed so the newest message stays in view; a pending request never sees a position (the contract
     fixture's INCOMING edge, with Kabir sharing). Accepted: names are copied at request time and not
     updated on rename; a chat keeps only the last 200 messages; no blocking or reporting (LIMITATIONS).

## M10 Stitch UI (2026-12-19)

105. **The theme does most of the work.** One `presentation/theme.dart` turns the Stitch tokens ("Jhumka
     Rose & Coral": colours, type, radii, motion) into a `ColorScheme` and component themes (buttons,
     cards, chips, inputs, sheets, dialogs, app bar, bottom bar). Every screen picks it up; screens were
     only rebuilt where the Stitch layout or a listed animation differs (Home, checklist rows, the
     tracking pill, the launch).
106. **Fonts are bundled, not fetched.** Plus Jakarta Sans 700/800, Lato 400/700 and Spline Sans Mono
     500 as Latin-subset TTFs (Fontsource builds of the Google Fonts files, OFL texts beside them) in
     `assets/fonts`. No `google_fonts` package: no runtime download, works offline, nothing new to pin.
107. **All motion is finite.** The sway is one damped 1.8 s swing (on launch and pull to refresh, as the
     brief says), the tracking pulse is 3 rings when tracking starts, pops and slides run once, the
     shimmer runs only while tagging. A repeating animation would keep `pumpAndSettle` (used by every
     widget test) from settling and would cost battery for decoration. When the system asks for reduced
     motion, all of it is skipped. A ring per location fix is the upgrade if the pill gets the stream.
108. **The launch wipe waits for the screen.** It starts on the frame after the first and holds the
     curtain 450 ms before the 700 ms wipe. Seen on the emulator: timed from `initState`, it finished
     before the first debug frame was drawn, and Android 12+ fades its own splash out over the first
     frames. In a profile (AOT) build the curtain is then seen sliding off Home. The Android launch
     background is rose so the system splash leads into it.
109. **Home deviates from Stitch in three small ways.** The filter chip reads "Past", not "Past trips":
     the section header keeps that text, and the emulator tests wait for it as the sign that a trip
     reached history. The "Friends" chip opens the Friends screen (friends are not a filter of trips).
     Home is a `Column` in a scroll view, not a lazy list, so the history is always built (ponytail
     comment; a sliver list if histories grow into the hundreds).
110. **Starting and Lost Mode from Home.** The left hero card says "Start trip" (no trip) or "Active
     Trip" (opens it); the docked centre button does the same with the tooltip "New trip" or "Open
     trip", so "Start trip" stays one visible text for NFR-9. The Lost Mode card opens the items sheet
     of the active or latest trip, where "I lost this" already lives; with no trip it says so.
111. **Profile tab.** Departure checks, Friends and Sign out (moved from Home's app bar). Stitch's
     "data deletion" maps to the existing per-trip "Delete trip"; no account-deletion control is added,
     since the SRS has none.
112. **Checklist rows.** The switches became cards: a tap still toggles; a horizontal drag tilts the
     card up to 3° and snaps it to With me (right) or Missing (left) past 60 px or a 600 px/s fling;
     a shorter drag snaps back unchanged. Each row reports `toggled` to screen readers. The emulator
     test's finder moved from `SwitchListTile` to `ListTile`.
113. **Home search** filters past trips by title, date line and item names (each row watches its own
     items). The active trip is always shown.
114. **Not built from the brief, and why.** The dashed path and the "Breadcrumb Rewind": maplibre_gl
     0.22's line annotations have no dash option (only style layers do) and animating the line means
     redrawing its source every frame; the map colours now follow the tokens instead (path rose, lost
     stretch crimson, pins emerald / coral / crimson). The curved-wave nav shape: a notched
     `BottomAppBar` stands in. The confirm-items swipe carousel: the list stays, with pop-in cards.
     The checkmark morph on "All good" in the departure card: that card has only "Answer"; a one-tap
     answer there would change FR-5.5.
115. **Sign in.** With a backend, sign in and sign up show the portrait and the title above Amplify's
     `SignInForm` / `SignUpForm` (forgot password comes with the form); confirm-code and reset steps
     keep the stock UI. Seen on the emulator once (a device test that started in Amplify mode with no
     session): portrait, title, Email, Password, Sign In, "Forgot your password?", "Create an
     account". Signing in was not tried.
116. **Device tests run on the fakes.** Since the sandbox deployment `amplify_outputs.dart` holds a real
     config, so `BACKEND=auto` picks Amplify and the device tests stopped at sign in. They now pass
     `--dart-define=BACKEND=fake` (README, TEST_REPORT). The test helper resumes a trip through the
     "Active Trip" card, and the Lost Mode test waits 1 s after the departure banner appears, because
     a tap during its 260 ms slide lands outside the banner's parent.

## M11 NVIDIA tagging (2026-12-20)

117. **Tagging moves to NVIDIA's hosted Nemotron 3 Nano Omni; Bedrock stays as a switch.** Every
     Bedrock quota in the account is 0 (HANDOFF §3), so tagging could not run. The owner chose NVIDIA's
     free endpoint (`nvidia/nemotron-3-nano-omni-30b-a3b-reasoning`, OpenAI-style chat completions,
     image input). `logic.ts` gains `nvidiaChat` beside the Converse call and picks it when
     `deps.nvidia` is set; the handler sets it when `TAGGING_PROVIDER` is `nvidia` (the default in
     `backend.ts`). Everything around the call is unchanged: the one-call-per-trip ledger, the
     stricter retry, the JSON parsing and the category filter. Choices: not streamed; thinking off
     (`chat_template_kwargs.enable_thinking: false`, as in NVIDIA's example; a `<think>` block is
     stripped anyway); `temperature: 0`; 11 s per call so a call and its retry fit the 25 s Lambda;
     a 202 is polled on `/v1/status/<id>`; 429 → RATE_LIMITED, 5xx / network / timeout →
     NETWORK_OFFLINE, other errors → TAGGING_FAILED; only JPEG and PNG (NVIDIA's listed formats),
     refused before the trip is reserved. The key is an Amplify secret (`NVIDIA_API_KEY`), never in
     git or logs. Costs: the photos leave AWS for a trial service (LIMITATIONS).

## M12 Sample account and record sync (2026-12-20)

118. **Models declare `id`.** The app creates records with its own ids (offline first). With
     field auth on `owner`, Amplify's create resolver checks every input field against the owner's
     allowed fields, which list only declared fields, so the implicit `id` was refused: no record
     ever reached the deployed API (found on 2026-12-20 while seeding). Declaring `id: a.id().required()`
     puts it on the list; `owner` stays read and delete only, and a create that sets another owner is
     still refused (checked on the deployed API).
119. **Live position = the jhumka logo.** On a live trip (no Lost Mode highlight) the newest fix is a
     MapLibre symbol with `assets/images/jhumka.png`, moved with `updateSymbol` on each fix. Lost Mode,
     the friends map and shared searches keep their pins only.
120. **Plain header text.** The owner asked for the name written normally: "Jhumka Gira Re" in Plus
     Jakarta Sans ExtraBold, replacing the ringed "Jhumk(a) / Gira (R)e" wordmark (DECISIONS #108).
121. **Sample account.** Created with `admin-create-user` (email `demo@jhumkagirare.example`, a
     reserved example domain, so no mail is sent) and seeded through the app's own GraphQL operations
     by `scripts/seed_sample.py`, so the records have exactly the app's shapes. The password is given
     to the owner, not stored in git. Paths live in the tracker for 30 days; re-run the script after.
122. **Portrait logo (M13).** The owner chose the portrait as the app's logo. One round badge (the face
     and jhumkas cropped from the source art, on blush `#FAE2EC`, white ring) is used for the launcher
     icon, the Home header and the live-position marker (replacing #119's jhumka). The launcher uses an
     adaptive icon (blush background, face foreground) because minSdk is 26; the legacy PNGs are the
     same badge. The jhumka stays in the motion pieces, where it swings. The source art stays out of
     git (`logo/` is ignored); only the generated sizes are committed.
