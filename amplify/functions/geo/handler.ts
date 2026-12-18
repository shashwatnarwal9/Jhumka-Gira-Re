import { LocationClient } from '@aws-sdk/client-location';
import {
  AppError,
  getTripPath,
  pushPositions,
  requireSub,
  toEnvelope,
  type ErrorEnvelope,
  type PathResult,
  type PushResult,
} from './logic';

const trackerName = process.env.TRACKER_NAME;
// Fail at cold start rather than answer every call with a misleading error code.
if (!trackerName) throw new Error('TRACKER_NAME is not set');
const deps = {
  location: new LocationClient(),
  trackerName,
  now: () => new Date(),
  log: (fields: Record<string, unknown>) => console.warn(JSON.stringify(fields)),
};

type GeoResult = PushResult | PathResult | ErrorEnvelope;
type GeoEvent = {
  fieldName?: unknown; // Amplify's a.handler.function() resolver sends fieldName at the top level
  info?: { fieldName?: unknown }; // a direct AppSync Lambda resolver sends info.fieldName
  identity?: unknown;
  arguments?: unknown;
};

const run = async (op: unknown, event: GeoEvent): Promise<GeoResult> => {
  const sub = requireSub(event.identity);
  if (op === 'pushPositions') return pushPositions(deps, sub, event.arguments);
  if (op === 'getTripPath') return getTripPath(deps, sub, event.arguments, new Date());
  throw new AppError('VALIDATION_ERROR', 'Unknown operation.');
};

/** Counts and error codes only: never coordinates. */
const summary = (result: GeoResult) =>
  'error' in result
    ? { code: result.error.code }
    : 'points' in result
      ? { points: result.points.length }
      : { accepted: result.accepted, rejected: result.rejected.length };

export const handler = async (event: GeoEvent): Promise<GeoResult> => {
  const started = Date.now();
  const op = event.fieldName ?? event.info?.fieldName;
  const result = await run(op, event).catch(toEnvelope);
  console.log(JSON.stringify({ op, ms: Date.now() - started, ...summary(result) }));
  return result;
};
