// Shared contract fixtures (also read by the Dart tests) run through the real handler, logic and
// DynamoDB adapter, with the document client mocked by an in-memory table seeded from fixture.rows.
import {
  DynamoDBDocumentClient,
  GetCommand,
  PutCommand,
  QueryCommand,
  TransactWriteCommand,
} from '@aws-sdk/lib-dynamodb';
import { mockClient } from 'aws-sdk-client-mock';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import shareFixture from '../../../contracts/fixtures/get_share.json';
import socialFixture from '../../../contracts/fixtures/get_social.json';
import shareLostFixture from '../../../contracts/fixtures/share_lost.json';
import { handler } from './handler';

vi.hoisted(() => {
  process.env.SOCIAL_TABLE = 'contract-social';
});
vi.mock('node:crypto', async (original) => ({
  ...(await original<typeof import('node:crypto')>()),
  randomUUID: () => '5b0c6a1e-3d2f-4e8a-9b7c-1a2b3c4d5e6f',
}));
vi.useFakeTimers({ toFake: ['Date'] });

type Row = Record<string, unknown> & { pk: string; sk: string };
const ddb = mockClient(DynamoDBDocumentClient);
const log = vi.spyOn(console, 'log').mockImplementation(() => undefined);
let table = new Map<string, Row>();
const id = (k: { pk: unknown; sk: unknown }) => `${String(k.pk)}|${String(k.sk)}`;

/** Answers the four commands db.ts sends, from [rows]. */
const seed = (rows: Row[]) => {
  table = new Map(rows.map((r) => [id(r), structuredClone(r)]));
  ddb.on(GetCommand).callsFake(({ Key }) => ({ Item: table.get(id(Key)) }));
  ddb.on(QueryCommand).callsFake(({ ExpressionAttributeValues: v }) => ({
    Items: [...table.values()]
      .filter((r) => r.pk === v[':pk'] && r.sk.startsWith(String(v[':p'] ?? '')))
      .sort((a, b) => (a.sk < b.sk ? -1 : 1)),
  }));
  ddb.on(TransactWriteCommand).callsFake(({ TransactItems }) => {
    for (const t of TransactItems) {
      if (t.Put) table.set(id(t.Put.Item), t.Put.Item);
      if (t.Delete) table.delete(id(t.Delete.Key));
    }
    return {};
  });
  ddb.on(PutCommand).callsFake(({ Item }) => {
    table.set(id(Item), Item);
    return {};
  });
};

/** The handler's one structured log line: no positions, names or message text. */
const loggedLine = () => {
  expect(log).toHaveBeenCalledTimes(1);
  const line = String(log.mock.calls[0][0]);
  expect(line).not.toMatch(/28\.6|77\.2|Riya|Asha|Shop Y|jhumka/);
  return JSON.parse(line) as unknown;
};

beforeEach(() => {
  ddb.reset();
  log.mockClear();
  vi.setSystemTime(new Date('2026-12-19T12:00:00.000Z'));
});

describe('social handler with the contract fixtures', () => {
  it('get_social.json returns fixture.result (an INCOMING edge never shows a position)', async () => {
    seed(socialFixture.rows);
    expect(await handler(socialFixture.event)).toEqual(socialFixture.result);
    expect(loggedLine()).toEqual({ op: 'getSocial', ms: expect.any(Number) });
  });

  it('get_share.json returns fixture.result for the friend it was shared with', async () => {
    seed(shareFixture.rows);
    expect(await handler(shareFixture.event)).toEqual(shareFixture.result);
    loggedLine();
  });

  it.each([
    ['AWSJSON string snapshot', shareLostFixture.event],
    ['object snapshot', shareLostFixture.eventObjectForm],
  ])('share_lost.json with %s returns fixture.result', async (_, event) => {
    seed(shareLostFixture.rows);
    expect(await handler(event)).toEqual(shareLostFixture.result);
    const stored = table.get('SHARE#5b0c6a1e-3d2f-4e8a-9b7c-1a2b3c4d5e6f|SHARE');
    expect(JSON.parse(String(stored?.snapshot))).toEqual(
      shareLostFixture.eventObjectForm.arguments.snapshot,
    );
    expect(ddb.commandCalls(TransactWriteCommand)).toHaveLength(1);
    loggedLine();
  });

  it('refuses an event without identity with AUTH_REQUIRED and zero table calls', async () => {
    seed(socialFixture.rows);
    expect(await handler({ ...socialFixture.event, identity: undefined })).toEqual({
      error: { code: 'AUTH_REQUIRED', message: expect.any(String) },
    });
    expect(ddb.calls()).toHaveLength(0);
    expect(loggedLine()).toMatchObject({ op: 'getSocial', code: 'AUTH_REQUIRED' });
  });

  it.each(['deleteEverything', 'toString', 'constructor'])(
    'refuses the unknown operation %s with VALIDATION_ERROR',
    async (fieldName) => {
      seed(socialFixture.rows);
      expect(await handler({ ...socialFixture.event, fieldName })).toEqual({
        error: { code: 'VALIDATION_ERROR', message: expect.any(String) },
      });
      expect(ddb.calls()).toHaveLength(0);
    },
  );

  it('refuses get_share.json for a third user with FORBIDDEN and no snapshot', async () => {
    seed(shareFixture.rows);
    const outsider = {
      ...shareFixture.event,
      identity: { sub: '33333333-cccc-4ddd-8eee-000000000003' },
    };
    const result = await handler(outsider);
    expect(result).toEqual({ error: { code: 'FORBIDDEN', message: expect.any(String) } });
    expect(JSON.stringify(result)).not.toMatch(/Shop Y|28\.6/);
  });

  it('maps DynamoDB throttling to RATE_LIMITED without the AWS message', async () => {
    const throttled = Object.assign(new Error('Rate of requests exceeds the allowed throughput.'), {
      name: 'ProvisionedThroughputExceededException',
    });
    ddb.on(QueryCommand).rejects(throttled);
    const result = await handler(socialFixture.event);
    expect(result).toEqual({ error: { code: 'RATE_LIMITED', message: expect.any(String) } });
    expect(JSON.stringify(result)).not.toContain('throughput');
    expect(loggedLine()).toMatchObject({
      code: 'RATE_LIMITED',
      awsError: 'ProvisionedThroughputExceededException',
    });
  });
});
