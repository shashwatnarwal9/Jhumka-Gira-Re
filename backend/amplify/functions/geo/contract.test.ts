// Shared contract fixtures (also read by the Dart tests) run through the real handler + logic with a
// mocked Location client: the Lambda event shapes in, exactly fixture.result out.
import {
  BatchDeleteDevicePositionHistoryCommand,
  BatchUpdateDevicePositionCommand,
  GetDevicePositionHistoryCommand,
  LocationClient,
} from '@aws-sdk/client-location';
import { ListObjectsV2Command, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { GeoPlacesClient, SearchNearbyCommand } from '@aws-sdk/client-geo-places';
import { mockClient } from 'aws-sdk-client-mock';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import deleteFixture from '../../../contracts/fixtures/delete_trip_data.json';
import placesFixture from '../../../contracts/fixtures/find_places_along.json';
import getFixture from '../../../contracts/fixtures/get_trip_path.json';
import pushFixture from '../../../contracts/fixtures/push_positions.json';
import { handler } from './handler';

vi.hoisted(() => {
  process.env.TRACKER_NAME = 'contract-tracker';
  process.env.PHOTO_BUCKET = 'contract-photos';
});
// The fixture points are from 2026-12-18; points older than the tracker's 30-day history are
// rejected, so pin "now" for the handler's clock.
vi.useFakeTimers({ toFake: ['Date'] });
vi.setSystemTime(new Date('2026-12-18T12:00:00.000Z'));

const location = mockClient(LocationClient);
const placesMock = mockClient(GeoPlacesClient);
const s3 = mockClient(S3Client);
const log = vi.spyOn(console, 'log').mockImplementation(() => undefined);
const DEVICE = `${pushFixture.event.identity.sub}_${pushFixture.event.arguments.tripId}`;

/** The handler's one structured log line, checked for coordinates. */
const loggedLine = () => {
  expect(log).toHaveBeenCalledTimes(1);
  const line = String(log.mock.calls[0][0]);
  expect(line).not.toMatch(/28\.63|77\.21/);
  return JSON.parse(line) as unknown;
};

beforeEach(() => {
  location.reset();
  placesMock.reset();
  s3.reset();
  log.mockClear();
});

describe('geo handler with the contract fixtures', () => {
  it.each([
    ['AWSJSON string points', pushFixture.event],
    ['object points', pushFixture.eventObjectForm],
  ])('push_positions.json with %s returns fixture.result', async (_, event) => {
    location.on(BatchUpdateDevicePositionCommand).resolves({ Errors: [] });

    expect(await handler(event)).toEqual(pushFixture.result);
    const updates = location
      .commandCalls(BatchUpdateDevicePositionCommand)
      .flatMap((call) => call.args[0].input.Updates ?? []);
    expect(updates.map((u) => u.DeviceId)).toEqual([DEVICE, DEVICE]);
    expect(loggedLine()).toMatchObject({ op: 'pushPositions', accepted: 2, rejected: 0 });
  });

  it('get_trip_path.json returns fixture.result', async () => {
    location.on(GetDevicePositionHistoryCommand).resolves({
      DevicePositions: getFixture.result.points
        .map((p) => ({
          DeviceId: DEVICE,
          SampleTime: new Date(p.t),
          ReceivedTime: new Date(p.t),
          Position: [p.lng, p.lat],
          Accuracy: { Horizontal: p.accuracy },
        }))
        .reverse(),
    });

    expect(await handler(getFixture.event)).toEqual(getFixture.result);
    expect(loggedLine()).toMatchObject({ op: 'getTripPath', points: 2 });
  });

  it('find_places_along.json (AWSJSON sample points) returns fixture.result', async () => {
    placesMock.on(SearchNearbyCommand).resolves({
      ResultItems: placesFixture.result.places.map((p) => ({
        PlaceId: p.placeId,
        PlaceType: 'PointOfInterest',
        Title: p.title,
        Address: { Label: p.address },
        Position: [p.lng, p.lat],
        Categories: p.categories.map((name) => ({ Id: name, Name: name })),
        Contacts: p.phone === null ? undefined : { Phones: [{ Value: p.phone }] },
      })),
    });

    expect(await handler(placesFixture.event)).toEqual(placesFixture.result);
    expect(placesMock.commandCalls(SearchNearbyCommand)).toHaveLength(2);
    expect(loggedLine()).toMatchObject({ op: 'findPlacesAlong', places: 2 });
  });

  it('delete_trip_data.json returns fixture.result', async () => {
    const { sub } = deleteFixture.event.identity;
    const { tripId } = deleteFixture.event.arguments;
    const ledger = `tagging-ledger/${sub}/${tripId}.json`;
    location.on(BatchDeleteDevicePositionHistoryCommand).resolves({ Errors: [] });
    s3.on(ListObjectsV2Command).resolves({ Contents: [{ Key: ledger }] });
    s3.on(PutObjectCommand).resolves({});

    expect(await handler(deleteFixture.event)).toEqual(deleteFixture.result);
    expect(
      location.commandCalls(BatchDeleteDevicePositionHistoryCommand)[0].args[0].input.DeviceIds,
    ).toEqual([DEVICE]);
    expect(s3.commandCalls(PutObjectCommand)[0].args[0].input.Bucket).toBe('contract-photos');
    expect(loggedLine()).toMatchObject({ op: 'deleteTripData', history: true, ledger: true });
  });

  it('refuses an event without identity with AUTH_REQUIRED and zero AWS calls', async () => {
    expect(await handler({ ...pushFixture.event, identity: undefined })).toEqual({
      error: { code: 'AUTH_REQUIRED', message: expect.any(String) },
    });
    expect(location.calls()).toHaveLength(0);
    expect(loggedLine()).toMatchObject({ op: 'pushPositions', code: 'AUTH_REQUIRED' });
  });

  it('refuses an unknown operation with VALIDATION_ERROR', async () => {
    expect(await handler({ ...pushFixture.event, fieldName: 'deleteEverything' })).toEqual({
      error: { code: 'VALIDATION_ERROR', message: expect.any(String) },
    });
    expect(location.calls()).toHaveLength(0);
  });
});
