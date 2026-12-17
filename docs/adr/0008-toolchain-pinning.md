# ADR-0008: Pin plugins to what builds on the installed Flutter 3.32.6 toolchain

- **Status:** Accepted (M0)

## Context
The machine has Flutter 3.32.6 (Dart 3.8.1), Android SDK platforms 34/35 and the template's AGP 8.7.3.
Many late-2026 plugin releases need Flutter ≥ 3.41 or compileSdk 36. `pub` silently resolves older
versions for Dart constraints, but not for Android ones: `maplibre_gl` 0.27.1 needs compileSdk 36, NDK 28,
`androidx.core` 1.18 and AGP ≥ 8.9.1. Upgrading Flutter or the Android SDK would change the user's machine.

## Decision
- Keep Flutter 3.32.6. Pin `maplibre_gl: 0.22.0` (the last release on compileSdk 35).
- Do not add `permission_handler` (13.x pulls compileSdk 37); use geolocator's and
  flutter_local_notifications' own permission APIs.
- Verify each plugin's Android `compileSdk` in the pub cache before adding it.

## Alternatives
- Upgrade Flutter and install android-36: newest plugins, but changes the user's toolchain and needs
  AGP/Kotlin template changes that Flutter 3.32.6 does not ship.

## Consequences
- maplibre_gl 0.22.0 API (`MapLibreMap`, `MapLibreMapController`) is used.
- targetSdk stays 35: fine for sideloading and the hackathon; Google Play now requires 36 for new
  uploads (logged in `docs/HANDOFF.md`).
