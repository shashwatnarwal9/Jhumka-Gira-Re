# Limitations

Final list (M8, friends added in M9). Each item says where it comes from and, where there is one, the way out.

## Not verified in this build
- **Backend checked only in part.** The sandbox has been deployed in ap-south-1 since 2026-12-19
  (redeployed 2026-12-20). Checked directly against it: sign-in, record creates and reads, ownership
  refusal and path storage (M12, TEST_REPORT). Not yet run end to end from the app: S3 uploads, Amazon
  Location search, trip deletion and friends; these are covered by Vitest with mocked AWS clients.
  Bedrock tagging is blocked by the account's daily token quota (HANDOFF §3), so items are added by hand.
- **No physical phone and no field test.** Battery drain over 60 min (NFR-4), the departure notification
  with the screen locked (NFR-2), airplane-mode gaps (NFR-5) and app-kill recovery were not measured.
  The emulator listed the tracking notice as active but did not draw it in the shade.
- **One emulator image only** (API 35). minSdk is 26 (Android 8.0), but no older Android was run
  (NFR-10).
- **No user study.** Tap counts (NFR-9) come from widget tests.

## Platform and product
- Android only (ADR-0001). targetSdk 35 is fine for sideloading; Google Play now needs 36 (HANDOFF §8).
- Tracking runs in a foreground service while a trip is ACTIVE. If Android or the user kills the app, no
  fixes are recorded until it is reopened, and a stay in that gap raises no check.
- On Android 13+ a user can refuse notifications: tracking still runs with the in-app "Tracking on" pill
  and the status-bar location icon, and checks appear in the app instead (BR-1, revised).
- Email and password sign-in only (Cognito); no social sign-in, no account deletion screen.

## Location and detection
- GPS in dense markets is often 20-50 m off. The 40 m stay radius and the two-fix 75 m leave rule absorb
  most jitter, but a very noisy stream can split or merge stays.
- With the 10 m distance filter a still phone sends no fixes. The detectors count that silence as dwell
  (up to 30 min in A4), so a trace that goes silent can make its last point a strong candidate
  (DECISIONS #78).
- Replay demos compress time (ADR-0006): at ×10 a 12-minute stay lasts about 72 s and no A3 stop of
  3 min appears in the demo (DECISIONS #65).
- The tracker keeps 30 days of history (ADR-0003). Lost Mode uses the phone's own path first and the
  server copy only as a fallback, so an old trip on a new phone may have no path.

## AI tagging
- One AI call per trip (BR-3) on NVIDIA's hosted Nemotron 3 Nano Omni (Bedrock Nova Lite as a fallback); it can miss items or name them loosely, which is why
  the user confirms the list (BR-4) and can add items by hand.
- With NVIDIA the photos leave AWS: the Lambda sends them to NVIDIA's API, a free trial service whose
  data-retention terms are not published on the model page. Upgrade path: a self-hosted NIM or
  Bedrock once its quota is raised (DECISIONS #117). Only JPEG and PNG photos are accepted there.
- Only the allowed categories are tracked (BR-10); clothing, footwear, phones and self-tracked devices
  are skipped on purpose.
- At most 20 taggings per user per day. The ledger listing sees the first 1000 entries of a user, and a
  Lambda killed mid-call leaves that trip on manual entry (ADR-0010, `ponytail:` notes).

## Places and the estimate
- Place data comes from Amazon Location (Places v2). Small stalls may be missing or have no phone
  number; a stop with no place within 60 m is listed as "Unlisted place where you stopped" with no
  contact buttons.
- The A4 percentage is a heuristic share of time-near-place weighted by e^(−d/40 m), labelled
  "estimate". It is not a calibrated probability and was not validated on real losses.

## Data and sync
- Records are offline-first: changes queue on the phone and sync later. A record changed on two phones
  at once keeps the last write at the server; a phone never overwrites its own unsynced change with the
  server copy (ADR-0009).
- Deleting a trip needs a connection (no queued deletions). Offline the trip stays listed and the user
  retries. A record of another trip that can never sync blocks deletion until it is fixed (DECISIONS
  #85, #91).
- A deleted trip's ledger entry stays, without item names, so the daily tagging cap still counts it
  (DECISIONS #81).

## Friends, shared searches and chat (M9)
- **No push notifications.** A friend sees a new request, search or message only when they open the
  app; the open chat polls every 5 s (ADR-0011). Upgrade path: AppSync subscriptions or FCM.
- **Presence is coarse and can be old.** Positions are rounded to about 110 m and sent at most every
  5 min, only while the app is open or a trip records; a friend may see "Seen 3 h ago". Nothing is
  shown after 24 h.
- **Names are copied when a request or search is made**; renaming later does not update them.
- **No blocking or reporting** of users, and a chat keeps only its last 200 messages.
- **Two real users were not tried.** The social Lambda is verified with Vitest and an in-memory table;
  the app ran on the emulator against the local demo world (Asha and Kabir), not two phones on AWS.
- The WhatsApp button for places was removed (FR-7.3 withdrawn); places are called with Call only.

## Cost
- Usage is sized for the free tier or hackathon credits (NFR-11); actual AWS cost was not measured.
  Places search is billed at the "Storage" rate because place names are stored in checks and lost
  cases.
