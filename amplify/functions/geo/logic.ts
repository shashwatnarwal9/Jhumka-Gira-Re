import {
  BatchUpdateDevicePositionCommand,
  GetDevicePositionHistoryCommand,
  type BatchUpdateDevicePositionError,
  type DevicePositionUpdate,
  type LocationClient,
} from '@aws-sdk/client-location';

/** BatchUpdateDevicePosition takes at most 10 updates per request. */
export const MAX_BATCH = 10;
const MAX_POINTS = 1000;
const PAGE_SIZE = 100;
// ponytail: 100 pages x 100 = 10,000 points (~300 km at the tracker's 30 m spacing); page further or
// stream if trips ever get longer.
const MAX_PAGES = 100;
const HISTORY_MS = 30 * 24 * 60 * 60 * 1000; // the tracker keeps 30 days of history
const MAX_ACCURACY_M = 10_000_000; // PositionalAccuracy.Horizontal upper bound
const MAX_DEVICE_ID = 100; // Tracker DeviceId length limit
// A Cognito sub is 36 chars; 36 + '_' + 63 = 100.
const TRIP_ID = /^[A-Za-z0-9-]{1,63}$/;
const SUB_ID = /^[A-Za-z0-9-]{1,64}$/;
const ISO_DATE_TIME = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/;

/** Wire error codes: identical to docs/ERROR_CODES.md and app/lib/core/errors.dart. */
export type ErrorCode =
  | 'AUTH_REQUIRED'
  | 'FORBIDDEN'
  | 'VALIDATION_ERROR'
  | 'LOCATION_PERMISSION_DENIED'
  | 'LOCATION_PERMISSION_PERMANENTLY_DENIED'
  | 'LOCATION_SERVICES_OFF'
  | 'TRIP_ALREADY_ACTIVE'
  | 'TRIP_NOT_ACTIVE'
  | 'ILLEGAL_STATE_TRANSITION'
  | 'FITCHECK_ALREADY_TAKEN'
  | 'TOO_MANY_PHOTOS'
  | 'UPLOAD_FAILED'
  | 'TAGGING_FAILED'
  | 'TAGGING_INVALID_OUTPUT'
  | 'NO_TRACKABLE_ITEMS'
  | 'NOTIFICATION_PERMISSION_DENIED'
  | 'NO_PATH_IN_WINDOW'
  | 'PLACES_UNAVAILABLE'
  | 'NETWORK_OFFLINE'
  | 'RATE_LIMITED';

export type ErrorEnvelope = { error: { code: ErrorCode; message: string } };
export type PushResult = { accepted: number; rejected: { index: number; code: ErrorCode }[] };
export type PathPoint = { lat: number; lng: number; t: string; accuracy: number | null };
export type PathResult = { points: PathPoint[] };
export type GeoDeps = {
  location: LocationClient;
  trackerName: string;
  now: () => Date;
  /** Structured diagnostics: AWS error names and item codes only, never coordinates or messages. */
  log?: (fields: Record<string, unknown>) => void;
};

export class AppError extends Error {
  constructor(
    readonly code: ErrorCode,
    message: string,
  ) {
    super(message);
  }
}

/** AWS exception names and batch item codes that mean more than "retry later" (NETWORK_OFFLINE). */
const AWS_CODES: Partial<Record<string, ErrorCode>> = {
  ThrottlingException: 'RATE_LIMITED',
  ThrottlingError: 'RATE_LIMITED',
  AccessDeniedException: 'FORBIDDEN',
  AccessDeniedError: 'FORBIDDEN',
  ValidationException: 'VALIDATION_ERROR',
};

/** Our own AppError messages pass through; AWS messages and stack traces never do. */
export const toEnvelope = (e: unknown): ErrorEnvelope => {
  if (e instanceof AppError) return { error: { code: e.code, message: e.message } };
  const code = AWS_CODES[e instanceof Error ? e.name : ''] ?? 'NETWORK_OFFLINE';
  return { error: { code, message: 'Location service request failed.' } };
};

const isRecord = (v: unknown): v is Record<string, unknown> =>
  typeof v === 'object' && v !== null && !Array.isArray(v);

const isNumber = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);

/** An ISO-8601 date-time string or epoch milliseconds, as a valid Date. */
const toDate = (v: unknown): Date | undefined => {
  const date =
    isNumber(v) || (typeof v === 'string' && ISO_DATE_TIME.test(v)) ? new Date(v) : undefined;
  return date && !Number.isNaN(date.getTime()) ? date : undefined;
};

const optionalDate = (v: unknown): Date | undefined => {
  if (v === undefined || v === null) return undefined;
  const date = toDate(v);
  if (!date) throw new AppError('VALIDATION_ERROR', '`from` and `to` must be ISO-8601 date-times.');
  return date;
};

export const requireSub = (identity: unknown): string => {
  const sub = isRecord(identity) ? identity.sub : undefined;
  if (typeof sub !== 'string' || sub === '') {
    throw new AppError('AUTH_REQUIRED', 'Sign-in required.');
  }
  return sub;
};

/** Tracker DeviceId for (user, trip), built only from the verified sub; client IDs are never read. */
export const deviceIdFor = (sub: string, tripId: unknown): string => {
  if (typeof tripId !== 'string' || !TRIP_ID.test(tripId)) {
    throw new AppError('VALIDATION_ERROR', 'tripId must match ^[A-Za-z0-9-]{1,63}$.');
  }
  const deviceId = `${sub}_${tripId}`;
  if (!SUB_ID.test(sub) || deviceId.length > MAX_DEVICE_ID) {
    throw new AppError('VALIDATION_ERROR', 'Caller identity is not usable.');
  }
  return deviceId;
};

/** AWSJSON arrives either as a JSON string or already parsed. */
export const parseAwsJson = (value: unknown): unknown => {
  if (typeof value !== 'string') return value;
  try {
    return JSON.parse(value) as unknown;
  } catch {
    throw new AppError('VALIDATION_ERROR', 'Value is not valid JSON.');
  }
};

/** A storable point, or undefined. [earliest]: older samples could never be read back. */
const toPoint = (v: unknown, earliest: number) => {
  if (!isRecord(v)) return undefined;
  const { lat, lng, accuracy } = v;
  const time = toDate(v.t);
  const valid =
    isNumber(lat) &&
    Math.abs(lat) <= 90 &&
    isNumber(lng) &&
    Math.abs(lng) <= 180 &&
    isNumber(accuracy) &&
    accuracy >= 0 &&
    accuracy <= MAX_ACCURACY_M &&
    time !== undefined &&
    time.getTime() >= earliest;
  return valid ? { lat, lng, accuracy, time } : undefined;
};

type Entry = { index: number; update: DevicePositionUpdate };

export const pushPositions = async (
  deps: GeoDeps,
  sub: string,
  args: unknown,
): Promise<PushResult | ErrorEnvelope> => {
  try {
    const input = isRecord(args) ? args : {};
    const deviceId = deviceIdFor(sub, input.tripId);
    const points = parseAwsJson(input.points);
    if (!Array.isArray(points) || points.length > MAX_POINTS) {
      throw new AppError('VALIDATION_ERROR', `points must be an array of at most ${MAX_POINTS}.`);
    }

    const rejected: PushResult['rejected'] = [];
    const earliest = deps.now().getTime() - HISTORY_MS;
    // One DeviceId per request, so SampleTime is the only key batch errors can be mapped back by;
    // a repeated t would make that ambiguous and is rejected.
    const seen = new Set<number>();
    const entries: Entry[] = [];
    points.forEach((raw: unknown, index) => {
      const p = toPoint(raw, earliest);
      if (!p || seen.has(p.time.getTime())) {
        rejected.push({ index, code: 'VALIDATION_ERROR' });
        return;
      }
      seen.add(p.time.getTime());
      entries.push({
        index,
        update: {
          DeviceId: deviceId,
          SampleTime: p.time,
          Position: [p.lng, p.lat],
          Accuracy: { Horizontal: p.accuracy },
        },
      });
    });

    // A bad point must never fail the whole call (stored chunks would be re-sent forever, or the
    // rest dropped): a chunk refused as invalid is re-sent one point per request, and only the
    // points that still fail are rejected. Whole-call errors are left for transient failures and
    // malformed requests. Re-sent points already stored are de-duplicated by getTripPath (NFR-5).
    const send = async (chunk: Entry[]): Promise<void> => {
      let errors: BatchUpdateDevicePositionError[];
      try {
        const out = await deps.location.send(
          new BatchUpdateDevicePositionCommand({
            TrackerName: deps.trackerName,
            Updates: chunk.map((e) => e.update),
          }),
        );
        errors = out.Errors ?? [];
      } catch (e) {
        if (!(e instanceof Error && e.name === 'ValidationException')) throw e;
        deps.log?.({ awsError: e.name, chunk: chunk.length });
        if (chunk.length === 1) rejected.push({ index: chunk[0].index, code: 'VALIDATION_ERROR' });
        else for (const entry of chunk) await send([entry]);
        return;
      }
      const items = errors.map(({ SampleTime, Error: itemError }) => ({
        code: itemError?.Code ?? '',
        index:
          chunk.length === 1
            ? chunk[0].index
            : chunk.find((e) => e.update.SampleTime?.getTime() === SampleTime?.getTime())?.index,
      }));
      for (const { code } of items) deps.log?.({ itemError: code });
      // ConflictError: the service already holds that sample, so it counts as stored.
      const fatal = items.find((i) => i.code !== 'ValidationError' && i.code !== 'ConflictError');
      if (fatal)
        throw new AppError(AWS_CODES[fatal.code] ?? 'NETWORK_OFFLINE', 'Location update failed.');
      if (items.some((i) => i.code === 'ValidationError' && i.index === undefined)) {
        for (const entry of chunk) await send([entry]);
        return;
      }
      for (const { code, index } of items) {
        if (code === 'ValidationError' && index !== undefined) {
          rejected.push({ index, code: 'VALIDATION_ERROR' });
        }
      }
    };

    for (let i = 0; i < entries.length; i += MAX_BATCH) {
      await send(entries.slice(i, i + MAX_BATCH));
    }

    rejected.sort((a, b) => a.index - b.index);
    return { accepted: points.length - rejected.length, rejected };
  } catch (e) {
    if (!(e instanceof AppError)) deps.log?.({ awsError: e instanceof Error ? e.name : typeof e });
    return toEnvelope(e);
  }
};

export const getTripPath = async (
  deps: GeoDeps,
  sub: string,
  args: unknown,
  now: Date,
): Promise<PathResult | ErrorEnvelope> => {
  try {
    const input = isRecord(args) ? args : {};
    const deviceId = deviceIdFor(sub, input.tripId);
    const from = optionalDate(input.from) ?? new Date(now.getTime() - HISTORY_MS);
    const to = optionalDate(input.to) ?? now;
    if (from.getTime() >= to.getTime()) {
      throw new AppError('VALIDATION_ERROR', '`from` must be before `to`.');
    }

    const byTime = new Map<number, PathPoint>(); // re-sent batches store duplicates (NFR-5)
    let NextToken: string | undefined;
    for (let page = 0; page < MAX_PAGES; page++) {
      const result = await deps.location.send(
        new GetDevicePositionHistoryCommand({
          TrackerName: deps.trackerName,
          DeviceId: deviceId,
          StartTimeInclusive: from, // always explicit: the service default is only 24 h back
          EndTimeExclusive: to,
          MaxResults: PAGE_SIZE,
          NextToken,
        }),
      );
      for (const { Position, SampleTime, Accuracy } of result.DevicePositions ?? []) {
        if (!Position || !SampleTime) continue;
        byTime.set(SampleTime.getTime(), {
          lat: Position[1],
          lng: Position[0],
          t: SampleTime.toISOString(),
          accuracy: Accuracy?.Horizontal ?? null,
        });
      }
      NextToken = result.NextToken;
      if (!NextToken) break;
    }

    return { points: [...byTime].sort(([a], [b]) => a - b).map(([, point]) => point) };
  } catch (e) {
    if (!(e instanceof AppError)) deps.log?.({ awsError: e instanceof Error ? e.name : typeof e });
    // A device that never reported has no history: that is an empty path, not an error. (A missing
    // tracker looks the same; the log line above keeps it diagnosable.)
    if (e instanceof Error && e.name === 'ResourceNotFoundException') return { points: [] };
    return toEnvelope(e);
  }
};
