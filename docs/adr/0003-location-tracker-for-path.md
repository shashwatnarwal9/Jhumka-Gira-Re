# ADR-0003: Amazon Location Tracker for path storage over DynamoDB

- **Status:** Accepted (M0)

## Context
A trip produces hundreds of GPS points. They are written in batches, read back by time range for Lost
Mode, and must be deletable per trip (BR-8).

## Decision
Store path points in an Amazon Location **Tracker** (`PositionFiltering: DistanceBased`), one device per
(user, trip): `DeviceId = <sub>_<tripId>`, derived on the server from `event.identity.sub`.
`pushPositions` uses `BatchUpdateDevicePosition` (chunked to the API limit), `getTripPath` uses
`GetDevicePositionHistory` (paginated), delete uses `BatchDeleteDevicePositionHistory`.

## Alternatives
- DynamoDB table of points: flexible queries, but we would hand-write batching, TTL and per-owner
  authorization for a high-volume table.
- S3 JSON per trip: cheap, but no incremental append and awkward concurrent writes.

## Consequences
- Path data never sits in the GraphQL models; ownership comes from the derived DeviceId (NFR-7).
- History is kept 30 days by the service, which is enough for "where did I lose it" (a limitation is
  noted in `docs/LIMITATIONS.md`).
- DistanceBased filtering drops updates within 30 m of the previous one, so a stationary phone stores
  few points; algorithms A3/A4 already measure dwell from the next stored point.
- Re-sent batches can store duplicates; `getTripPath` de-duplicates by sample time (NFR-5).
