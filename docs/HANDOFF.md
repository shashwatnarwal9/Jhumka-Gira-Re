# Handoff: steps for the human

Manual steps: things the build could not or must not do on its own. Each item says exactly what to run.

## 1. Push (never done automatically)

```sh
git push origin main --tags
```

(Pushes `main` and the `m<N>-done` tags. CI in `.github/workflows/ci.yml` then runs analyze, format,
tests, coverage gate, tsc, eslint, prettier, vitest and the offline synth.)

## 2. Bootstrap the AWS region once, then deploy the sandbox

`ap-south-1` (and every other region checked) has no `CDKToolkit` stack, so `npx ampx sandbox` cannot
deploy. As an admin of the account, either open the Amplify console when the sandbox prompts, or run:

```sh
npx aws-cdk@latest bootstrap aws://<ACCOUNT_ID>/ap-south-1
npm run sandbox      # = npx ampx sandbox --once --outputs-format dart --outputs-out-dir app/lib
```

This writes `app/lib/amplify_outputs.dart`; the app then uses the real backend instead of the fakes.

## 3. First real tagging call (after the sandbox deploy)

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
