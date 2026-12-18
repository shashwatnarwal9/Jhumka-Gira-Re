import {
  SearchNearbyCommand,
  type GeoPlacesClient,
  type SearchNearbyResultItem,
} from '@aws-sdk/client-geo-places';
import {
  AppError,
  errorEnvelope,
  errorName,
  isRecord,
  parseAwsJson,
  type ErrorCode,
  type ErrorEnvelope,
} from '../../shared/lambda';

/** A5 caps a lost window at 10 searches; naming a stay (A6) uses one. */
export const MAX_SAMPLES = 10;
const MAX_RADIUS_M = 500;
const MAX_PLACES = 100;
const RESULTS_PER_SAMPLE = 20;
const TRIP_ID = /^[A-Za-z0-9-]{1,63}$/;

export type Place = {
  placeId: string;
  title: string;
  address: string;
  lat: number;
  lng: number;
  phone: string | null;
  categories: string[];
};
export type PlacesResult = { places: Place[] };
export type PlacesDeps = {
  places: GeoPlacesClient;
  /** Default search radius (PLACES_RADIUS_M). */
  radiusM: number;
  /** Diagnostics: counts and AWS error names only, never coordinates or place data. */
  log?: (fields: Record<string, unknown>) => void;
};

const PLACES_CODES: Partial<Record<string, ErrorCode>> = {
  ThrottlingException: 'RATE_LIMITED',
  AccessDeniedException: 'FORBIDDEN',
  ValidationException: 'VALIDATION_ERROR',
};

const isNumber = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);

const parseSamples = (value: unknown) => {
  const samples = parseAwsJson(value);
  const valid =
    Array.isArray(samples) &&
    samples.length >= 1 &&
    samples.length <= MAX_SAMPLES &&
    samples.every(
      (p) =>
        isRecord(p) &&
        isNumber(p.lat) &&
        Math.abs(p.lat) <= 90 &&
        isNumber(p.lng) &&
        Math.abs(p.lng) <= 180,
    );
  if (!valid) {
    throw new AppError(
      'VALIDATION_ERROR',
      `samplePoints must be 1 to ${MAX_SAMPLES} points with valid lat and lng.`,
    );
  }
  return samples as { lat: number; lng: number }[];
};

const toPlace = (item: SearchNearbyResultItem): Place | undefined => {
  const [lng, lat] = item.Position ?? [];
  if (!item.PlaceId || !item.Title || !isNumber(lat) || !isNumber(lng)) return undefined;
  return {
    placeId: item.PlaceId,
    title: item.Title,
    address: item.Address?.Label ?? '',
    lat,
    lng,
    phone: item.Contacts?.Phones?.find((p) => p.Value)?.Value ?? null,
    categories: (item.Categories ?? [])
      .map((c) => c.Name ?? c.Id ?? '')
      .filter((name) => name !== ''),
  };
};

/**
 * FR-7.1 / A6 step 4: places near each sample point (Amazon Location Places SearchNearby), merged
 * in sample order and deduped by placeId (TC-15). The searches run in parallel (NFR-3: places
 * within 8 s). Results are requested for storage: place names are kept in checks and lost cases.
 */
export const findPlacesAlong = async (
  deps: PlacesDeps,
  _sub: string, // authenticated caller; places are public data, nothing is per-user here
  args: unknown,
): Promise<PlacesResult | ErrorEnvelope> => {
  try {
    const input = isRecord(args) ? args : {};
    if (typeof input.tripId !== 'string' || !TRIP_ID.test(input.tripId)) {
      throw new AppError('VALIDATION_ERROR', 'tripId must match ^[A-Za-z0-9-]{1,63}$.');
    }
    const samples = parseSamples(input.samplePoints);
    const radius = input.radiusM ?? deps.radiusM;
    if (!Number.isInteger(radius) || (radius as number) < 1 || (radius as number) > MAX_RADIUS_M) {
      throw new AppError(
        'VALIDATION_ERROR',
        `radiusM must be an integer from 1 to ${MAX_RADIUS_M}.`,
      );
    }

    const pages = await Promise.all(
      samples.map((p) =>
        deps.places.send(
          new SearchNearbyCommand({
            QueryPosition: [p.lng, p.lat],
            QueryRadius: radius as number,
            MaxResults: RESULTS_PER_SAMPLE,
            AdditionalFeatures: ['Contact'],
            IntendedUse: 'Storage',
            Language: 'en',
          }),
        ),
      ),
    );
    const byId = new Map<string, Place>();
    for (const page of pages) {
      for (const item of page.ResultItems ?? []) {
        const place = toPlace(item);
        if (place && !byId.has(place.placeId)) byId.set(place.placeId, place);
      }
    }
    const places = [...byId.values()].slice(0, MAX_PLACES);
    deps.log?.({ samples: samples.length, places: places.length });
    return { places };
  } catch (e) {
    if (!(e instanceof AppError)) deps.log?.({ awsError: errorName(e), service: 'geo-places' });
    return errorEnvelope(e, 'Nearby places are unavailable.', 'PLACES_UNAVAILABLE', PLACES_CODES);
  }
};
