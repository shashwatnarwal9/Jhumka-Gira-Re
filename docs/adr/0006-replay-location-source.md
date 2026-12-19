# ADR-0006: Replay location source for demos and tests

- **Status:** Accepted (M0)

## Context
Stay detection needs 10+ minute stays; a live demo cannot wait for that, and tests must be
deterministic.

## Decision
`domain/ports/location_source.dart` is an interface. `data/geolocator_location_source.dart` streams real
GPS; `data/replay_location_source.dart` replays a recorded JSON trace (`assets/demo_traces/`). Select with
`--dart-define=LOCATION_SOURCE=replay`; `REPLAY_SPEED` divides the delays between points. Replayed fixes
carry the wall-clock time at which they are emitted, so with `REPLAY_SPEED=10` a 12-minute stay in the
trace lasts 72 s; demos therefore also set `DWELL_MINUTES=1` (as the brief suggests).

## Alternatives
- Android emulator GPX playback: works for the device but not for unit tests; harder to script.
- Virtual clock that runs faster during replay: keeps "after 12 min" texts, but makes every timestamp
  (including those sent to the Tracker) run ahead of real time.

## Consequences
- Same code path from fix to buffer to detector in demos and production.
- Demo texts show compressed durations ("after 1 min"); `docs/DEMO_SCRIPT.md` says so.
