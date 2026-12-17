# ADR-0001: Flutter, Android only

- **Status:** Accepted (M0, 2026-12-18)

## Context
The hackathon demo runs on one Android phone or emulator. The app needs a background location
foreground service, local notifications with action buttons, a camera, and a vector map. The team
writes one codebase.

## Decision
Build the client in Flutter (Dart 3), targeting Android only (minSdk 26 / Android 8.0, NFR-10).

## Alternatives
- Native Kotlin: best platform access, but slower UI work and no reuse if iOS is added later.
- React Native: viable, but the Amplify Gen 2 + MapLibre + foreground-location plugin set is less
  proven together than the Flutter one.
- Flutter iOS + Android: iOS background location and notification-action rules double the testing for
  no demo value (iOS is out of scope).

## Consequences
- One codebase; widget tests run headless in CI.
- Android-specific setup (foreground service type `location`, POST_NOTIFICATIONS, desugaring) lives in
  `app/android` and `docs/CONFIG.md`.
- iOS would need its own permission strings, background modes and testing.
