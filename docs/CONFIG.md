# Configuration

## App `--dart-define` values (`app/lib/core/config.dart`)

| Name | Default | Meaning |
|---|---|---|
| `MAP_API_KEY` | (empty) | Amazon Location Maps API key. Empty → the key-less MapLibre demo style is used. Never logged. |
| `AWS_REGION` | `ap-south-1` | Region of the map style URL. |
| `MAP_STYLE` | `Standard` | Amazon Location Maps v2 style (`Standard`, `Monochrome`, `Hybrid`, `Satellite`). |
| `LOCATION_SOURCE` | `gps` | `gps` (geolocator) or `replay` (recorded trace, FR-3.5). |
| `REPLAY_TRACE` | `assets/demo_traces/bazaar_walk.json` | Trace asset for replay mode. |
| `REPLAY_SPEED` | `1` | Delays between replayed points are divided by this. |
| `DWELL_MINUTES` | `10` | Default stay threshold (FR-5.8 setting); 1 for demos. |
| `LEAVE_DISTANCE_M` | `75` | Default leave distance (FR-5.8 setting). |
| `MAX_ITEM_PHOTOS` | `5` | Item photos allowed per fitcheck. |
| `BACKEND` | `auto` | `auto` (Amplify if `amplify_outputs.dart` has a config, else fakes), `amplify`, `fake`. |
| `DEV_OVERLAY` | `false` | Shows the debug overlay (buffer size, last fix accuracy, detector state). |

Map style URL with a key:
`https://maps.geo.<AWS_REGION>.amazonaws.com/v2/styles/<MAP_STYLE>/descriptor?key=<MAP_API_KEY>`
(verified 2026-12-18: the descriptor endpoint answers in ap-south-1).

Running with the values from `.env.local` (never commit that file, never echo the key):

```sh
cd app
flutter run --dart-define-from-file=../.env.local --dart-define=LOCATION_SOURCE=replay \
  --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1
```

`--dart-define-from-file` reads `KEY=VALUE` lines, so `.env.local` with `MAP_API_KEY=...` and
`AWS_REGION=...` works as is.

## Lambda environment (set in `amplify/backend.ts`)

| Name | Function | Value |
|---|---|---|
| `TAGGING_PROVIDER` | tag-fitcheck | `nvidia` (default) or `bedrock` |
| `NVIDIA_MODEL_ID` | tag-fitcheck | `nvidia/nemotron-3-nano-omni-30b-a3b-reasoning` |
| `NVIDIA_API_KEY` | tag-fitcheck | Amplify secret (`npx ampx sandbox secret set NVIDIA_API_KEY`); never in git, never logged |
| `BEDROCK_MODEL_ID` | tag-fitcheck | `apac.amazon.nova-lite-v1:0` (ap-south-1 inference profile) |
| `PHOTO_BUCKET` | tag-fitcheck, geo | Storage bucket name |
| `MAX_ITEMS` | tag-fitcheck | `25` |
| `MAX_TAGGINGS_PER_DAY` | tag-fitcheck | `20` (per user, rolling 24 h; cost guard, NFR-11) |
| `TRACKER_NAME` | geo | Name of the CDK-created tracker |
| `PLACES_RADIUS_M` | geo | `80` (A5) |
| `LOG_LEVEL` | both | `info` |

## Amplify outputs for Dart

```sh
npm run sandbox
# = npx ampx sandbox --once --outputs-format dart --outputs-out-dir app/lib
```

Writes `app/lib/amplify_outputs.dart` (`const amplifyConfig = r'''{...}''';`). The file is git-ignored.
Without a sandbox, `dart run tool/ensure_outputs.dart` writes a stub with an empty config and the app
runs on the in-memory fakes.

## Android manifest (`app/android/app/src/main/AndroidManifest.xml`)

- `INTERNET` (the Flutter template only adds it to debug/profile manifests).
- `ACCESS_FINE_LOCATION` + `ACCESS_COARSE_LOCATION` (requested together, at "Start trip").
- `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_LOCATION` (Android 14+); geolocator declares its service
  with `foregroundServiceType="location"`.
- `POST_NOTIFICATIONS` (Android 13+), requested after location.
- No `ACCESS_BACKGROUND_LOCATION`: the foreground service is started from a visible screen, which keeps
  location access when the screen is off.
- `com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver` receiver for notification actions.
- `minSdk = 26`; core library desugaring enabled (flutter_local_notifications).

Runtime permission order: location (fine + coarse, with the rationale screen first) → notifications →
check device location services → start the foreground service while the screen is visible.
