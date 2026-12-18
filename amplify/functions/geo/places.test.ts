import {
  GeoPlacesClient,
  SearchNearbyCommand,
  type SearchNearbyCommandInput,
  type SearchNearbyResultItem,
} from '@aws-sdk/client-geo-places';
import { mockClient } from 'aws-sdk-client-mock';
import { beforeEach, describe, expect, it } from 'vitest';
import { MAX_SAMPLES, findPlacesAlong } from './places';

const placesMock = mockClient(GeoPlacesClient);
const logged: Record<string, unknown>[] = [];
const deps = {
  places: new GeoPlacesClient({ region: 'ap-south-1' }),
  radiusM: 80,
  log: (fields: Record<string, unknown>) => logged.push(fields),
};
const SUB = '11111111-aaaa-4bbb-8ccc-000000000001';
const TRIP = '0b6e2b9e-7f1c-4c1a-9d6f-2f1d3c4b5a60';
const RAW_AWS_MESSAGE = 'User arn:aws:iam::123:role/x is not authorized';

const item = (id: string, extra: Partial<SearchNearbyResultItem> = {}): SearchNearbyResultItem => ({
  PlaceId: id,
  PlaceType: 'PointOfInterest',
  Title: `Place ${id}`,
  Address: { Label: `${id} street, New Delhi` },
  Position: [77.2196, 28.6329],
  Distance: 12,
  Categories: [{ Id: 'coffee_shop', Name: 'Coffee Shop', Primary: true }],
  Contacts: { Phones: [{ Value: '+91 11 2345 6789' }] },
  ...extra,
});
const sent = () =>
  placesMock
    .commandCalls(SearchNearbyCommand)
    .map((c) => c.args[0].input as SearchNearbyCommandInput);
const awsError = (name: string) => Object.assign(new Error(RAW_AWS_MESSAGE), { name });
const points = (n: number) =>
  Array.from({ length: n }, (_, i) => ({ lat: 28.63 + i / 1000, lng: 77.21 + i / 1000 }));
const expectEnvelope = (result: unknown, code: string) => {
  expect(result).toEqual({ error: { code, message: expect.any(String) } });
  expect(JSON.stringify(result)).not.toContain('arn:aws');
};

beforeEach(() => {
  logged.length = 0;
  placesMock.reset();
  placesMock.on(SearchNearbyCommand).resolves({ ResultItems: [] });
});

describe('findPlacesAlong (FR-7.1, A6 naming)', () => {
  it('searches each sample point: [lng, lat], radius, contacts, stored use', async () => {
    await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(2), radiusM: 50 });

    expect(sent()).toEqual([
      expect.objectContaining({
        QueryPosition: [77.21, 28.63],
        QueryRadius: 50,
        AdditionalFeatures: ['Contact'],
        // Place names are stored (checks, lost cases): required by the terms of service.
        IntendedUse: 'Storage',
      }),
      expect.objectContaining({ QueryPosition: [77.211, 28.631] }),
    ]);
  });

  it('uses the configured radius when none is given', async () => {
    await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(1) });
    expect(sent()[0].QueryRadius).toBe(80);
  });

  it('maps a result: title, address, position, phone and categories', async () => {
    placesMock.on(SearchNearbyCommand).resolves({ ResultItems: [item('p1')] });

    const result = await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(1) });

    expect(result).toEqual({
      places: [
        {
          placeId: 'p1',
          title: 'Place p1',
          address: 'p1 street, New Delhi',
          lat: 28.6329,
          lng: 77.2196,
          phone: '+91 11 2345 6789',
          categories: ['Coffee Shop'],
        },
      ],
    });
  });

  it('a place without a phone number or address gets null and ""', async () => {
    placesMock
      .on(SearchNearbyCommand)
      .resolves({ ResultItems: [item('p1', { Contacts: undefined, Address: undefined })] });

    const result = await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(1) });

    expect(result).toMatchObject({ places: [{ phone: null, address: '' }] });
  });

  it('TC-15 duplicate places from overlapping samples are deduped by placeId', async () => {
    placesMock
      .on(SearchNearbyCommand)
      .resolvesOnce({ ResultItems: [item('a'), item('b')] })
      .resolvesOnce({ ResultItems: [item('b'), item('c')] })
      .resolvesOnce({ ResultItems: [item('a'), item('c'), item('d')] });

    const result = await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(3) });

    expect('places' in result && result.places.map((p) => p.placeId)).toEqual(['a', 'b', 'c', 'd']);
  });

  it('accepts sample points as an AWSJSON string', async () => {
    await findPlacesAlong(deps, SUB, {
      tripId: TRIP,
      samplePoints: JSON.stringify(points(2)),
    });
    expect(sent()).toHaveLength(2);
  });

  it('skips results without an id, a title or a position', async () => {
    placesMock.on(SearchNearbyCommand).resolves({
      ResultItems: [
        item('ok'),
        item('no-title', { Title: undefined }),
        item('no-position', { Position: undefined }),
        { ...item('no-id'), PlaceId: undefined },
      ],
    });

    const result = await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(1) });

    expect('places' in result && result.places.map((p) => p.placeId)).toEqual(['ok']);
  });

  it.each([
    ['no sample points', []],
    ['more than MAX_SAMPLES points', points(MAX_SAMPLES + 1)],
    ['a latitude out of range', [{ lat: 91, lng: 77 }]],
    ['a longitude that is not a number', [{ lat: 28, lng: '77' }]],
    ['not a list', { lat: 28, lng: 77 }],
    ['invalid JSON', '[{'],
  ])('refuses %s with VALIDATION_ERROR and zero searches', async (_, samplePoints) => {
    expectEnvelope(
      await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints }),
      'VALIDATION_ERROR',
    );
    expect(sent()).toHaveLength(0);
  });

  it.each([0, 501, 1.5, '80'])('refuses radiusM %j with VALIDATION_ERROR', async (radiusM) => {
    expectEnvelope(
      await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(1), radiusM }),
      'VALIDATION_ERROR',
    );
    expect(sent()).toHaveLength(0);
  });

  it.each(['../x', '', 'x'.repeat(64), 42])('refuses tripId %j', async (tripId) => {
    expectEnvelope(
      await findPlacesAlong(deps, SUB, { tripId, samplePoints: points(1) }),
      'VALIDATION_ERROR',
    );
  });

  it.each([
    ['ThrottlingException', 'RATE_LIMITED'],
    ['AccessDeniedException', 'FORBIDDEN'],
    ['ValidationException', 'VALIDATION_ERROR'],
    ['InternalServerException', 'PLACES_UNAVAILABLE'],
    ['TimeoutError', 'PLACES_UNAVAILABLE'],
  ])('a thrown %s is %s, without the AWS message', async (name, code) => {
    placesMock.on(SearchNearbyCommand).rejects(awsError(name));

    expectEnvelope(
      await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(2) }),
      code,
    );
    expect(logged).toContainEqual({ awsError: name, service: 'geo-places' });
  });

  it('caps the merged list at 100 places', async () => {
    placesMock.on(SearchNearbyCommand).callsFake((input: SearchNearbyCommandInput) => ({
      ResultItems: Array.from({ length: 20 }, (_, i) => item(`${input.QueryPosition?.[1]}-${i}`)),
    }));

    const result = await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(10) });

    expect('places' in result && result.places).toHaveLength(100);
  });

  it('logs counts only: never coordinates, titles or phone numbers', async () => {
    placesMock.on(SearchNearbyCommand).resolves({ ResultItems: [item('p1')] });

    await findPlacesAlong(deps, SUB, { tripId: TRIP, samplePoints: points(2) });

    expect(JSON.stringify(logged)).not.toMatch(/28\.6|77\.2|Place p1|2345/);
  });
});
