# ADR-0005: Client-side loss scoring (A4) over a server-side scorer

- **Status:** Accepted (M0); implemented in M7

## Context
Lost Mode ranks candidate places by how likely the item was left there (F8), using the path inside the
lost window and the places found along it.

## Decision
Compute the score in pure Dart in the domain layer
(score = Σ dtᵢ · exp(−dᵢ/λ), λ = 40 m, dt capped at 30 min, drop candidates > 150 m from the window).
The server only returns raw places (`findPlacesAlong`).

*Amended in M7:* the scorer is `candidatesAlong` in `domain/algorithms/place_candidates.dart`, next to
the dedupe and the 150 m drop it shares, instead of a separate `loss_scorer.dart` (DECISIONS #75).

## Alternatives
- Lambda scorer: one more endpoint and a round trip; would need the path anyway.
- ML model: no training data; not explainable.

## Consequences
- Fully unit-testable with synthetic paths (TC-14); works on the locally buffered path when offline.
- Scores are labelled "estimate"; the arithmetic is shown in the report's worked example.
