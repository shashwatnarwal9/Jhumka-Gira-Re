<div align="center">

<img src="docs/readme/logo.png" alt="Jhumka Gira Re logo: a smiling woman in golden jhumkas and a pink saree" width="160">

# Jhumka Gira Re

**Lost a jhumka on the way home? Find out exactly where it fell.**

One fitcheck photo when you head out. The app remembers your walk, checks in each time you leave a
place, and if something goes missing it shows you where on the path it was lost and who to call.

![Platform](https://img.shields.io/badge/platform-Android-3DDC84?logo=android&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-3.32-02569B?logo=flutter&logoColor=white)
![AWS Amplify Gen 2](https://img.shields.io/badge/AWS-Amplify%20Gen%202-FF9900?logo=awsamplify&logoColor=white)
![TypeScript](https://img.shields.io/badge/backend-TypeScript-3178C6?logo=typescript&logoColor=white)
![Tests](https://img.shields.io/badge/tests-703%20passing-15803D)
![Coverage](https://img.shields.io/badge/domain%20coverage-97.5%25-15803D)

*Built for AWS WinterHacks.*

**[🌐 Website and APK download](https://main.dwieicd8y5ore.amplifyapp.com)** · **[✨ Try it in your browser](https://main.dwieicd8y5ore.amplifyapp.com/demo/)** · **[▶️ Demo video](https://youtu.be/3qwhkATu34k)** · **[📄 Project report (PDF)](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-WinterHacks_Project-Report.pdf)** · **[🏗️ System architecture (PDF)](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-System-Architecture.pdf)** · **[📊 Presentation (PPT)](https://view.officeapps.live.com/op/view.aspx?src=https%3A%2F%2Fraw.githubusercontent.com%2Fshashwatnarwal9%2FJhumka-Gira-Re%2Fmain%2FAWS-WinterHacks_Presentation.pptx)**

</div>

---

## See it, try it

<div align="center">

[![Play the Jhumka Gira Re demo video](docs/readme/demo-poster.jpg)](https://youtu.be/3qwhkATu34k)

<sub>3 min 15 s, with sound. Click to play on YouTube.</sub>

</div>

| | |
|---|---|
| ✨ **[Try it in your browser](https://main.dwieicd8y5ore.amplifyapp.com/demo/)** | The whole journey in about two minutes, nothing to install: add a photo of your outfit, start a trip, answer *"Still have everything?"*, lose a jhumka and find it in Lost Mode. Your photo stays in your browser. |
| 📱 **[Get the Android app](https://main.dwieicd8y5ore.amplifyapp.com)** | Download the APK from the project website and install it (Android 8.0 or newer). |
| ▶️ **[Watch the video](https://youtu.be/3qwhkATu34k)** | The app and its AWS backend, 3 min 15 s with sound. |

## Sound familiar?

> You get home, take off your earrings, and there is only one.
>
> Was it the café? The shop where you tried on three dupattas? The auto? The crowd near the metro gate?
> You retrace the whole day in your head, call two places at random, and finally give up on it,
> along with the story of the person who gave it to you.

It isn't only jhumkas. A **nose pin** at a sangeet. **Reading glasses** on a park bench. **Car keys** after dinner
in Hauz Khas. A **watch** taken off to wash your hands. Small things get lost **on the move**, and the hard part
is never "what" but "**where, and when did I last have it?**"

The app is named after the old Bollywood song in which a jhumka falls somewhere in Bareilly's bazaar and
nobody knows where. This time, you find out.

## A Saturday in Connaught Place

Meet **Riya**. She's heading to Connaught Place with her grandmother's silver jhumkas on.

**Before she leaves**, she opens the app and takes one mirror selfie. The AI looks at it and lists what she
could lose: *silver jhumka, steel watch, black sunglasses, house keys*. It skips
the clothes and the phone. She taps **Start trip** and goes.

**25 minutes at Wenger's** for pastries. As she walks out, her phone buzzes: *"Still have everything?"*
She glances at the list and taps **All good** right in the notification. She never has to open the app.

**30 minutes bargaining at Janpath Market.** Leaving, the phone asks again. She touches her ears. **One jhumka is
gone.** She ticks it as missing.

**Lost Mode opens.** The app knows she still had it leaving Wenger's and didn't leaving Janpath, so it lost it on
the walk between the two, and most likely at the stall where she stood the longest. It shows that stretch in red
on the map and ranks the shops along it, each with a **Call** button.

She calls the top one. Her friend **Asha**, who is two lanes away, gets the search on her phone through
**Ask a friend**, walks over and checks the counter while they chat in the app.

```mermaid
journey
    title Riya's Saturday in Connaught Place
    section Leaving home
      One fitcheck photo, 4 items listed: 5: Riya
    section Wenger's, 25 min
      Still have everything, All good: 5: Riya
    section Janpath Market, 30 min
      Bargaining at the stalls: 4: Riya
      Leaving, one jhumka is missing: 1: Riya
    section Lost Mode
      Lost between Wenger's and Janpath: 3: Riya
      Calls the top-ranked stall: 4: Riya
      Asha checks the counter nearby: 4: Riya, Asha
```

*Riya is made up, but her Saturday isn't: it is the **sample account** on the live backend (three seeded trips
around New Delhi, with the jhumka missing at Janpath Market) and the replayed walk in the demo.*

## User stories

| As a… | I want to… | So that… | Feature |
|---|---|---|---|
| person heading out | list what I'm wearing with one photo | I don't type a checklist every time | 📸 AI fitcheck |
| person on the move | be asked only when I leave a place I stayed at | I'm reminded at the right moment, not every five minutes | ⏰ Departure checks |
| busy person | answer from the notification | checking costs one tap | ⏰ *All good* action |
| person who just lost something | see where on my path it fell | I search one stretch, not the whole day | 🔎 Lost Mode |
| person who wants it back | see which places to call, best first | the first call is the one most likely to help | 🔎 Ranked places + Call |
| friend nearby | get the search and chat with the owner | I can look on the spot | 👯 Ask a friend |
| privacy-minded user | see and stop tracking at any time, delete a trip | my location is mine | 🔒 Tracking pill, Stop, delete |

## The idea, in three steps

| 1. Fitcheck | 2. Walk | 3. Find |
|---|---|---|
| Take one photo of your outfit. AI lists the small things you could lose and skips clothes and your phone. | The app records your path. When you leave a place where you stayed 10+ minutes it asks **"Still have everything?"** One tap answers. | If something is missing, **Lost Mode** narrows it to the stretch of path between "still had it" and "gone", ranks the places along it, and lets you call them or ask a nearby friend to look. |

<p align="center">
  <img src="docs/readme/stitch-screens.png" alt="Four screen designs in rose and coral: Home with the Active Trip and Lost Mode cards, Fitcheck with the detected items, the active trip map asking Still have everything, and Lost Mode with ranked places to call" width="100%"><br>
  <sub>Screen designs made in Google Stitch ("Jhumka Rose &amp; Coral"); the app is built from them, with small differences.</sub>
</p>

## Features

| | Feature | What it does |
|---|---|---|
| 📸 | **AI fitcheck** | One photo (plus up to 5 close-ups); an AI model (NVIDIA Nemotron 3 Nano Omni) lists the losable items. You can edit, add or remove any of them. |
| 🛰️ | **Path recording** | GPS in a foreground service with the "Tracking on" pill and Stop always visible. Offline gaps are buffered and sent later. |
| ⏰ | **Departure checks** | Stay detection (10 min within 40 m, then 75 m away twice) raises "Still have everything?" with *All good* right in the notification. |
| 🔎 | **Lost Mode** | The lost window from your answers, the stops inside it, and every place along that stretch, each with an estimate and a call button. |
| 👯 | **Friends** | Add friends by code. If you both choose to, you see each other on the map (rounded to about 100 m, gone after 24 h). |
| 💬 | **Ask a friend** | Share one search (path and places) with a friend nearby, and chat while they look. |
| 🗂️ | **History** | Past trips with their path, stops and items; search them; delete a trip and everything about it. |

## How it works

```mermaid
flowchart LR
    A([Start trip]) --> B[Fitcheck photo]
    B --> C{{AI lists the items}}
    C --> D[Confirm the list]
    D --> E[Walk: path recorded]
    E --> F{Stayed 10+ min,<br/>now leaving?}
    F -- yes --> G["Still have everything?"]
    G -- All good --> E
    G -- Something missing --> H[Lost Mode]
    F -- no --> E
    H --> I[Lost window from your answers]
    I --> J[Places along that stretch, ranked]
    J --> K([Call a place])
    J --> L([Ask a friend to look and chat])
```

**Where did it fall?** Each answer is evidence, like Riya's two taps. The item was last seen at check *L* and missed at check *M*,
so it was lost on the path between them (the *lost window*). Inside that window the app finds where you
stopped, asks Amazon Location for places along the stretch, and scores each one by how long you spent
near it. The longer you lingered close to a place, the higher it ranks.

| Step | Algorithm (all pure Dart in `app/lib/domain/algorithms/`) |
|---|---|
| Stay and leave | `departure_detector.dart`: dwell-weighted medoid, 40 m stay radius, two fixes beyond 75 m to leave |
| Lost window | `lost_window.dart`: last check with the item → first check without it |
| Stops | `stop_detector.dart`: stay points inside the window |
| Places to search | `place_sampler.dart`: stop centres plus a sample every 100 m, at most 10 searches |
| Ranking | `place_candidates.dart`: score = Σ time near the place × e^(−distance / λ) |

<p align="center">
  <img src="docs/readme/map.jpg" alt="Amazon Location street map of Connaught Place, New Delhi" width="80%"><br>
  <sub>The street map the app draws on: Amazon Location Service, "Standard" style, Connaught Place (where the demo walk happens).</sub>
</p>

## AWS architecture

<p align="center">
  <img src="docs/readme/architecture.png" alt="AWS architecture: the Android app talks to Cognito, AppSync and S3; AppSync uses DynamoDB and three Lambdas that call Amazon Location, Bedrock and a social DynamoDB table; all in ap-south-1, deployed with Amplify Gen 2" width="100%">
</p>

| Service | Role in the app |
|---|---|
| **AWS Amplify Gen 2** | The whole backend as TypeScript in `backend/amplify/`, deployed with CloudFormation |
| **Amazon Cognito** | Email sign-in; the identity pool scopes photo uploads to the user's own S3 prefix |
| **AWS AppSync** | GraphQL API; every record is owner-only, identity comes from the token |
| **Amazon DynamoDB** | Trips, items, checks and lost cases; a second table for friends, shares and chat (positions expire by TTL) |
| **AWS Lambda** | `geo` (path, places, deletion), `tag-fitcheck` (AI tagging), `social` (friends and chat) |
| **Amazon Location Service** | Tracker stores the path, Places finds what is along it, Maps draws the street map |
| **Amazon Bedrock** | Fallback tagger (Nova Lite), switched off while the account's quota is 0; tagging uses NVIDIA's hosted Nemotron 3 Nano Omni from the `tag-fitcheck` Lambda (one call per trip, capped per day) |
| **Amazon S3** | Fitcheck photos (compressed on the phone first) and the tagging ledger |
| **Amazon CloudWatch** | Structured Lambda logs: never photo bytes or full coordinates |
| **AWS Amplify Hosting** | The [project website](https://main.dwieicd8y5ore.amplifyapp.com): the APK download and the interactive demo, served over HTTPS from Amplify's CDN |

Everything is serverless and pay-per-use, in one region (Mumbai, `ap-south-1`). More detail:
[System architecture (PDF)](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-System-Architecture.pdf) and chapter 4 of the [project report](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-WinterHacks_Project-Report.pdf).

## Inside the app

```mermaid
flowchart LR
    P[presentation<br/>widgets, screens] --> A[application<br/>Riverpod controllers]
    A --> D[domain<br/>entities, algorithms, ports]
    DA[data<br/>Amplify, GPS, sqflite, notifications] --> D
    C[core<br/>pure Dart helpers] -.-> P & A & D & DA
```

- **One-way layers**, enforced by `app/test/architecture_test.dart`: `domain/` is pure Dart with no
  Flutter or AWS imports, so every algorithm is unit-tested on its own.
- **Offline first**: records are saved on the phone and synced to AppSync later; the path is buffered
  through dead zones.
- **Ports and fakes**: every outside service (GPS, AI, places, storage, notifications) sits behind an
  interface with an in-memory fake, so the whole app runs and is tested without AWS.

## Try it

**In a browser:** the [interactive demo](https://main.dwieicd8y5ore.amplifyapp.com/demo/) walks through the app with a sample photo or yours.

**On an Android phone:** download the APK from the [project website](https://main.dwieicd8y5ore.amplifyapp.com) and install it (Android 8.0+).

**Without AWS (sample data and a replayed walk).** Needs Flutter 3.32 and an Android emulator or phone.

```sh
cd app
flutter pub get
dart run tool/ensure_outputs.dart     # no backend yet: the app uses in-memory fakes
flutter run --dart-define=LOCATION_SOURCE=replay --dart-define=REPLAY_SPEED=10 --dart-define=DWELL_MINUTES=1
```

Start a trip, take any photo, and watch the replayed walk through Connaught Place. "Still have everything?"
comes up about a minute and a half in. Mark an item missing and open Lost Mode.

**With your own AWS backend.**

Needs Node.js 20+ and AWS credentials for `ap-south-1`.

```sh
cd backend
npm ci
npx aws-cdk@latest bootstrap aws://<ACCOUNT_ID>/ap-south-1   # once per AWS account
npx ampx sandbox secret set NVIDIA_API_KEY                   # once; AI tagging key from build.nvidia.com
npm run sandbox                        # deploys to your account, writes app/lib/amplify_outputs.dart
cd ../app && flutter run --dart-define-from-file=../.env.local   # MAP_API_KEY for the street map
```

For the street map, create `.env.local` in the repository root (git-ignored) with an Amazon Location API key
that allows map tiles and static maps:

```
MAP_API_KEY=<your key>
AWS_REGION=ap-south-1
```

Every setting is in appendix B of the [project report](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-WinterHacks_Project-Report.pdf). For judges, a sample account with three past trips is
ready on the project's backend; its login is shared with the submission, not in this repository.

## Quality

| Check | Result |
|---|---|
| Flutter tests (unit, application, widget, contract, architecture) | 353 passing |
| Backend tests (Vitest, mocked AWS clients) | 350 passing |
| `domain/` line coverage | 97.5% (gate: 90%) |
| Static checks | `flutter analyze`, `dart format`, `tsc --strict`, ESLint, Prettier: clean |
| Device runs | Full trip → departure check → Lost Mode on an Android 15 emulator |
| Web demo | End-to-end browser runs (phone and desktop size) on the live site; its place ranking matches the app's Dart code |

Test-first for every algorithm and every Lambda's `logic.ts`. At least half of the test cases check refusals
and safe failure: denied permissions, offline, bad AI output, illegal state changes, and other users' data.
What was run and what was not is in chapter 6 of the [project report](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-WinterHacks_Project-Report.pdf).

```sh
cd backend && npm run check                        # backend: typecheck, lint, format, tests, offline synth
cd ../app && flutter analyze && flutter test --coverage && dart run tool/coverage_gate.dart
```

## Privacy and security

- **You are in control**: the "Tracking on" pill and Stop are always on screen; location sharing with
  friends is off by default and coarse when on.
- **Your data is yours**: every record is owner-only in AppSync, photos sit under your own S3 prefix,
  and your path's tracker device is derived from your account, never from anything the phone sends.
- **Least privilege**: each Lambda can touch only what it needs. Deleting a trip removes its records,
  photos and path.
- **Web demo**: runs in your browser. The photo you add is never uploaded, and it uses sample items and a
  recorded walk.
- **No secrets in git**: the map key and the backend config stay local (`.env.local`,
  `amplify_outputs.dart`).

## Repository

| Path | What |
|---|---|
| [`app/`](app) | Flutter app: `lib/{core,domain,application,data,presentation}`, tests, replay traces |
| [`backend/amplify/`](backend/amplify) | Amplify Gen 2 backend: auth, data, storage, three Lambdas |
| [`backend/contracts/fixtures/`](backend/contracts/fixtures) | JSON samples shared by the Dart and TypeScript tests |
| [`backend/scripts/`](backend/scripts) | Offline synth check and the sample-account seeder |
| [`docs/readme/`](docs/readme) | Images used on this page |

| Document | Read it for |
|---|---|
| [Project website](https://main.dwieicd8y5ore.amplifyapp.com) | The Android download, install steps, screens and the architecture at a glance |
| [Interactive demo](https://main.dwieicd8y5ore.amplifyapp.com/demo/) | The app's journey in your browser, step by step, with the AWS service behind each step |
| [Demo video (YouTube)](https://youtu.be/3qwhkATu34k) · [MP4](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-WinterHacks_Demo-Video.mp4) | The app and its AWS backend in 3 min 15 s, with sound |
| [Project report (PDF)](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-WinterHacks_Project-Report.pdf) | Requirements (ch. 3), design and diagrams (ch. 4), implementation (ch. 5), testing (ch. 6), results and limitations (ch. 7), API and error codes (app. A), configuration (app. B) |
| [System architecture (PDF)](https://cdn.jsdelivr.net/gh/shashwatnarwal9/Jhumka-Gira-Re@main/AWS-System-Architecture.pdf) | The AWS diagram, what each service does, and who can access what (3 pages) |
| [Presentation (PPT)](https://view.officeapps.live.com/op/view.aspx?src=https%3A%2F%2Fraw.githubusercontent.com%2Fshashwatnarwal9%2FJhumka-Gira-Re%2Fmain%2FAWS-WinterHacks_Presentation.pptx) | The AWS WinterHacks slides |

<div align="center">
<sub>AWS service icons from the official AWS Architecture Icons. Fonts: Plus Jakarta Sans, Lato and Spline Sans Mono (SIL Open Font License).</sub>
</div>
