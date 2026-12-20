import { BatchDeleteDevicePositionHistoryCommand, LocationClient } from '@aws-sdk/client-location';
import { ListObjectsV2Command, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { mockClient } from 'aws-sdk-client-mock';
import { beforeEach, describe, expect, it } from 'vitest';
import { deleteTripData } from './delete';

const location = mockClient(LocationClient);
const s3 = mockClient(S3Client);
const logged: Record<string, unknown>[] = [];
const deps = {
  location: new LocationClient({ region: 'ap-south-1' }),
  trackerName: 'path-tracker',
  now: () => new Date('2026-12-18T12:00:00.000Z'),
  log: (fields: Record<string, unknown>) => logged.push(fields),
  s3: new S3Client({ region: 'ap-south-1' }),
  bucket: 'photos',
};

const SUB = '11111111-aaaa-4bbb-8ccc-000000000001';
const TRIP = '0b6e2b9e-7f1c-4c1a-9d6f-2f1d3c4b5a60';
const DEVICE = `${SUB}_${TRIP}`;
const LEDGER = `tagging-ledger/${SUB}/${TRIP}.json`;
const RAW_AWS_MESSAGE = 'User arn:aws:iam::123:role/x is not authorized on tracker/secret';
const awsError = (name: string) => Object.assign(new Error(RAW_AWS_MESSAGE), { name });

const deletedDevices = () =>
  location
    .commandCalls(BatchDeleteDevicePositionHistoryCommand)
    .map((c) => c.args[0].input.DeviceIds);
const ledgerWrites = () => s3.commandCalls(PutObjectCommand).map((c) => c.args[0].input);
const expectEnvelope = (result: unknown, code: string) => {
  expect(result).toEqual({ error: { code, message: expect.any(String) } });
  expect(JSON.stringify(result)).not.toContain('arn:aws');
};

beforeEach(() => {
  location.reset();
  s3.reset();
  logged.length = 0;
  location.on(BatchDeleteDevicePositionHistoryCommand).resolves({ Errors: [] });
  s3.on(ListObjectsV2Command).resolves({ Contents: [{ Key: LEDGER }] });
  s3.on(PutObjectCommand).resolves({});
});

describe('deleteTripData (FR-2.5, BR-8)', () => {
  it("TC-19 deletes the trip's tracker history and the item names in its ledger entry", async () => {
    const result = await deleteTripData(deps, SUB, { tripId: TRIP });

    expect(result).toEqual({ deleted: { history: true, ledger: true } });
    expect(deletedDevices()).toEqual([[DEVICE]]);
    expect(ledgerWrites()).toEqual([
      expect.objectContaining({ Bucket: 'photos', Key: LEDGER, Body: '{"status":"deleted"}' }),
    ]);
    expect(s3.commandCalls(ListObjectsV2Command)[0].args[0].input).toEqual({
      Bucket: 'photos',
      Prefix: LEDGER,
      MaxKeys: 1,
    });
  });

  it('TC-06 ignores device and user ids sent by the client', async () => {
    await deleteTripData(deps, SUB, {
      tripId: TRIP,
      deviceId: 'someone-else_trip',
      sub: 'someone-else',
      userId: 'someone-else',
    });

    expect(deletedDevices()).toEqual([[DEVICE]]);
    expect(ledgerWrites().map((w) => w.Key)).toEqual([LEDGER]);
  });

  it('a trip that was never tagged has no ledger entry to write over', async () => {
    s3.on(ListObjectsV2Command).resolves({ KeyCount: 0 });

    const result = await deleteTripData(deps, SUB, { tripId: TRIP });

    expect(result).toEqual({ deleted: { history: true, ledger: false } });
    expect(ledgerWrites()).toEqual([]);
  });

  it('a device that never reported has nothing to delete, which is not an error', async () => {
    location.on(BatchDeleteDevicePositionHistoryCommand).resolves({
      Errors: [{ DeviceId: DEVICE, Error: { Code: 'ResourceNotFoundError', Message: 'none' } }],
    });

    const result = await deleteTripData(deps, SUB, { tripId: TRIP });

    expect(result).toEqual({ deleted: { history: true, ledger: true } });
  });

  it.each(['../x', '', 'x'.repeat(64), 'a_b', 42, undefined])(
    'refuses tripId %s with VALIDATION_ERROR and no AWS call',
    async (tripId) => {
      const result = await deleteTripData(deps, SUB, { tripId });

      expectEnvelope(result, 'VALIDATION_ERROR');
      expect(location.calls()).toHaveLength(0);
      expect(s3.calls()).toHaveLength(0);
    },
  );

  it('a throttled history delete is RATE_LIMITED and leaves the ledger alone (retry later)', async () => {
    location.on(BatchDeleteDevicePositionHistoryCommand).resolves({
      Errors: [{ DeviceId: DEVICE, Error: { Code: 'ThrottlingError', Message: RAW_AWS_MESSAGE } }],
    });

    const result = await deleteTripData(deps, SUB, { tripId: TRIP });

    expectEnvelope(result, 'RATE_LIMITED');
    expect(s3.calls()).toHaveLength(0);
  });

  it('AWS failures never leak their messages', async () => {
    location.on(BatchDeleteDevicePositionHistoryCommand).rejects(awsError('AccessDeniedException'));
    expectEnvelope(await deleteTripData(deps, SUB, { tripId: TRIP }), 'FORBIDDEN');

    location.on(BatchDeleteDevicePositionHistoryCommand).resolves({ Errors: [] });
    s3.on(PutObjectCommand).rejects(awsError('InternalError'));
    expectEnvelope(await deleteTripData(deps, SUB, { tripId: TRIP }), 'NETWORK_OFFLINE');
    expect(JSON.stringify(logged)).not.toContain('arn:aws');
  });
});
