import {
  BatchUpdateDevicePositionCommand,
  GetDevicePositionHistoryCommand,
  LocationClient,
  type BatchUpdateDevicePositionCommandInput,
  type DevicePosition,
} from '@aws-sdk/client-location';
import { mockClient } from 'aws-sdk-client-mock';
import { beforeEach, describe, expect, it } from 'vitest';
import {
  AppError,
  MAX_BATCH,
  deviceIdFor,
  getTripPath,
  parseAwsJson,
  pushPositions,
  requireSub,
} from './logic';

const location = mockClient(LocationClient);
const logged: Record<string, unknown>[] = [];
const deps = {
  location: new LocationClient({ region: 'ap-south-1' }),
  trackerName: 'path-tracker',
  now: () => NOW,
  log: (fields: Record<string, unknown>) => logged.push(fields),
};

const SUB = '11111111-aaaa-4bbb-8ccc-000000000001';
const TRIP = '0b6e2b9e-7f1c-4c1a-9d6f-2f1d3c4b5a60';
const DEVICE = `${SUB}_${TRIP}`;
const T0 = Date.parse('2026-12-18T10:00:00.000Z');
const NOW = new Date('2026-12-18T12:00:00.000Z');
const DAY_MS = 24 * 60 * 60 * 1000;
const BAD_TRIP_IDS = ['../x', '', 'x'.repeat(64), 'a_b'];
const RAW_AWS_MESSAGE = 'User arn:aws:iam::123:role/x is not authorized on tracker/secret';

const point = (i: number) => ({
  lat: 28.6 + i / 1000,
  lng: 77.2 + i / 1000,
  t: new Date(T0 + i * 1000).toISOString(),
  accuracy: 5,
});
const points = (n: number) => Array.from({ length: n }, (_, i) => point(i));
const sentUpdates = () =>
  location.commandCalls(BatchUpdateDevicePositionCommand).map((c) => c.args[0].input.Updates ?? []);
const historyInputs = () =>
  location.commandCalls(GetDevicePositionHistoryCommand).map((c) => c.args[0].input);
const awsError = (name: string) => Object.assign(new Error(RAW_AWS_MESSAGE), { name });
const errorCode = (fn: () => unknown): string => {
  try {
    fn();
  } catch (e) {
    return e instanceof AppError ? e.code : 'not an AppError';
  }
  return 'no error';
};
const expectEnvelope = (result: unknown, code: string) => {
  expect(result).toEqual({ error: { code, message: expect.any(String) } });
  expect(JSON.stringify(result)).not.toContain('arn:aws');
};
const position = (i: number, accuracy: number | null = 5): DevicePosition => ({
  DeviceId: DEVICE,
  SampleTime: new Date(T0 + i * 1000),
  ReceivedTime: new Date(T0 + i * 1000 + 50),
  Position: [point(i).lng, point(i).lat],
  ...(accuracy === null ? {} : { Accuracy: { Horizontal: accuracy } }),
});
const pathPoint = (i: number, accuracy: number | null = 5) => ({
  lat: point(i).lat,
  lng: point(i).lng,
  t: point(i).t,
  accuracy,
});

beforeEach(() => {
  logged.length = 0;
  location.reset();
  location.on(BatchUpdateDevicePositionCommand).resolves({ Errors: [] });
});

describe('requireSub', () => {
  it('returns the caller sub', () => {
    expect(requireSub({ sub: SUB, username: 'user-a' })).toBe(SUB);
  });

  it.each([undefined, null, 'sub', {}, { sub: '' }, { sub: 42 }, { username: 'user-a' }])(
    'refuses identity %j with AUTH_REQUIRED',
    (identity) => {
      expect(errorCode(() => requireSub(identity))).toBe('AUTH_REQUIRED');
    },
  );
});

describe('deviceIdFor', () => {
  it('derives the DeviceId from sub and tripId', () => {
    expect(deviceIdFor(SUB, TRIP)).toBe(DEVICE);
  });

  it('accepts a 63-character tripId: with a 36-character sub the DeviceId is exactly 100', () => {
    const id = deviceIdFor(SUB, 'x'.repeat(63));
    expect(id).toHaveLength(100);
  });

  it.each([...BAD_TRIP_IDS, 42, undefined])('refuses tripId %j with VALIDATION_ERROR', (tripId) => {
    expect(errorCode(() => deviceIdFor(SUB, tripId))).toBe('VALIDATION_ERROR');
  });

  it.each(['a_b', '', 'x'.repeat(65)])('refuses sub %j with VALIDATION_ERROR', (sub) => {
    expect(errorCode(() => deviceIdFor(sub, TRIP))).toBe('VALIDATION_ERROR');
  });
});

describe('parseAwsJson', () => {
  it('decodes a JSON string and passes parsed values through', () => {
    expect(parseAwsJson('[{"a":1}]')).toEqual([{ a: 1 }]);
    expect(parseAwsJson([{ a: 1 }])).toEqual([{ a: 1 }]);
  });

  it('refuses an invalid JSON string with VALIDATION_ERROR', () => {
    expect(errorCode(() => parseAwsJson('[{'))).toBe('VALIDATION_ERROR');
  });
});

describe('pushPositions', () => {
  it('TC-05: 23 points go out in batches of 10/10/3 and are all accepted', async () => {
    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: points(23) });

    expect(MAX_BATCH).toBe(10);
    expect(result).toEqual({ accepted: 23, rejected: [] });
    expect(sentUpdates().map((u) => u.length)).toEqual([10, 10, 3]);
  });

  it('TC-06: client-supplied deviceId/userId/sub are ignored; DeviceId comes from identity', async () => {
    await pushPositions(deps, SUB, {
      tripId: TRIP,
      points: points(12),
      deviceId: 'someone-elses-device',
      userId: 'someone-else',
      sub: 'someone-else',
    });

    const deviceIds = sentUpdates()
      .flat()
      .map((u) => u.DeviceId);
    expect(deviceIds).toHaveLength(12);
    expect(new Set(deviceIds)).toEqual(new Set([DEVICE]));
  });

  it.each([
    ['an AWSJSON string', JSON.stringify(points(2))],
    ['an array', points(2)],
  ])('accepts points as %s and sends [lng, lat], Date and accuracy', async (_, pts) => {
    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: pts });

    expect(result).toEqual({ accepted: 2, rejected: [] });
    expect(location.commandCalls(BatchUpdateDevicePositionCommand)[0].args[0].input).toEqual({
      TrackerName: 'path-tracker',
      Updates: [0, 1].map((i) => ({
        DeviceId: DEVICE,
        SampleTime: new Date(point(i).t),
        Position: [point(i).lng, point(i).lat],
        Accuracy: { Horizontal: 5 },
      })),
    });
  });

  it('rejects invalid points by index and still sends the valid ones', async () => {
    const pts = [
      point(0),
      { ...point(1), lat: 91 },
      { ...point(2), t: T0 + 2000 }, // epoch ms is valid
      { ...point(3), lng: -181 },
      { ...point(4), t: 'yesterday' },
      { ...point(5), accuracy: -1 },
      null,
      'not a point',
      { lat: 1, lng: 1 },
      { ...point(9), t: '1' }, // Date would parse it; not ISO-8601
      { ...point(10), lat: '28.6' },
    ];

    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: pts });

    expect(result).toEqual({
      accepted: 2,
      rejected: [1, 3, 4, 5, 6, 7, 8, 9, 10].map((index) => ({ index, code: 'VALIDATION_ERROR' })),
    });
    expect(
      sentUpdates()
        .flat()
        .map((u) => u.SampleTime),
    ).toEqual([new Date(T0), new Date(T0 + 2000)]);
  });

  it('rejects a point whose t repeats an earlier point in the same request', async () => {
    const pts = [point(0), point(1), { ...point(5), t: point(0).t }];

    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: pts });

    expect(result).toEqual({ accepted: 2, rejected: [{ index: 2, code: 'VALIDATION_ERROR' }] });
    expect(sentUpdates().flat()).toHaveLength(2);
  });

  it('maps an item ValidationError back to the original point index via SampleTime', async () => {
    const bad = new Date(point(11).t).getTime();
    location
      .on(BatchUpdateDevicePositionCommand)
      .callsFake((input: BatchUpdateDevicePositionCommandInput) => ({
        Errors: (input.Updates ?? [])
          .filter((u) => u.SampleTime?.getTime() === bad)
          .map((u) => ({
            DeviceId: u.DeviceId,
            SampleTime: u.SampleTime,
            Error: { Code: 'ValidationError', Message: RAW_AWS_MESSAGE },
          })),
      }));
    const pts = points(12);
    pts[1] = { ...pts[1], lat: 200 };

    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: pts });

    expect(sentUpdates().map((u) => u.length)).toEqual([10, 1]);
    expect(result).toEqual({
      accepted: 10,
      rejected: [
        { index: 1, code: 'VALIDATION_ERROR' },
        { index: 11, code: 'VALIDATION_ERROR' },
      ],
    });
  });

  it('an item ValidationError matching no sent point isolates the chunk point by point', async () => {
    const bad = T0 + 1000; // point 1
    location
      .on(BatchUpdateDevicePositionCommand)
      .callsFake((input: BatchUpdateDevicePositionCommandInput) => {
        const updates = input.Updates ?? [];
        if (updates.length > 1) {
          // The service reports a SampleTime we did not send: unmappable.
          return {
            Errors: [
              {
                DeviceId: DEVICE,
                SampleTime: new Date(T0 - 1),
                Error: { Code: 'ValidationError', Message: RAW_AWS_MESSAGE },
              },
            ],
          };
        }
        return updates[0]?.SampleTime?.getTime() === bad
          ? { Errors: [{ DeviceId: DEVICE, Error: { Code: 'ValidationError', Message: 'x' } }] }
          : { Errors: [] };
      });

    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: points(3) });

    expect(sentUpdates().map((u) => u.length)).toEqual([3, 1, 1, 1]);
    expect(result).toEqual({ accepted: 2, rejected: [{ index: 1, code: 'VALIDATION_ERROR' }] });
  });

  it('a chunk refused with ValidationException is re-sent point by point (review finding 1)', async () => {
    const bad = T0 + 15_000; // point 15 of 25
    location
      .on(BatchUpdateDevicePositionCommand)
      .callsFake((input: BatchUpdateDevicePositionCommandInput) => {
        if ((input.Updates ?? []).some((u) => u.SampleTime?.getTime() === bad)) {
          throw awsError('ValidationException');
        }
        return { Errors: [] };
      });

    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: points(25) });

    // chunk 0-9 ok, chunk 10-19 refused -> 10 single sends (one refused), chunk 20-24 still sent
    expect(sentUpdates().map((u) => u.length)).toEqual([10, 10, ...Array(10).fill(1), 5]);
    expect(result).toEqual({ accepted: 24, rejected: [{ index: 15, code: 'VALIDATION_ERROR' }] });
    expect(logged).toContainEqual({ awsError: 'ValidationException', chunk: 10 });
  });

  it('rejects by index an accuracy above the AWS limit without sending it', async () => {
    location.on(BatchUpdateDevicePositionCommand).resolves({ Errors: [] });
    const pts = points(3);
    pts[2] = { ...pts[2], accuracy: 2e7 };

    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: pts });

    expect(sentUpdates().flat()).toHaveLength(2);
    expect(result).toEqual({ accepted: 2, rejected: [{ index: 2, code: 'VALIDATION_ERROR' }] });
  });

  it('rejects by index a sample older than the 30-day history (it could never be read back)', async () => {
    location.on(BatchUpdateDevicePositionCommand).resolves({ Errors: [] });
    const pts = points(2);
    pts[0] = { ...pts[0], t: new Date(NOW.getTime() - 31 * DAY_MS).toISOString() };

    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: pts });

    expect(result).toEqual({ accepted: 1, rejected: [{ index: 0, code: 'VALIDATION_ERROR' }] });
  });

  it('an item ConflictError means the sample is already stored: counted as accepted', async () => {
    location.on(BatchUpdateDevicePositionCommand).resolves({
      Errors: [
        {
          DeviceId: DEVICE,
          SampleTime: new Date(T0),
          Error: { Code: 'ConflictError', Message: 'x' },
        },
      ],
    });

    const result = await pushPositions(deps, SUB, { tripId: TRIP, points: points(2) });

    expect(result).toEqual({ accepted: 2, rejected: [] });
  });

  it('logs AWS error names and item codes, never messages or coordinates', async () => {
    location.on(BatchUpdateDevicePositionCommand).rejects(awsError('ThrottlingException'));

    await pushPositions(deps, SUB, { tripId: TRIP, points: points(2) });

    expect(logged).toContainEqual({ awsError: 'ThrottlingException' });
    expect(JSON.stringify(logged)).not.toMatch(/arn:aws|28\.6|77\.2/);
  });

  it.each([
    ['ThrottlingError', 'RATE_LIMITED'],
    ['AccessDeniedError', 'FORBIDDEN'],
    ['InternalServerError', 'NETWORK_OFFLINE'],
    ['ResourceNotFoundError', 'NETWORK_OFFLINE'],
  ] as const)(
    'an item %s fails the whole call with %s so the client retries',
    async (itemCode, code) => {
      location.on(BatchUpdateDevicePositionCommand).resolves({
        Errors: [
          { DeviceId: DEVICE, SampleTime: new Date(T0), Error: { Code: itemCode, Message: 'x' } },
        ],
      });

      expectEnvelope(await pushPositions(deps, SUB, { tripId: TRIP, points: points(2) }), code);
    },
  );

  it.each([
    ['ThrottlingException', 'RATE_LIMITED'],
    ['AccessDeniedException', 'FORBIDDEN'],
    ['InternalServerException', 'NETWORK_OFFLINE'],
    ['TimeoutError', 'NETWORK_OFFLINE'],
  ])('a thrown %s maps to %s without leaking the AWS message', async (name, code) => {
    location.on(BatchUpdateDevicePositionCommand).rejects(awsError(name));

    expectEnvelope(await pushPositions(deps, SUB, { tripId: TRIP, points: points(2) }), code);
  });

  it.each(BAD_TRIP_IDS)(
    'refuses tripId %j with VALIDATION_ERROR and zero AWS calls',
    async (id) => {
      expectEnvelope(
        await pushPositions(deps, SUB, { tripId: id, points: points(2) }),
        'VALIDATION_ERROR',
      );
      expect(location.calls()).toHaveLength(0);
    },
  );

  it.each([
    ['not an array', { lat: 1, lng: 1 }],
    ['invalid JSON', '[{"lat":'],
    ['missing', undefined],
    ['over 1000 points', points(1001)],
  ])('refuses points that are %s with VALIDATION_ERROR and zero AWS calls', async (_, pts) => {
    expectEnvelope(
      await pushPositions(deps, SUB, { tripId: TRIP, points: pts }),
      'VALIDATION_ERROR',
    );
    expect(location.calls()).toHaveLength(0);
  });

  it('refuses non-object arguments with VALIDATION_ERROR', async () => {
    expectEnvelope(await pushPositions(deps, SUB, null), 'VALIDATION_ERROR');
    expect(location.calls()).toHaveLength(0);
  });
});

describe('getTripPath', () => {
  it('combines pages via NextToken, sorts by t and removes duplicates', async () => {
    location
      .on(GetDevicePositionHistoryCommand)
      .resolvesOnce({ DevicePositions: [position(2), position(0), position(1)], NextToken: 'p2' })
      .resolvesOnce({ DevicePositions: [position(1), position(3, null)] });

    const result = await getTripPath(deps, SUB, { tripId: TRIP }, NOW);

    expect(result).toEqual({
      points: [pathPoint(0), pathPoint(1), pathPoint(2), pathPoint(3, null)],
    });
    expect(historyInputs().map((i) => i.NextToken)).toEqual([undefined, 'p2']);
  });

  it('TC-06: defaults to the last 30 days with an explicit StartTimeInclusive, ignoring client device IDs', async () => {
    location.on(GetDevicePositionHistoryCommand).resolves({ DevicePositions: [] });

    await getTripPath(deps, SUB, { tripId: TRIP, deviceId: 'someone-elses-device' }, NOW);

    expect(historyInputs()).toEqual([
      {
        TrackerName: 'path-tracker',
        DeviceId: DEVICE,
        StartTimeInclusive: new Date(NOW.getTime() - 30 * DAY_MS),
        EndTimeExclusive: NOW,
        MaxResults: 100,
        NextToken: undefined,
      },
    ]);
  });

  it('passes the given from/to through', async () => {
    location.on(GetDevicePositionHistoryCommand).resolves({ DevicePositions: [] });
    const from = '2026-12-18T09:00:00.000Z';
    const to = '2026-12-18T11:00:00.000Z';

    await getTripPath(deps, SUB, { tripId: TRIP, from, to }, NOW);

    expect(historyInputs()[0]).toMatchObject({
      StartTimeInclusive: new Date(from),
      EndTimeExclusive: new Date(to),
    });
  });

  it.each([
    ['from equal to to', '2026-12-18T10:00:00Z', '2026-12-18T10:00:00Z'],
    ['from after to', '2026-12-18T11:00:00Z', '2026-12-18T10:00:00Z'],
    ['from after the default to (now)', '2026-12-19T00:00:00Z', null],
    ['from not ISO-8601', 'yesterday', null],
    ['to not a real date', null, '2026-13-01T00:00:00Z'],
  ])('refuses %s with VALIDATION_ERROR and zero AWS calls', async (_, from, to) => {
    expectEnvelope(
      await getTripPath(deps, SUB, { tripId: TRIP, from, to }, NOW),
      'VALIDATION_ERROR',
    );
    expect(location.calls()).toHaveLength(0);
  });

  it.each(BAD_TRIP_IDS)(
    'refuses tripId %j with VALIDATION_ERROR and zero AWS calls',
    async (id) => {
      expectEnvelope(await getTripPath(deps, SUB, { tripId: id }, NOW), 'VALIDATION_ERROR');
      expect(location.calls()).toHaveLength(0);
    },
  );

  it('returns no points for a device with no history (ResourceNotFoundException)', async () => {
    location.on(GetDevicePositionHistoryCommand).rejects(awsError('ResourceNotFoundException'));

    expect(await getTripPath(deps, SUB, { tripId: TRIP }, NOW)).toEqual({ points: [] });
  });

  it('maps throttling to RATE_LIMITED', async () => {
    location.on(GetDevicePositionHistoryCommand).rejects(awsError('ThrottlingException'));

    expectEnvelope(await getTripPath(deps, SUB, { tripId: TRIP }, NOW), 'RATE_LIMITED');
  });

  it('stops after 100 pages even if the service keeps returning NextToken', async () => {
    location
      .on(GetDevicePositionHistoryCommand)
      .resolves({ DevicePositions: [position(0)], NextToken: 'again' });

    expect(await getTripPath(deps, SUB, { tripId: TRIP }, NOW)).toEqual({ points: [pathPoint(0)] });
    expect(historyInputs()).toHaveLength(100);
  });
});
