# Jhumka Gira Re

*"My jhumka fell!"* - an Android app that works out where on your trip you lost a small item.

Take one fitcheck photo when you head out. AI picks out the small things you could lose (jhumkas,
rings, watches, glasses, keys, wallet, bag). The app records your path; whenever you leave a place you
stayed at for 10+ minutes it asks "Still have everything?". If something goes missing, Lost Mode shows the
stretch of path between the last check where you still had it and the one where you didn't, ranks the
places along it, and lets you call or WhatsApp them in one tap.

Built for AWS WinterHacks: Flutter (Android) + AWS Amplify Gen 2 (Cognito, AppSync/DynamoDB, S3, Lambda,
Amazon Location Tracker/Places/Maps, Amazon Bedrock Nova Lite).

## Repository

| Path | What |
|---|---|
| `app/` | Flutter app (`lib/{core,domain,application,data,presentation}`) |
| `amplify/` | Amplify Gen 2 backend (auth, data, storage, Lambda functions) |
| `contracts/fixtures/` | Request/response samples shared by Dart and TypeScript tests |
| `docs/` | SRS, architecture, API, tests, traceability, ADRs, diagrams, progress log |

## Quick start

```sh
npm ci && npm run check                  # backend: typecheck, lint, format, tests, offline synth
cd app && flutter pub get && dart run tool/ensure_outputs.dart
flutter test && flutter run --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1
```

Without a deployed backend the app runs on in-memory fakes. To deploy your own sandbox see
`docs/HANDOFF.md`; configuration is in `docs/CONFIG.md`.

Status: milestones M0-M8 are done (`docs/PROGRESS.md`); what was tested and what was not is in
`docs/TEST_REPORT.md`; the 2-minute demo is `docs/DEMO_SCRIPT.md`.
