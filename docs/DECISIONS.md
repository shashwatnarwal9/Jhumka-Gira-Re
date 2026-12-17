# Decision log

Small decisions, newest last. Big ones are promoted to ADRs (`docs/adr/`).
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
   set as PROMPT asks; doc comments on every public member are noise in an app.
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
    admin-level IAM roles, a staging bucket and an ECR repo (outside PROMPT's resource list, rule 8), and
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
