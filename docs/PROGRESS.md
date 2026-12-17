# Progress log

> Read this first when resuming. Updated after every commit.

## Current state

- **Current milestone:** M0 Foundation (branch `m0-foundation`)
- **Next:** finish M0 scaffolding, docs skeleton, checks, merge, tag `m0-done`, then M1.
- **Blockers:** none hard; see "Environment" for the fallbacks in use.

## Environment check (2026-12-18)

| Check | Result | Consequence |
|---|---|---|
| `flutter doctor` | Flutter 3.32.6 stable (Dart 3.8.1) at `D:\flutter\flutter` (not on PATH; added per command). Android SDK 35, build-tools 34/35/36, NDK 26/27, JDK 21 (Android Studio JBR). `!` some Android SDK licenses not accepted. | Builds use this SDK. Licenses are not accepted on the user's behalf (legal agreement); if a build needs them it is logged in HANDOFF. |
| `node -v` | v24.11.1 (npm 11.6.2) | OK (Lambda runtime is Node 22, set in `defineFunction`). |
| `aws sts get-caller-identity` | Works (IAM user, default region `ap-south-1`). | Sandbox deploy is attempted in `ap-south-1`. |
| Bedrock Nova Lite in ap-south-1 | `amazon.nova-lite-v1:0` is INFERENCE_PROFILE-only here; profile `apac.amazon.nova-lite-v1:0` is ACTIVE. | `BEDROCK_MODEL_ID=apac.amazon.nova-lite-v1:0`. |
| `.env.local` | **Missing** (no `MAP_API_KEY`). | Map falls back to a key-less style; real Amazon Location style URL is built when the key is present. Logged in HANDOFF. |
| Android devices | None connected; no AVD exists. System images android-35/36 x86_64 installed; WHPX acceleration usable. | An AVD may be created on D: for emulator runs; otherwise device tests are "Not executed". |
| Disk | C: 37 GB free, D: 175 GB, E: 49 GB. | Emulator image goes on D:. |

## Milestones

| M | Status | Tag |
|---|---|---|
| M0 Foundation | In progress | |
| M1 Auth and trips | Planned | |
| M2 Live tracking | Planned | |
| M3 Fitcheck and tagging | Planned | |
| M4 Departure checks | Planned | |
| M5 Lost Mode | Planned | |
| M6 Places and contact | Planned | |
| M7 Loss probability | Planned | |
| M8 Hardening and evidence | Planned | |

## Milestone entries

(appended at the end of each milestone)
