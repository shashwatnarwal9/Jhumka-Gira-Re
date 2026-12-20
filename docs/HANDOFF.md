# Handoff: manual steps

Manual steps: things the build could not or must not do on its own. Each item says exactly what to run.

## 1. Push (never done automatically)

Local history was rewritten on 2026-12-19, so this push replaces `main` on GitHub:

```sh
git push --force origin main
git push origin --tags
```

(The second command publishes the `m<N>-done` tags. CI in `.github/workflows/ci.yml` then runs analyze, format,
tests, coverage gate, tsc, eslint, prettier, vitest and the offline synth.)

## 2. Bootstrap the AWS region once, then deploy the sandbox

**Done on 2026-12-19** (bootstrap and first deploy; TEST_REPORT "Sandbox deployment"). Run
`npm run sandbox` again after backend changes (last redeploy 2026-12-20, M12 record id fix);
`npx ampx sandbox delete` removes it all.

On a new account or region, bootstrap once as an admin, then deploy:

```sh
npx aws-cdk@latest bootstrap aws://<ACCOUNT_ID>/ap-south-1
npm run sandbox      # = npx ampx sandbox --once --outputs-format dart --outputs-out-dir app/lib
```

This writes `app/lib/amplify_outputs.dart`; the app then uses the real backend instead of the fakes.
Since M9 the deploy also creates the `social` Lambda and its DynamoDB table (friends, shared searches,
chat; on demand, so it costs nothing while idle). With the real backend the demo friends (Asha, Kabir)
are gone: two accounts on two phones add each other by friend code (§10).

## 3. First real tagging call (after the sandbox deploy)

Tagging now uses NVIDIA's hosted Nemotron 3 Nano Omni (DECISIONS #117). **Done on 2026-12-20:** the key
is stored as the sandbox secret and the sandbox was redeployed from `main`; the tagging Lambda runs with
`TAGGING_PROVIDER=nvidia`. Nothing else is needed once NVIDIA's API answers again (it returned 503
"content safety screening is temporarily unavailable" all morning). On a new sandbox, store the key
first (the deploy fails without it):

```sh
npx ampx sandbox secret set NVIDIA_API_KEY   # paste the nvapi-... key at the prompt
npm run sandbox
```

The key is also in `.env.local` (git-ignored) for local checks. It was pasted into a chat session on
2026-12-20; rotate it at build.nvidia.com if that matters. The free endpoint is a trial service under
NVIDIA's API Trial Terms. To go back to Bedrock, set `TAGGING_PROVIDER` to `bedrock` in
`amplify/backend.ts` once the quota below is raised.

The Bedrock notes below apply only to that fallback.

- **Blocker found on 2026-12-19: the account's Bedrock quotas are 0** in ap-south-1 (Nova Lite tokens
  per day, tokens per minute and requests per minute; every other model too), so every tagging call
  fails with ThrottlingException. In the console: Service Quotas → Amazon Bedrock → "Cross-region model
  inference tokens per minute for Amazon Nova Lite" → Request increase; the non-adjustable ones
  (requests per minute, tokens per day) need an AWS Support case ("Service limit increase", Bedrock,
  ap-south-1, Nova Lite). Until then the app falls back to adding items by hand (FR-4.4).

- Amazon models on Bedrock may need **model access** enabled once in the Bedrock console
  (ap-south-1, Amazon Nova Lite) before the first call.
- The tagging request uses `temperature: 0` (spec). Converse documents 0 as the minimum, but Nova's
  native schema says "> 0". If the first fitcheck returns TAGGING_FAILED and the CloudWatch log shows
  `awsError: ValidationException`, change `temperature: 0` to `temperature: 0.00001` in
  `amplify/functions/tag-fitcheck/logic.ts` and redeploy.
- The foundation-model grant is conditioned on `bedrock:InferenceProfileArn` (ADR-0010). If calls fail
  with `AccessDeniedException`, check that condition first.

## 4. Map key

Create `.env.local` in the repo root (git-ignored):

```
MAP_API_KEY=<Amazon Location API key restricted to geo-maps:GetTile and geo-maps:GetStaticMap>
AWS_REGION=ap-south-1
```

Then run the app with `--dart-define-from-file=../.env.local` (see `docs/CONFIG.md`).

## 5. Android SDK licenses

`flutter doctor` reports some Android licenses not accepted. Run `flutter doctor --android-licenses`
and review them yourself. (The debug build works without it today.)

## 6. Emulator created for testing

A dedicated AVD `jgr_api35` (Android 15) lives in `D:\android-avd\jgr_api35.avd`. Your existing AVDs
were not touched. Remove it when done: `avdmanager delete avd -n jgr_api35`.

## 7. Field test on a physical phone

Run the checklist in `docs/TEST_PLAN.md` (real walk, locked screen, airplane mode, battery over 60 min)
and confirm the tracking notice appears in the notification shade (the emulator did not draw it).

## 8. Google Play target SDK

Google Play requires targetSdk 36 for new uploads since 2026-08-31. The app targets 35 (Flutter 3.32.6
default, fine for sideloading the hackathon APK). For Play: upgrade Flutter, install `platforms;android-36`,
then raise `compileSdk`/`targetSdk` and the plugin pins (ADR-0008).

## 9. Before you submit the report

- The report outline (`docs/REPORT_OUTLINE.md`, kept locally, not in git) chapter 2 cites five sources (Apple Find My, Samsung SmartTag2, Tile/Life360,
  Google Maps Timeline, Delhi Police Lost Report). They were found by web search; the build did not open
  the pages. Open each link and check the sentence that cites it before you use it.
- Screenshots that were not captured (only the emulator was available): the fitcheck capture and the
  confirm screen with "Skipped (2)", the departure checklist, the settings screen, and any screen on a
  physical phone. `docs/DEMO_SCRIPT.md` walks through all of them.

## 10. Checks to run once the sandbox is deployed (§2)

These are the "Not executed" rows of `docs/TEST_REPORT.md` that only need the deployed backend.

- **TC-20, two users:** sign up users A and B. A starts and ends a trip. Signed in as B, `listTrips`
  must not return A's trip and `getTrip(id: "<A's trip id>")` must return null or an Unauthorized
  error, never A's data; `getTripPath(tripId:
  "<A's trip id>")` must return no points (B's DeviceId is derived from B's `sub`).
- **Trip deletion (FR-2.5):** delete an ended trip in the app, then check that its Trip, Item, Check and
  LostCase rows are gone from the DynamoDB tables; its `fitchecks/<identityId>/<tripId>/` objects are
  gone from the photo bucket; `tagging-ledger/<sub>/<tripId>.json` reads `{"status":"deleted"}`; and
  `aws location get-device-position-history --tracker-name <tracker> --device-id <sub>_<tripId>
  --start-time-inclusive <trip start> --end-time-exclusive <now>` returns no positions.
- **Real services:** the first tagging call (§3), the place search and its latency (NFR-3), and sign-in
  with session persistence (FR-1.1, FR-1.2).
- **Friends with two users (F9):** A and B each pick a name on the Friends screen; A types B's code,
  B accepts. With B's sharing on, A sees B's pin within a minute of B opening the app; with it off, A
  sees "Not sharing their location". A marks an item lost and asks B; B opens the app, sees the search
  under "Searches" with the map and places, and they exchange messages (each appears within about 5 s
  while the screen is open). A third account C must never see the search: `getShare(shareId:
  "<id>")` as C returns FORBIDDEN. End the search, then check that its `SHARE#<id>` rows are gone from
  the social table.

## 11. Sample account (M12)

- Sign in with `demo@jhumkagirare.example`; the password was given to the owner in the session and is
  not stored here (reset it with `aws cognito-idp admin-set-user-password --permanent`).
- Three ended trips (Connaught Place shopping with a missing jhumka, Hauz Khas dinner, Lodhi Garden
  walk). Their paths stay in the tracker for 30 days; to re-seed:
  `pip install pycognito requests` then
  `python scripts/seed_sample.py app/lib/amplify_outputs.dart demo@jhumkagirare.example <password>`.
- The sandbox must include the M12 schema fix (models declare `id`): deploying from a branch without
  it brings back "Unauthorized on [id]" for every record the app creates.

## 12. GitHub social preview (M13)

GitHub sets the image shown when the repository link is shared only in the web settings (there is no
API for it): repository **Settings → General → Social preview → Edit → Upload an image**, and pick
`docs/readme/social-preview.png` (1280×640). The README logo needs nothing: it shows after the push.
