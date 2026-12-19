# Test plan

## Principles
1. **Weight tests toward failures.** At least half of the cases assert that something is refused or
   degrades safely: denied permissions, offline, bad AI output, illegal transitions, another user's data,
   empty or degenerate inputs.
2. **Prove each rule where it lives.** Algorithms in pure unit tests, ownership in Lambda and
   integration tests, UI rules in widget tests.
3. **Deterministic.** Fake `Clock`, fake `LocationSource` with synthetic traces, fixture JSON. No test
   calls real AWS except the optional integration suite.

## Levels

| Level | Tool | Covers | Location |
|---|---|---|---|
| Domain unit | `flutter test` (pure Dart code) | A1-A6, geo math, state machines; ≥ 90 % line coverage | `app/test/domain/` |
| Application | `ProviderContainer` + fakes/mocktail | trip lifecycle, buffer flush and backoff, fitcheck confirm flow, departure check flow with a fake notifier | `app/test/application/` |
| Widget | `flutter_test` | tracking pill and Stop, confirm sheet, Lost Mode list, Call URI, no WhatsApp button, Friends and shared-search screens | `app/test/presentation/` |
| Lambda unit | Vitest + aws-sdk-client-mock | chunking, pagination, sub-derived DeviceId, AI output validation and retry, places dedupe, friends/presence/shared-search rules over an in-memory table | `amplify/functions/*/logic.test.ts` |
| Contract | shared `contracts/fixtures` | Dart parsing and TS output agree, incl. AWSJSON-as-string | `app/test/data/contract_test.dart`, `amplify/functions/*/contract.test.ts` |
| Integration (optional) | `integration_test` on emulator + sandbox | end-to-end replay trip; owner isolation with two users | `app/integration_test/` |
| Static | analyze, format, tsc, eslint, architecture test | style, types, layering | CI + `npm run check` |
| Field (manual) | checklist below | real walk, locked screen, airplane mode, battery | `docs/TEST_REPORT.md` |

## Test cases (minimum set)

| TC | Scenario | Req. | Level | Milestone |
|---|---|---|---|---|
| TC-01 | Start a second trip while one is ACTIVE → TRIP_ALREADY_ACTIVE | FR-2.2, BR-2 | domain + application | M1 |
| TC-02 | Location permission denied → no tracking, rationale shown | FR-3.1 | application + widget | M2 |
| TC-03 | A fix with 80 m accuracy is discarded | FR-3.3 | domain/application | M2 |
| TC-04 | Offline for 40 points, reconnect → all uploaded once, buffer empty | FR-3.4, NFR-5 | application | M2 |
| TC-05 | `pushPositions` with 23 points → batched within the API limit, all accepted | FR-3.4 | Lambda | M2 |
| TC-06 | A client-supplied device or user ID is ignored; DeviceId comes from `identity.sub` | NFR-7, BR-5 | Lambda | M2 |
| TC-07 | Model returns JSON wrapped in prose → parsed correctly | FR-4.2 | Lambda | M3 |
| TC-08 | Model returns an invalid schema twice → TAGGING_INVALID_OUTPUT, manual entry offered | FR-4.4 | Lambda + application | M3 |
| TC-09 | Second fitcheck on the same trip → FITCHECK_ALREADY_TAKEN; a 6th item photo → TOO_MANY_PHOTOS | FR-4.1, FR-4.5, BR-3 | domain + Lambda | M3 |
| TC-10 | Lost window: present at start, "All good" leaving Café X, missing leaving Shop Y → window from Café X departure to Shop Y departure | FR-6.1, BR-6 | domain | M5 |
| TC-11 | No later missing mark → window ends now | FR-6.1 | domain | M5 |
| TC-12 | PENDING checks are ignored; answering one recomputes the window | FR-5.5, BR-6 | domain + application | M5 |
| TC-13 | Synthetic trace with stops of 12 and 25 min → two stops detected | A3 | domain | M5 |
| TC-14 | Scoring ranks the 25-min café above a shop only walked past | FR-8.1 | domain | M7 |
| TC-15 | Duplicate places from overlapping samples are deduped | FR-7.1 | Lambda + domain | M4, M6 |
| TC-16 | Call link keeps the digits (and a leading `+`); no phone → no Call button; no WhatsApp button (FR-7.3 withdrawn) | FR-7.2, FR-7.3 | domain + widget | M6, revised M9 |
| TC-17 | Stay rules: 9-min stay → no check; 12-min stay then leave → exactly one check and one notification; 40 m jitter → no leave; one fix beyond 75 m → no leave, two consecutive → leave | FR-5.1, FR-5.2, BR-9 | domain + application | M4 |
| TC-18 | Illegal transitions (ENDED → ACTIVE, FOUND → MISSING) throw | §5.6 | domain | M1, M5 |
| TC-19 | Delete trip removes photos, records and tracker history (mocked); ACTIVE refused; offline or a failed step deletes nothing more and keeps the trip | FR-2.5, BR-8 | Lambda + application + data | M8 |
| TC-20 | User B cannot read user A's trip (integration). Offline part (M8): the generated schema makes every model owner-only, `owner` read/delete only, custom operations signed-in only | BR-5 | integration; offline part: Vitest over the schema | M8 |
| TC-21 | Architecture test fails on a forbidden import | NFR-8 | static | M0 |
| TC-22 | Model output with t-shirt, jeans, sneakers, phone, AirPods, silver jhumka and keys → only the jhumka and keys kept; the rest in `skipped` | FR-4.3, BR-10 | Lambda | M3 |
| TC-23 | The same watch appears in the fitcheck and in an item photo → one item with two source photos | FR-4.2 | domain + Lambda | M3 |
| TC-24 | The "All good" notification action records an ANSWERED check with every item present, without opening the app | FR-5.3 | application | M4 |
| TC-25 | Notification permission denied → the check is still created and shown in-app as PENDING | FR-5.5 | application | M4 |
| TC-26 | Marking an item missing in the checklist sets it to MISSING and offers Lost Mode | FR-5.4, FR-5.6 | application + widget | M4 |

### Additional test cases (added during development)

| TC | Scenario | Req. | Level | Milestone |
|---|---|---|---|---|
| TC-27 | Sign-out syncs, then clears locally cached trip data; with unsynced changes it refuses until confirmed | FR-1.2 | application | M1 |
| TC-28 | Start trip creates an ACTIVE trip stamped with the clock time | FR-2.1 | application | M1 |
| TC-29 | Replayed trip on an Android emulator: tracking on, >10 fixes drawn on the map, the 80 m fix discarded, Stop returns home | FR-3.5, FR-3.3, NFR-1 | integration (device) | M2 |
| TC-30 | GPS trip on an Android emulator with injected `geo fix` points: geolocator foreground service (type location) runs, fixes reach the path | FR-3.2, NFR-6 | integration (device) | M2 |
| TC-31 | End trip stops tracking, force-flushes the buffer and stores the path distance | FR-2.3 | application | M2 |
| TC-33 | Confirm screen: items listed, "Skipped" collapsed until opened, remove an item, add one by hand, Start disabled when empty | FR-4.3, FR-4.4, BR-4 | widget | M3 |
| TC-34 | An item shows its source photo as a thumbnail; a manual item shows a placeholder | FR-4.6 | widget | M3 |
| TC-36 | Emulator: replayed demo trip with DWELL_MINUTES=1 raises a named PENDING departure check and posts the notification; "All good" answers it via the notification action | FR-5.1-5.3 | integration (device) | M4 |
| TC-37 | A6 on the shipped demo trace (replay speeds 1 and 10) names the stays Cafe X and Shop Y | FR-5.1, FR-5.2 | domain | M4 |
| TC-38 | Emulator: replayed demo trip; Cafe X answered All good and Shop Y with the jhumka missing in the app; Lost Mode opens with the Cafe X → Shop Y window, a saved open LostCase and the item LOST; (M6) the demo places along the window are listed and a real Call opens the dialer; Found it resolves it; (M7) A4 estimates shown; (M8) Stop, the past trip row, Delete trip removes the records, points and photo files | FR-6.1-6.3, FR-5.6, FR-7.1, FR-7.2, FR-8.1, FR-2.4, FR-2.5, NFR-3 | integration (device) | M5-M8 |
| TC-35 | AppSync error types: timeouts/throttling/internal failures are retryable (NETWORK_OFFLINE), never treated as a malformed request that drops data | FR-3.4, NFR-5 | data | M3 |
| TC-32 | Upload robustness: leftover points flushed at app start; a whole-call VALIDATION_ERROR batch leaves the queue (kept locally) instead of blocking later uploads | FR-3.4, NFR-5 | application | M2 |
| TC-39 | A past trip row shows time, length, distance and number of stays ("· 42 min · 1.2 km · 2 stays") | FR-2.4 | widget | M8 |
| TC-40 | Delete trip asks first; Cancel keeps the trip; Delete removes it with "Trip deleted"; offline the trip stays and the user is told to retry; an ACTIVE trip's sheet has no Delete | FR-2.5, NFR-6 | widget | M8 |
| TC-41 | Picking a name gives a 6-character friend code (rename keeps it, a taken code is skipped); codes match in any case and spacing; an unknown code (FRIEND_CODE_UNKNOWN), one's own code, a malformed code and adding before picking a name are refused | FR-9.1, FR-9.2 | Lambda + domain + application + widget | M9 |
| TC-42 | A request is REQUESTED for the sender and INCOMING for the receiver; accepting makes both FRIENDS (the sender cannot accept their own); adding someone who already asked accepts; removing deletes both sides and only the searches between the two | FR-9.2 | Lambda + application + widget | M9 |
| TC-43 | A position is refused while sharing is off, stored rounded to 3 decimals with a 24 h expiry, shown to accepted friends only, deleted when sharing goes off; the app sends at most one per 5 min, never without permission, never while off | FR-9.3, FR-9.4, BR-11 | Lambda + domain + application + widget | M9 |
| TC-44 | Friends map and ordering: only accepted friends with a position under 24 h old are pins; the ask list puts friends with a fresh position nearest the likeliest place first, then the rest by name | FR-9.4, FR-9.5 | domain + widget + contract | M9 |
| TC-45 | A shared search: created only with an accepted friend (NOT_FRIENDS), listed for both, readable only by its two participants (anyone else gets FORBIDDEN, as for a missing one); the snapshot keeps only known fields, at most 300 path points and 5 places; the app's snapshot is the one the Lambda accepts | FR-9.5, BR-12 | Lambda + domain + contract | M9 |
| TC-46 | Chat: messages oldest first with names; 1 to 500 characters; the last 200; a failed send changes nothing; either participant ends the search (share, messages and both list rows go) | FR-9.6 | Lambda + application + contract | M9 |
| TC-47 | Friends screen: a name first, then the code; pins; requests accepted; the sharing switch; a malformed or unknown code; offline Retry; Home's Friends button shows the number of waiting requests | FR-9.1-9.4 | widget | M9 |
| TC-48 | Ask a friend from Lost Mode: the sheet lists friends nearest first; the friend gets the map and the places; chat works and a failed send keeps the text; ending closes it for both; emulator run in local mode from the Friends screen through Lost Mode to the chat and End search | FR-9.5, FR-9.6 | application + widget + integration (device) | M9 |

Test names carry the TC ID (e.g. `test('TC-03 discards a fix with 80 m accuracy', ...)`).

## Field test checklist (manual, real device)
- [ ] Real walk of 30+ min with two stays of 10+ min: two departure notifications, correct place names.
- [ ] Screen locked for 10+ min during a stay, then leave: notification arrives within 60 s (NFR-2).
- [ ] Airplane mode for 5 min while walking, then reconnect: no gaps or duplicates in the path (NFR-5).
- [ ] Battery % at start and after 60 min of tracking (NFR-4).
- [ ] "All good" from the lock screen records the answer without opening the app (FR-5.3).
- [ ] Deny notification permission: checks appear in-app (FR-5.5).
- [ ] Force-stop during a trip, reopen: tracking resumes, buffered points upload.

## Environment
Flutter 3.32.6 / Dart 3.8.1, Node 22+ (local 24.11.1), Windows 11 dev machine, Android emulator
(API 35/36 x86_64 image) when available. Commands: `README.md` → Commands.
