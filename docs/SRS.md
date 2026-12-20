# Software Requirements Specification: Jhumka Gira Re

IEEE 830 structure. Seeded from the product brief in M0. The **Status** columns are updated at the end of
every milestone from real test runs (see `docs/TEST_REPORT.md`); `docs/TRACEABILITY.md` maps each
requirement to code and test cases.

Status values: **Planned**, **Implemented** (code plus a passing test), **Partial**, **Revised** (built
differently from this SRS, footnoted), **Not implemented**.

## 1. Introduction

### 1.1 Purpose
This document specifies the requirements of Jhumka Gira Re, an Android app with an AWS backend that
helps people work out where on a trip they lost a small item. It is the reference for design
(`docs/ARCHITECTURE.md`), testing (`docs/TEST_PLAN.md`) and the final report.

### 1.2 Scope
At the start of a trip the user takes one fitcheck photo and optional item photos. AI tags only small,
easy-to-lose items (jewellery, watches, glasses, wallets, keys, bags...) as the trip inventory. The app
records the path. Each time the user stays somewhere for 10 minutes or more and then leaves, it asks
"Still have everything?" (a departure check). When an item is missing, Lost Mode highlights the part of
the path between the last check where the item was present and the check where it was missing, and
lists the places along that segment, ranked by likelihood, with one-tap call. Friends can see each other
on a map, and the user can ask a nearby friend to go and look at those places and chat with them about
it (F9, added on 2026-12-19 at the owner's request).

**In scope (Must):** F1-F7, F9. **Should:** F8. **Out of scope:** more than one fitcheck per trip, tagging
clothing or footwear, tracking devices with their own finder (AirPods, smartwatches, the phone), iOS, web,
live trip sharing (F9 shares a rounded position at most every 5 min and a copy of one lost window, never
the live trip), push notifications for friend requests and messages, a community lost-and-found board,
voice search, Hindi UI, payments, admin panel, Bluetooth tag hardware.

### 1.3 Definitions, acronyms, abbreviations

| Term | Meaning |
|---|---|
| Trip | A recorded outing, ACTIVE then ENDED. |
| Fitcheck | The one start-of-trip photo session: one full fitcheck photo plus up to 5 item photos. |
| Inventory | The confirmed list of items for a trip (from the fitcheck, edited by the user). |
| Stay | Remaining within 40 m of one spot (A6). |
| Departure check | A check raised when the user leaves a stay of 10 min or more; PENDING until answered. |
| Evidence | The start fitcheck plus every ANSWERED departure check (BR-6). |
| Lost window | Time interval in which an item was lost: last present evidence to first missing evidence (A2). |
| Lost Mode | Screen that shows the lost window, the highlighted path segment and ranked places. |
| Friend code | Six characters (no 0, O, 1 or I) that another user types to send a friend request (FR-9.1). |
| Shared search | A copy of one lost window (item, times, path, top places) shared with one friend, with its chat (FR-9.5, FR-9.6). |
| AWSJSON | AppSync scalar carrying JSON, serialized as a string on the wire. |
| FR / NFR / BR / UC / TC | Functional requirement / non-functional requirement / business rule / use case / test case. |

### 1.4 References
- The product brief (kept outside the repository).
- IEEE Std 830-1998, Recommended Practice for Software Requirements Specifications.
- `docs/ARCHITECTURE.md`, `docs/API.md`, `docs/ERROR_CODES.md`, `docs/CONFIG.md`; ADRs in `docs/adr/` (kept locally, not in git).

### 1.5 Overview
Section 2 describes the product context, users and constraints. Section 3 lists the specific
requirements: external interfaces, functional requirements, non-functional requirements, business rules,
roles and permissions, and use cases.

## 2. Overall description

### 2.1 Product perspective
A new, self-contained system: a Flutter Android client (layered: presentation, application, domain,
data) talking to an AWS Amplify Gen 2 backend (Cognito, AppSync GraphQL with DynamoDB models, Lambda
custom operations, a DynamoDB table for friends and shared searches, S3, Amazon Location Tracker and
Places; photo tagging through NVIDIA's hosted Nemotron 3 Nano Omni, Amazon Bedrock as a fallback). Map tiles come straight
from Amazon Location Maps with a restricted API key.

### 2.2 Product functions
F1 Authentication, F2 Trip lifecycle, F3 Live tracking, F4 Start fitcheck and inventory, F5 Departure
checks, F6 Lost Mode, F7 Places and contact, F8 Loss probability (Should), F9 Friends and shared searches.

### 2.3 User characteristics
Everyday smartphone users moving through markets, cafés and events, often in India. No technical skill
is assumed. Interactions must be short (NFR-9): starting a trip, answering a check and "I lost this"
each take three taps or fewer.

### 2.4 Constraints
Record: Android only; GPS accuracy in dense markets can be 20 to 50 m, which can fake small movements during a stay; small items may not be visible in the full-body fitcheck (mitigation: item photos and manual add during confirmation); the AI may misclassify an item's category (mitigation: server-side filter plus user confirmation); users may ignore notifications, which leaves checks PENDING; Android battery optimisation can delay background work, so the foreground service must stay alive; places data in Indian bazaars may lack phone numbers; dependence on Amazon Location, Bedrock model availability in the chosen region, and Cognito; a personal AWS account or hackathon credits.

### 2.5 Assumptions and dependencies
- The user carries the phone for the whole trip and keeps location services on.
- Amazon Location Places has entries (ideally with phone numbers) for the places visited.
- NVIDIA's hosted chat completions API is reachable with a valid key (revised 2026-12-20: the account's
  Bedrock quotas are 0). For the fallback, Bedrock Nova Lite is reachable in the deployment region
  (ap-south-1 uses the `apac.amazon.nova-lite-v1:0` inference profile).
- A personal AWS account or hackathon credits covers the free-tier-sized usage (NFR-11).

## 3. Specific requirements

### 3.1 External interface requirements
- **User interfaces:** Material 3 Android screens: sign-in (Amplify Authenticator), home with trip
  history, permission rationale, fitcheck capture, inventory confirmation (with a collapsed "Skipped"
  list), trip map with "Tracking on" pill and Stop, departure checklist, Lost Mode with "Ask a friend",
  friends (name, friend code, sharing switch, map, requests), shared search with chat, settings.
- **Hardware interfaces:** GPS/fused location, camera, notification shade.
- **Software interfaces:** AppSync GraphQL (model CRUD and 16 custom operations, `docs/API.md`), S3 via
  Amplify Storage, Cognito via Amplify Auth, Amazon Location Maps style URL.
- **Communication interfaces:** HTTPS only; GraphQL over HTTPS with Cognito user-pool JWTs.

### 3.2 Functional requirements

| ID | Requirement | Pri. | Milestone | Status |
|---|---|---|---|---|
| **F1 Authentication** | | | | |
| FR-1.1 | Sign up and sign in with email and password through Cognito (Authenticator UI) | H | M1 | Partial¹ |
| FR-1.2 | Session persists across app restarts; sign-out clears locally cached trip data | H | M1 | Partial⁴ |
| **F2 Trip lifecycle** | | | | |
| FR-2.1 | Start a trip (optional title): take the fitcheck (F4); once the inventory is confirmed, the trip becomes ACTIVE and tracking starts | H | M1 | Implemented |
| FR-2.2 | At most one ACTIVE trip per user (BR-2); a second start returns TRIP_ALREADY_ACTIVE | H | M1 | Implemented |
| FR-2.3 | End trip: stop tracking, flush the buffer, set ENDED | H | M1 | Implemented |
| FR-2.4 | List past trips with date, distance and number of stays | M | M8 | Implemented |
| FR-2.5 | Delete a trip and all its data: records, photos, tracker history (BR-8) | M | M8 | Implemented¹⁹ |
| **F3 Live tracking** | | | | |
| FR-3.1 | Ask for location and notification permissions with a rationale screen; handle denied and permanently denied | H | M2 | Implemented |
| FR-3.2 | Track in an Android foreground service with a persistent notification while ACTIVE | H | M2 | Implemented |
| FR-3.3 | Draw the path live and follow the user; discard fixes with accuracy worse than 50 m | H | M2 | Implemented |
| FR-3.4 | Buffer points locally and upload them in batches to the Tracker; no loss when offline | H | M2 | Implemented |
| FR-3.5 | Replay mode: feed a recorded trace instead of GPS, for demos and tests | H | M2 | Implemented |
| **F4 Start fitcheck and inventory** | | | | |
| FR-4.1 | At trip start, take **one** fitcheck photo (camera, required) and optionally up to 5 item photos (camera or gallery); compress them and upload them to a private, identity-scoped S3 path | H | M3 | Implemented |
| FR-4.2 | AI tags the losable items across all the photos in one request, merges an item that appears in several photos into one entry, and records which photos each item came from (A1) | H | M3 | Implemented |
| FR-4.3 | Only allowed categories are tagged (BR-10): clothing, footwear, the phone and self-tracked devices are skipped. The confirm screen shows a collapsed "Skipped" list so the user can see what was left out | H | M3 | Implemented |
| FR-4.4 | The user confirms, renames, adds or removes items before the trip starts (BR-4); manual entry if AI fails or finds nothing | H | M3 | Implemented |
| FR-4.5 | Exactly one fitcheck session per trip (BR-3); a second attempt returns FITCHECK_ALREADY_TAKEN | H | M3 | Implemented |
| FR-4.6 | Each item shows a thumbnail from its source photo in the checklist, the item list and Lost Mode | M | M3 | Implemented⁹ |
| **F5 Departure checks** | | | | |
| FR-5.1 | Detect a stay: the user remains within 40 m of one spot for 10 min or more (A6) | H | M4 | Implemented |
| FR-5.2 | When the user leaves that stay (A6), raise exactly one local notification within 60 s: "You just left <place> after N min. Still have everything?" | H | M4 | Implemented |
| FR-5.3 | The notification has an "All good" action that records every item as present without opening the app | H | M4 | Implemented |
| FR-5.4 | Tapping the notification opens a checklist of the inventory; the user marks missing items and saves | H | M4 | Implemented |
| FR-5.5 | Checks the user hasn't answered stay PENDING and can be answered later from the trip screen; PENDING checks are ignored by Lost Mode | H | M4 | Implemented¹² |
| FR-5.6 | Marking an item missing offers to open Lost Mode for it immediately | M | M4 | Implemented |
| FR-5.7 | Each stay is shown on the path as a pin with place name, duration and check result; the trip start pin shows the fitcheck photo | M | M4 | Implemented |
| FR-5.8 | Settings: stay threshold (default 10 min) and leave distance (default 75 m) | L | M4 | Implemented |
| **F6 Lost Mode** | | | | |
| FR-6.1 | Marking an item lost computes the lost window (A2) | H | M5 | Implemented |
| FR-6.2 | Highlight the window's path segment and show "between 4:10 PM (left Café X, all good) and 5:02 PM (left Shop Y, missing)" | H | M5 | Implemented¹⁴ |
| FR-6.3 | Save a LostCase; the user can resolve it as FOUND or NOT_FOUND | M | M5 | Implemented |
| **F7 Places and contact** | | | | |
| FR-7.1 | List places along the window segment (A5) with name, address and distance from the path | H | M6 | Implemented¹⁶ |
| FR-7.2 | Call button (`tel:`) when a phone number is available | H | M6 | Implemented¹⁷ |
| FR-7.3 | WhatsApp button opens `wa.me/<digits>` with a prefilled message (item, time window, date). Text only: wa.me cannot attach images | M | M6 | Not implemented²¹ |
| **F8 Loss probability (Should)** | | | | |
| FR-8.1 | Rank candidate places and unmatched stops with A4; show a percentage labelled "estimate". Until this is built, sort candidates by time spent nearby | M | M7 | Implemented¹⁸ |
| **F9 Friends and shared searches** | | | | |
| FR-9.1 | The user picks the name friends see and gets a 6-character friend code (no 0/O/1/I) to give to friends | H | M9 | Implemented²² |
| FR-9.2 | Entering a friend's code sends a request; the other user accepts or declines; either side can remove the friendship, which also ends their shared searches | H | M9 | Implemented²² |
| FR-9.3 | Location sharing, off by default. When on, the phone sends its position rounded to 3 decimals (about 110 m) at most every 5 min: when the app opens or resumes, and from trip fixes while a trip records. Turning it off deletes the stored position at once; positions older than 24 h are never shown | H | M9 | Implemented²³ |
| FR-9.4 | Friends map: accepted friends who share are pins on a map, listed with "Seen N min ago" | H | M9 | Implemented²² |
| FR-9.5 | Ask a friend: from Lost Mode the user picks a friend (nearest to the most likely place first) and shares a snapshot: item name, window times, the window's path (at most 300 points, no timestamps) and the top 5 places with estimates and phone numbers. The friend sees the map and the places and can call them | H | M9 | Implemented²² |
| FR-9.6 | Chat: the two participants of a shared search exchange text messages (1 to 500 characters), oldest first, refreshed every 5 s while open. Either participant can end the search, which deletes it and its messages; deleting the trip deletes its searches (FR-2.5) | H | M9 | Implemented²⁴ |

Status notes (updated per milestone):
1. FR-1.1: Authenticator wiring and Cognito email auth are in place and synthesize; a real sign-in needs
   the deployed sandbox (HANDOFF §2). In fake mode there is no sign-in.
4. FR-1.2: sign-out clearing is implemented and tested; session persistence across restarts is Amplify
   Auth's token storage and is only verifiable against a deployed backend.
5. NFR-4: distance filter 10 m, 15 s / 20-point batches and event-driven detection are implemented and
   tested; the 60-minute battery measurement is a field test (not executed).
6. NFR-5: offline buffering and duplicate-free re-upload are tested (TC-04, getTripPath de-duplication);
   survival across an app kill on a device was not exercised.
7. NFR-6: pill + one-tap Stop + foreground-service notice verified (TC-30). Delete removes the trip's
   records, photos, path history, ledger item names and local points (FR-2.5, TC-19, TC-40); against
   deployed AWS it was not run (global note). The emulator did not draw the tracking notice in its
   shade although Android lists it as active (TEST_REPORT M2); to be confirmed on a phone.
8. NFR-7: owner rules, locked `owner` field (schema test TC-20, offline part), sub-derived DeviceId for
   writes, reads and deletes (TC-06), photo ownership by `owner-sub` metadata (M3) and least-privilege
   IAM (synthesized templates) are in place. Partial because the two-user check against AppSync (TC-20)
   needs the deployed sandbox.

9. FR-4.6: the trip's item list (M3), the departure checklist (M4), the items sheet and the Lost Mode
   header (M5) all use the same thumbnail widget (TC-34, Lost Mode widget test).
10. NFR-9 (final count, M8): starting a trip takes three taps (Start trip, Tag my items, Start trip;
    widget test); answering a departure check takes three with one item missing (the notification, the
    item, Save; checklist widget tests) and two with none (the notification, All good); "I lost this"
    takes three from the trip screen (item, I lost this, Find it; widget test); "All good" is one tap on
    the notification (TC-36, emulator). No study with users was run.
11. NFR-11: photos are compressed on capture (1600 px, JPEG quality 75), one AI call per trip and at most
    20 taggings per user per day are enforced server-side; actual AWS cost was not measured.

12. FR-5.5: PENDING checks are kept and answerable from the trip screen (banner, stay chips, pins). Lost
    Mode ignores them as evidence (A2, TC-12) and offers to answer the ones inside the window.
13. NFR-2: the departure notification is posted as soon as the leave is confirmed (2 fixes beyond the leave
    distance, about 30-40 s after crossing 40 m at walking pace; naming the place is capped at 8 s); the
    60 s budget with the screen locked and the tagging latency still need field measurement.
14. FR-6.2: the path comes from this phone's buffer first and from the server when the phone has none
    (DECISIONS #60). With neither, a "No path was recorded in that time window." banner keeps the window
    times (UC-06 2a). Verified on the emulator (TC-38, `docs/screenshots/m5-lost-mode.png`).
15. NFR-3: on the emulator the window text appeared 390-809 ms after tapping Find it (seven timed runs)
    and the places list 705-1171 ms after it (six runs; TC-38, including up to ~0.4 s of test polling
    each). The places were the demo
    `FakePlaceSearch`; the latency of the real Amazon Location search was not measured.
    After the M10 UI the two timed M10 runs measured 1712 ms and 1026 ms (window) and 2938 ms and
    1558 ms (places), over the 1 s target. A second emulator (not started by this work) was on the
    machine during both; the cause was not isolated.
16. FR-7.1: A5 queries the window's stops first, then the path every 100 m (at most 10 queries); places
    more than 150 m from every window point are dropped and the distance shown is to the nearest point
    (DECISIONS #67, #68). The real search (`findPlacesAlong`, Amazon Location) is tested with mocked
    clients (TC-15, Vitest); the app and the emulator used the demo places.
17. FR-7.2: the `tel:` link is built in the domain (TC-16) and opened in the dialer (`url_launcher`). On
    the emulator a real tap on Call opened the Phone app (TC-38).
18. FR-8.1: A4 ranks the places and the stops with no place within 60 m ("Unlisted place where you
    stopped"); the top 5 rows show "Estimate: N %" (DECISIONS #75-78). On the emulator the candidates
    were the demo places. A trace that goes silent while the phone is still counts as dwell at its last
    point (up to 30 min), so an unlisted stop can outrank a named place.
19. FR-2.5: allowed only for ENDED trips (§5.6). The app deletes the trip's local points first, then calls
    `deleteTripData` (tracker history; the tagging-ledger entry is overwritten so its item names go but
    it still counts toward the daily cap), deletes the photos (Amplify Storage) and the records
    (owner-scoped model mutations, then the local copy). A failure stops there and leaves the trip
    listed for a retry; offline nothing on the server is touched (DECISIONS #81-86). The design-stage
    API had one Lambda delete everything and return counts (original brief); the Lambda has no access to
    records or photos, so the app deletes those with the owner's own permissions. Verified with mocked
    AWS clients (TC-19, Vitest), fakes (TC-19, TC-40) and on the emulator in local mode (TC-38, M8 run).
20. NFR-10: minSdk 26 (Android 8.0) is set; every device run used one Android 15 (API 35) emulator. No
    physical device and no API 26 image were tested.
21. FR-7.3: built in M6, withdrawn on 2026-12-19 at the owner's request (DECISIONS #92). The WhatsApp
    button, its `wa.me` link and its message were removed; Call (FR-7.2) stays. TC-16 now checks that
    no WhatsApp button is shown.
22. F9 (FR-9.1 to FR-9.6): the `social` Lambda is verified with Vitest over an in-memory table and
    mocked DynamoDB clients (TC-41 to TC-46), the app with `LocalSocialService` (a demo world: Asha, a
    sharing friend near the demo route who answers in the chat, and Kabir, a pending request), unit,
    widget and contract tests, and on the Android 15 emulator in local mode (TC-48, M9 run,
    `docs/screenshots/m9-*.png`). Two users on two phones against the deployed backend were not tried
    (global note).
23. FR-9.3: a position is sent only if the location permission was already granted (the app never asks
    for it just to share), and every attempt counts toward the 5 min, so a failed send waits too. While
    the app is closed and no trip records, nothing is sent, so friends see the last position with its
    age ("Seen 2 h ago") until it expires after 24 h.
24. FR-9.6: the chat polls every 5 s while the shared-search screen is open; there are no push
    notifications, so the friend sees a new search or message when they open the app (LIMITATIONS).
    The Lambda returns the last 200 messages.

**Global note:** no requirement has been exercised against deployed AWS services (the sandbox could not
be deployed, see `docs/HANDOFF.md` §2). Backend logic is verified with Vitest + mocked AWS clients and an
offline CDK synth; the app with fakes, unit/widget tests and an Android 15 emulator.

### 3.3 Non-functional requirements

| ID | Category | Requirement | Milestone | Status |
|---|---|---|---|---|
| NFR-1 | Performance | A new GPS fix appears on the map within 2 s (drawn locally, not after upload) | M2 | Implemented |
| NFR-2 | Performance | Fitcheck tagging returns within 10 s (p95) on 4G for an image of 400 KB or less. A departure notification appears within 60 s of leaving a stay, even with the screen locked | M3, M4 | Partial¹³ |
| NFR-3 | Performance | Lost Mode shows the window within 1 s and places within 8 s | M5, M6 | Partial¹⁵ |
| NFR-4 | Battery | Distance filter of 10 m or more, batched uploads (every 15 s or 20 points), stay and leave detection driven by incoming fixes rather than polling; measure battery drain over a 60-minute trip | M2 | Partial⁵ |
| NFR-5 | Reliability | Points survive offline periods and app kills (sqflite buffer); flushing produces no duplicates | M2 | Partial⁶ |
| NFR-6 | Privacy | Tracking only while a trip is ACTIVE, always with a visible notification and an in-app tracking indicator; Stop is one tap; Delete removes everything | M2, M8, M10 | Implemented⁷ |
| NFR-7 | Security | Owner-only data access; Lambdas take identity only from `event.identity.sub`; least-privilege IAM; no secrets in git | M1-M9 | Partial⁸ |
| NFR-8 | Maintainability | `domain/` is pure Dart (no Flutter or AWS imports) with 90% or more line coverage; zero analyzer warnings; one-way layering (Section 5.2) | M0-M10 | Implemented |
| NFR-9 | Usability | Start trip with fitcheck, answering a departure check, and "I lost this" each take 3 taps or fewer; "All good" takes 1 tap from the notification | M8, M10 | Implemented¹⁰ |
| NFR-10 | Portability | Android 8.0 (API 26) and later; tested on one physical device and one emulator | M8 | Partial²⁰ |
| NFR-11 | Cost | Runs within AWS free tier or hackathon credits; photos compressed before upload | M3 | Partial¹¹ |
| NFR-12 | Traceability | Every FR maps to code and at least one test in `docs/TRACEABILITY.md` | M0-M9 | Implemented |

### 3.4 Business rules

- **BR-1** Location is recorded only while a trip is ACTIVE and the foreground notification is showing.
  *(Revised: on Android 13+ the notice is only visible when the user allows notifications; the app asks
  for it before tracking and, if refused, still tracks with the in-app pill, the status-bar location icon
  and the system Task Manager entry, and tells the user the notice is hidden. See DECISIONS #29-30.)*
  *(M9: with "Share my location with friends" on, the app also reads one position when it is opened or
  brought to the foreground and sends it rounded to friends (FR-9.3, BR-11). It is not added to any path
  and nothing runs in the background outside a trip. See DECISIONS #97.)*
- **BR-2** A user has at most one ACTIVE trip.
- **BR-3** Each trip has exactly one fitcheck session, at the start: one fitcheck photo plus up to 5 item photos. The confirmed result is the trip's inventory, and every later check refers to these same items. This is the only AI call per trip.
- **BR-4** AI output is only a suggestion. Nothing is saved until the user confirms it.
- **BR-5** A user can read and write only their own trips, photos, positions, checks and lost cases.
  F9 adds two narrow exceptions, BR-11 and BR-12.
- **BR-6** Evidence for an item = the start fitcheck plus every **answered** departure check. Lost window = from the last evidence point where the item was confirmed present to the first later one where it was marked missing. If there is no later missing mark, the window ends at trip end (or now, if still ACTIVE). PENDING checks are not evidence.
- **BR-7** The app never contacts a place automatically. Calls need a user tap. *(The WhatsApp message
  was withdrawn in M9, FR-7.3.)*
- **BR-8** Deleting a trip deletes its records, its S3 photo and its tracker position history, and (M9)
  the searches shared from it with their messages.
- **BR-9** A departure check is raised only for a stay of 10 min or more, at most once per stay, and only after the leave is confirmed (A6).
- **BR-10** Only small, losable items are tracked. **Allowed categories:** EARRINGS, RING, NECKLACE, BANGLE_BRACELET, NOSE_PIN, WATCH (non-smart), EYEWEAR, HAIR_ACCESSORY, WALLET_PURSE, KEYS, BAG, CAP_HAT, SCARF_DUPATTA, UMBRELLA, BOTTLE, POWER_BANK, ID_CARD, OTHER_SMALL_ITEM. **Excluded:** CLOTHING (t-shirts, shirts, tops, kurtas, pants, jeans, skirts, dresses, jackets, sweaters), FOOTWEAR, PHONE, SELF_TRACKED_DEVICE (AirPods and other earbuds, smartwatches, anything with a finder tag). The rule is enforced twice: in the AI prompt and by a server-side filter in the Lambda. The user can still add any item by hand.
- **BR-11** A user's position reaches only their accepted friends (not pending requests), only while
  their sharing is on, only rounded to 3 decimals, and never once it is older than 24 h.
- **BR-12** A shared search can be created only between accepted friends, and only its two participants
  can read it, write in its chat or end it.

### 3.5 Roles and permission matrix

Roles: **Visitor** (signed out), **Owner** (signed-in user, on their own data), **Other user** (signed in, someone else's data), **System actors** (Location service, Stay detector).

| Operation | Visitor | Owner | Other user |
|---|---|---|---|
| Sign up, sign in | C | - | - |
| Start, end, list, delete trip | - | C R U D own | - |
| Upload or read fitcheck and item photos | - | C R own | - |
| Push positions, read path | - | C R own | - |
| Tag fitcheck (AI), once per trip | - | C own | - |
| Answer departure check | - | U own | - |
| Create or resolve lost case, read places | - | C R U own | - |
| Name, friend code, sharing switch | - | C R U own | R the name, once a request exists |
| Friend requests and friendships | - | C R D own | C a request to them (by code); D by removing it (both sides go) |
| Position shared with friends | - | C U D own | R only as an accepted friend while sharing is on (BR-11) |
| Shared search and its chat | - | C R D own, with an accepted friend | R, write messages and end: only the friend it was shared with (BR-12) |

Document how each cell is enforced: AppSync owner rules, identity-scoped S3 paths, and the tracker DeviceId derived from `sub`.

**Enforcement of each cell:**

| Operation | Mechanism |
|---|---|
| Sign up, sign in | Cognito user pool (email + password) via Amplify Authenticator. |
| Trip / Item / Check / LostCase CRUD | AppSync `@auth` owner rule (`allow.owner()`) on every model: the owner field is set from the caller's token and filtered on every read, so another user's records are invisible and immutable. |
| Photos | S3 path `fitchecks/{entity_id}/*` granted to the Cognito identity only (`allow.entity('identity')`); objects carry `owner-sub` metadata, which the tagging Lambda checks against `event.identity.sub` before reading. |
| Positions and path | Lambda derives the tracker DeviceId from `event.identity.sub` plus the trip ID; client-supplied user or device IDs are ignored, so a user can only write or read their own device history. |
| Tag fitcheck (once per trip) | Custom mutation allowed for authenticated users only; the Lambda records a per-`sub` ledger object and returns FITCHECK_ALREADY_TAKEN on a second call. |
| Answer check, lost case, places | Owner rule on Check and LostCase; `findPlacesAlong` is authenticated-only and returns public place data. |
| Delete trip | Records and photos through the owner rules above (the app deletes them with the owner's token); `deleteTripData` is authenticated-only and deletes only the history of the DeviceId it derives from `sub` and the caller's own `tagging-ledger/<sub>/` entry. |
| Friends, positions, shared searches, chat | One `social` Lambda behind authenticated-only custom operations, identity only from `event.identity.sub`. A friend's position is returned only on a FRIENDS edge and only while they share (BR-11). A shared search is returned only to its owner or its friend; anyone else gets FORBIDDEN, the same answer as for a search that does not exist (BR-12); creating one needs a FRIENDS edge (NOT_FRIENDS). Friend codes are unique through a conditional put. The Lambda's IAM role has GetItem, Query, PutItem and DeleteItem on this one table only. |

### 3.6 Use cases

| ID | Use case | Actor | Precondition | Outcome |
|---|---|---|---|---|
| UC-01 | Sign in | Visitor | - | Session |
| UC-02 | Start trip with fitcheck | User | Signed in, no ACTIVE trip | Inventory confirmed, ACTIVE trip, tracking on |
| UC-03 | Record position | Location service | Trip ACTIVE | Point drawn, buffered, uploaded |
| UC-04 | Raise departure check | Stay detector | Trip ACTIVE; stayed 10 min or more, then left | One PENDING check and one notification |
| UC-05 | Answer departure check | User | Check PENDING | Check ANSWERED with present and missing items |
| UC-06 | Mark item lost | User | Item in the trip inventory | LostCase, window highlighted |
| UC-07 | Review ranked places | User | LostCase open | Ranked list |
| UC-08 | Contact place | User | Place has a phone number | Dialer opened |
| UC-09 | Resolve lost case | User | LostCase open | FOUND or NOT_FOUND |
| UC-10 | End trip | User | Trip ACTIVE | ENDED, buffer flushed |
| UC-11 | Delete trip | User | Trip ENDED | All data removed |
| UC-12 | Add a friend | User | Signed in, name picked | Request sent; FRIENDS once the other user accepts |
| UC-13 | Share location with friends | User | Name picked, location permission granted | Rounded position visible to accepted friends for up to 24 h |
| UC-14 | Ask a friend to look | User | Lost Mode open; an accepted friend | Shared search with the window, its path and the top places |
| UC-15 | Chat about a shared search | Owner or the friend | Shared search exists | Messages shown to both, oldest first |

#### UC-04 Raise departure check (detailed)
- **Primary actor:** Stay detector (system). **Supporting:** Places service, notification system.
- **Preconditions:** a trip is ACTIVE; tracking is on.
- **Trigger:** a confirmed leave (A6): two consecutive fixes with accuracy ≤ 50 m more than the leave
  distance (default 75 m) from the stay centre, for a stay of at least the dwell time (default 10 min).
- **Main scenario:**
  1. The detector emits a departure event (centre, arrivedAt, departedAt, stay minutes).
  2. The app creates one PENDING departure check with those values.
  3. The app names the place with `findPlacesAlong` (nearest place within 50 m).
  4. The app shows one notification: "You just left <place> after <N> min. Still have everything?"
     with actions **All good** and **Check items**.
- **Extensions:**
  - 3a. Offline or Places fails: the place name falls back to "the place you stayed N min".
  - 4a. Notification permission denied: the check is still created and shown in-app as PENDING with a
    banner (NOTIFICATION_PERMISSION_DENIED); no notification is posted.
  - 1a. Stay shorter than the dwell time, or a single far fix (GPS jitter): no check (BR-9).
- **Postconditions:** exactly one PENDING check for that stay; at most one notification.

#### UC-05 Answer departure check (detailed)
- **Primary actor:** User. **Preconditions:** a PENDING check exists.
- **Main scenario (checklist):**
  1. The user taps the notification (or a pending check on the trip screen).
  2. The app opens the checklist with every trackable inventory item, all pre-marked present.
  3. The user marks missing items and taps Save.
  4. The check becomes ANSWERED (answeredVia APP) with present and missing item IDs; missing items
     become MISSING.
  5. If any item is missing, the app offers Lost Mode for it (FR-5.6).
- **Alternative (All good action):** 1'. The user taps **All good** on the notification. The app records
  the check as ANSWERED with every item present (answeredVia NOTIFICATION_ACTION) without opening
  the app; the notification is dismissed.
- **Extensions:**
  - 1a. The user ignores the notification: the check stays PENDING and can be answered later from the
    trip screen; Lost Mode ignores it (FR-5.5).
  - 1b. Notification permission denied: the PENDING check is answered from the in-app list.
  - 3a. The user answers an already-answered check again: the newer answer wins, the older one is kept
    in the check's history.
  - 4a. Offline: the answer is stored locally and synced later.
- **Postconditions:** the check is ANSWERED; item statuses reflect the answer.

#### UC-06 Mark item lost (detailed)
- *Primary actor:* User. *Preconditions:* the item is in the trip's confirmed inventory.
- *Main scenario:* 1. The user taps "I lost this" on an item (or accepts the Lost Mode offer after marking it missing in a departure check). 2. The app loads the start fitcheck, the answered departure checks and the path (this phone's buffer, server history as fallback). 3. It computes the window (A2). 4. It highlights the segment and shows the time range with the place names of both checks. 5. It saves a LostCase and sets the item to LOST. 6. It requests places along the segment (A5) and ranks them (A4).
- *Extensions:* 2a. No path on the phone and the server unreachable: show NO_PATH_IN_WINDOW and keep the window times. 2b. PENDING checks exist inside the trip: show "Answer 2 pending checks to narrow this down" and recompute after the user answers. 3a. No later missing mark: the window ends now, with a "last confirmed at <place>" note. 6a. Places service fails: PLACES_UNAVAILABLE, keep the map and offer retry.
- *Postconditions:* exactly one open LostCase for the item; the item status is LOST.


### 3.7 Data requirements
Trip, Check, Item and LostCase records (`docs/ARCHITECTURE.md` ER diagram) in DynamoDB through
AppSync, owner-scoped. Path points live in the Amazon Location Tracker (30-day history retention), not
DynamoDB. Photos live in S3 under the identity-scoped prefix. A local sqflite database holds the
position buffer, a cache of the user's trip records and the notification-answer inbox; it is cleared on
sign-out (FR-1.2). Friends, shared positions, shared searches and their messages (F9) live in one
DynamoDB table that only the `social` Lambda reads and writes (rows in `docs/ARCHITECTURE.md`); a shared
position expires after 24 h (DynamoDB TTL); a shared search lasts until a participant ends it, the
friendship is removed or the trip is deleted.
