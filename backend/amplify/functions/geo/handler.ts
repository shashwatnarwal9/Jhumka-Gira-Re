import { GeoPlacesClient } from '@aws-sdk/client-geo-places';
import { LocationClient } from '@aws-sdk/client-location';
import { S3Client } from '@aws-sdk/client-s3';
import { deleteTripData, type DeleteResult } from './delete';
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
import { findPlacesAlong, type PlacesResult } from './places';

const trackerName = process.env.TRACKER_NAME;
// Fail at cold start rather than answer every call with a misleading error code.
if (!trackerName) throw new Error('TRACKER_NAME is not set');
const bucket = process.env.PHOTO_BUCKET;
if (!bucket) throw new Error('PHOTO_BUCKET is not set');
const radiusM = Number(process.env.PLACES_RADIUS_M || 80);
if (!Number.isInteger(radiusM) || radiusM < 1) throw new Error('PLACES_RADIUS_M is not a radius');
const log = (fields: Record<string, unknown>) => console.warn(JSON.stringify(fields));
const deps = { location: new LocationClient(), trackerName, now: () => new Date(), log };
const placesDeps = { places: new GeoPlacesClient(), radiusM, log };
const deleteDeps = { ...deps, s3: new S3Client(), bucket };

type GeoResult = PushResult | PathResult | PlacesResult | DeleteResult | ErrorEnvelope;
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
  if (op === 'findPlacesAlong') return findPlacesAlong(placesDeps, sub, event.arguments);
  if (op === 'deleteTripData') return deleteTripData(deleteDeps, sub, event.arguments);
  throw new AppError('VALIDATION_ERROR', 'Unknown operation.');
};

/** Counts and error codes only: never coordinates. */
const summary = (result: GeoResult) =>
  'error' in result
    ? { code: result.error.code }
    : 'points' in result
      ? { points: result.points.length }
      : 'places' in result
        ? { places: result.places.length }
        : 'deleted' in result
          ? result.deleted
          : { accepted: result.accepted, rejected: result.rejected.length };

export const handler = async (event: GeoEvent): Promise<GeoResult> => {
  const started = Date.now();
  const op = event.fieldName ?? event.info?.fieldName;
  const result = await run(op, event).catch(toEnvelope);
  console.log(JSON.stringify({ op, ms: Date.now() - started, ...summary(result) }));
  return result;
};
