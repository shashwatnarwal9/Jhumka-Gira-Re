// Shared contract fixtures (also read by the Dart tests) run through the real handler + logic with
// mocked S3 and Bedrock clients: the Lambda event in, exactly fixture.result out.
import { BedrockRuntimeClient, ConverseCommand } from '@aws-sdk/client-bedrock-runtime';
import {
  GetObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { mockClient } from 'aws-sdk-client-mock';
import { Readable } from 'node:stream';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import errorFixture from '../../../contracts/fixtures/error.json';
import fixture from '../../../contracts/fixtures/tag_fitcheck.json';
import { handler } from './handler';

vi.hoisted(() => {
  process.env.PHOTO_BUCKET = 'contract-bucket';
  process.env.TAGGING_PROVIDER = 'bedrock'; // the fixture's modelId is Nova Lite's
  process.env.BEDROCK_MODEL_ID = 'apac.amazon.nova-lite-v1:0';
  process.env.MAX_ITEMS = '25';
  process.env.MAX_TAGGINGS_PER_DAY = '2';
});

const s3 = mockClient(S3Client);
const bedrock = mockClient(BedrockRuntimeClient);
const log = vi.spyOn(console, 'log').mockImplementation(() => undefined);
const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46]);
const { items, skipped } = fixture.result;
const modelAnswer = (text: string) => ({
  output: { message: { role: 'assistant' as const, content: [{ text }] } },
});

/** The handler's one structured log line; no log line names an item. */
const loggedLine = () => {
  expect(log).toHaveBeenCalledTimes(1);
  const lines = JSON.stringify([...log.mock.calls, ...warn.mock.calls]);
  expect(lines).not.toMatch(/jhumka|watch|keys|t-shirt|jeans/);
  return JSON.parse(String(log.mock.calls[0][0])) as unknown;
};

beforeEach(() => {
  s3.reset();
  bedrock.reset();
  log.mockClear();
  warn.mockClear();
  s3.on(ListObjectsV2Command).resolves({ KeyCount: 0 });
  s3.on(GetObjectCommand).callsFake(() => ({
    Metadata: { 'owner-sub': fixture.event.identity.sub },
    ContentLength: JPEG.length,
    Body: Object.assign(Readable.from([JPEG]), {
      transformToByteArray: async () => JPEG,
      transformToString: async () => '',
      transformToWebStream: (): ReadableStream => {
        throw new Error('not used');
      },
    }),
  }));
  s3.on(PutObjectCommand).resolves({});
  bedrock
    .on(ConverseCommand)
    .resolves(modelAnswer(`\`\`\`json\n${JSON.stringify({ items, skipped })}\n\`\`\``));
});

describe('tag-fitcheck handler with the contract fixtures', () => {
  it('tag_fitcheck.json returns fixture.result', async () => {
    expect(await handler(fixture.event)).toEqual(fixture.result);
    const { fitcheckPhotoKey, itemPhotoKeys } = fixture.event.arguments;
    expect(s3.commandCalls(GetObjectCommand).map((c) => c.args[0].input.Key)).toEqual([
      fitcheckPhotoKey,
      ...itemPhotoKeys,
    ]);
    expect(bedrock.commandCalls(ConverseCommand)).toHaveLength(1);
    expect(s3.commandCalls(PutObjectCommand)[0].args[0].input.Key).toBe(
      `tagging-ledger/${fixture.event.identity.sub}/${fixture.event.arguments.tripId}.json`,
    );
    expect(loggedLine()).toMatchObject({ op: 'tagFitcheck', items: 3, skipped: 2 });
  });

  it('error.json: an answer that is invalid twice returns fixture.result (TAGGING_INVALID_OUTPUT)', async () => {
    bedrock.on(ConverseCommand).resolves(modelAnswer('Sorry, I cannot see any items.'));

    expect(await handler(fixture.event)).toEqual(errorFixture.result);
    expect(bedrock.commandCalls(ConverseCommand)).toHaveLength(2);
    expect(loggedLine()).toMatchObject({ op: 'tagFitcheck', code: 'TAGGING_INVALID_OUTPUT' });
  });

  it('routes a direct AppSync event (info.fieldName)', async () => {
    const { fieldName, ...rest } = fixture.event;

    expect(await handler({ ...rest, info: { fieldName } })).toEqual(fixture.result);
  });

  it('refuses an event without identity with AUTH_REQUIRED and zero AWS calls', async () => {
    expect(await handler({ ...fixture.event, identity: undefined })).toEqual({
      error: { code: 'AUTH_REQUIRED', message: expect.any(String) },
    });
    expect(s3.calls()).toHaveLength(0);
    expect(bedrock.calls()).toHaveLength(0);
    expect(loggedLine()).toMatchObject({ op: 'tagFitcheck', code: 'AUTH_REQUIRED' });
  });

  it('refuses an unknown operation with VALIDATION_ERROR and zero AWS calls', async () => {
    expect(await handler({ ...fixture.event, fieldName: 'tagEverything' })).toEqual({
      error: { code: 'VALIDATION_ERROR', message: expect.any(String) },
    });
    expect(s3.calls()).toHaveLength(0);
    expect(bedrock.calls()).toHaveLength(0);
  });

  it('ignores a client-supplied sub: ownership is checked against identity.sub', async () => {
    const event = {
      ...fixture.event,
      identity: { sub: '22222222-aaaa-4bbb-8ccc-000000000002', username: 'user-b' },
      arguments: { ...fixture.event.arguments, sub: fixture.event.identity.sub },
    };

    expect(await handler(event)).toEqual({
      error: { code: 'VALIDATION_ERROR', message: 'A photo is not available.' },
    });
    expect(bedrock.calls()).toHaveLength(0);
  });

  it('applies the daily cap from MAX_TAGGINGS_PER_DAY: RATE_LIMITED with zero Converse calls', async () => {
    const prefix = `tagging-ledger/${fixture.event.identity.sub}/`;
    s3.on(ListObjectsV2Command).resolves({
      KeyCount: 2,
      Contents: ['a', 'b'].map((trip) => ({
        Key: `${prefix}${trip}.json`,
        LastModified: new Date(),
      })),
    });

    expect(await handler(fixture.event)).toEqual({
      error: { code: 'RATE_LIMITED', message: expect.any(String) },
    });
    expect(bedrock.calls()).toHaveLength(0);
  });
});
