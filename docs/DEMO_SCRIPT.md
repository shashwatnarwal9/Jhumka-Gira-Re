# Demo script (2 minutes on stage, about 4 minutes of replay)

The demo story from the product brief, run on the working build: fake backend (no AWS needed), replayed GPS trace
`assets/demo_traces/bazaar_walk.json` (walk, 12 min at Cafe X, walk, 15 min at Shop Y, walk; 36 min of
trace). Everything below was seen on the Android 15 emulator in the TC-36 and TC-38 runs
(`docs/TEST_REPORT.md`); the screenshots are in `docs/screenshots/` (kept locally, not in git).

## Setup (before the talk)

```sh
cd app
dart run tool/ensure_outputs.dart     # stub amplify_outputs.dart → fake backend
flutter run --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1
# with a map key: add --dart-define-from-file=../.env.local (docs/CONFIG.md)
```

- Fresh install (or Sign out → no past trips), location and notification permissions allowed.
- Why ×10 and 1 min: replay uses wall-clock time (ADR-0006). At ×10 the 12-minute café stay lasts 72 s
  and the 15-minute shop stay 90 s, both above the 1-minute threshold; at ×20 they would not count. So
  the notification says "after 1 min", not "after 12 min".
- Timeline after tapping the final **Start trip**: Cafe X notification at about 1:40, Shop Y
  notification at about 3:30, end of the trace at about 3:40.
- The camera cannot be scripted: take any photo for the fitcheck and one of keys. The fake tagger
  always returns the demo items below.

## Script

| Time | Do | Say / point at |
|---|---|---|
| 0:00 | Home → **Start trip**; the camera opens: take the fitcheck photo; add a photo of keys | "One photo at the start, plus close-ups of things that matter." |
| 0:10 | **Tag my items** | Items: silver jhumka (left ear), steel analog watch, black sunglasses, house keys with red tag. "Skipped (2)": white t-shirt, blue jeans. "Clothing and the phone are never tracked (BR-10); I confirm the list, the AI only suggests." |
| 0:20 | **Start trip** (third tap) | Map with the live path, "Tracking on" pill and Stop. "Recording only while a trip is on, always visible, Stop is one tap." |
| 0:25 | Talk while the replay walks to the café | Inventory strip with thumbnails; path drawn as fixes arrive. |
| ~1:40 | Notification: "You just left Cafe X after 1 min. Still have everything?" → **All good** | One tap, the app does not open. This check now says every item was with me at Cafe X. (`m4-departure-notification.png`) |
| ~3:30 | Notification for Shop Y → tap it → in the checklist tap **silver jhumka, left ear** → **Save** | Dialog "silver jhumka, left ear is missing" → **Find it**. |
| ~3:35 | Lost Mode | Header "Lost between <time> (left Cafe X, all good) and <time> (left Shop Y, missing)"; the pale rose path with only the café-to-shop part in crimson. "It was with me at the café and gone at the shop, so only this stretch matters." (`m5-lost-mode.png`) |
| ~3:40 | Scroll the places | Ranked with "Estimate": in the M7 and M8 emulator runs Shop Y 53 %, Shoe Mart 29 %, Bangle Stand 10 %, Book Stall 5 %, Chai Corner 2 %, Cafe X 1 % (A4: time nearby weighted by distance from the path). (`m7-lost-mode-estimates.png`) |
| ~3:50 | **Call** on Shop Y | The dialer opens with the number. Nothing is sent or dialled without the tap (BR-7). (`m6-call-dialer.png`) |
| ~4:00 | **Found it**; back to Home; Stop the trip | The past trip row: "<date, time> · N min · 1.1 km · 2 stays" (FR-2.4). |
| optional | Tap the past trip → **Delete trip** → **Delete** | "Delete removes the records, photos, path history and the AI's item names (BR-8)." |

### Friends segment (M9, about 1 minute, local demo world)

Seen on the emulator in the M9 run (`integration_test/friends_test.dart`, `docs/screenshots/m9-*.png`).
Do it before the trip or after **Found it** (Lost Mode stays reachable from the past trip).

| Do | Say / point at |
|---|---|
| Home → **Friends** (people icon, badge "1") → name **Riya** → **Continue** | "Friends see this name. Here is my code, K7Q2MX, to give to friends." |
| Switch on **Share my location with friends** | "Off by default; rounded to about 110 m, at most every 5 minutes, only to friends who accepted." |
| Point at the map | Asha's pin, "Seen 4 min ago" (`m9-friends-map.png`). **Accept** Kabir's request. |
| In Lost Mode → **Ask a friend** (group icon) | The sheet lists Asha first: she is nearest to Shop Y (`m9-ask-a-friend.png`). Tap **Asha**. |
| Type "Can you check Shop Y? Near the counter." → **Send** | About 8-10 s later: "I'm nearby, I'll check Shop Y." Map with the red window and the place pins, the places with Call (`m9-shared-search-chat.png`). |
| **End search** → **End search** | "Ending deletes the copy and the chat for both of us." |

To fit 2 minutes on stage, start the trip about 1:40 before you speak and open with the Cafe X
notification; the fitcheck can be shown on a second, already-started phone or from the screenshots.

## Option: the sample account on the real backend

A release build connected to the deployed sandbox (`--dart-define-from-file=../.env.local` for map tiles)
can sign in as `demo@jhumkagirare.example`; the password is shared with the submission, not stored here.
It holds three seeded trips around New Delhi (Connaught Place with a silver jhumka missing at Janpath
Market, Hauz Khas, Lodhi Garden) for showing past trips and paths without walking a new one
(HANDOFF §11, `scripts/seed_sample.py`).

## If something goes wrong

- No notification: check that notifications are allowed; the pending check also shows as a banner on
  the trip screen with **Answer**.
- The map is blank: no `MAP_API_KEY` means the key-less demo style; the path and pins still draw.
- A real backend (after HANDOFF §2) tags your real photos with NVIDIA's Nemotron 3 Nano Omni and searches real
  places around the trace (Connaught Place, New Delhi), so names and percentages will differ from the
  demo places Cafe X and Shop Y.
