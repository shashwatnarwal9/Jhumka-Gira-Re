import {
  BedrockRuntimeClient,
  ConverseCommand,
  type ConverseCommandOutput,
} from '@aws-sdk/client-bedrock-runtime';
import {
  DeleteObjectCommand,
  GetObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  S3Client,
  type DeleteObjectCommandInput,
  type GetObjectCommandInput,
  type GetObjectCommandOutput,
  type ListObjectsV2CommandInput,
  type PutObjectCommandInput,
} from '@aws-sdk/client-s3';
import { mockClient } from 'aws-sdk-client-mock';
import { Readable } from 'node:stream';
import { beforeEach, describe, expect, it } from 'vitest';
import { ALLOWED_CATEGORIES } from '../../shared/categories';
import { MAX_IMAGE_BYTES, firstJsonObject, tagFitcheck, type TagResult } from './logic';

const s3 = mockClient(S3Client);
const bedrock = mockClient(BedrockRuntimeClient);
const logged: Record<string, unknown>[] = [];
const NOW = new Date('2026-12-18T09:00:00.000Z');
const HOUR = 60 * 60 * 1000;
const MODEL = 'apac.amazon.nova-lite-v1:0';
const BUCKET = 'photo-bucket';
const deps = {
  s3: new S3Client({ region: 'ap-south-1' }),
  bedrock: new BedrockRuntimeClient({ region: 'ap-south-1' }),
  bucket: BUCKET,
  modelId: MODEL,
  maxItems: 25,
  maxPerDay: 20,
  now: () => NOW,
  log: (fields: Record<string, unknown>) => logged.push(fields),
};

const SUB = '11111111-aaaa-4bbb-8ccc-000000000001';
const OTHER_SUB = '22222222-aaaa-4bbb-8ccc-000000000002';
const IDENTITY = 'ap-south-1:4c1b0d2e-0000-4000-8000-00000000000a';
const TRIP = '0b6e2b9e-7f1c-4c1a-9d6f-2f1d3c4b5a60';
const PREFIX = `tagging-ledger/${SUB}/`;
const LEDGER = `${PREFIX}${TRIP}.json`;
const RAW_AWS_MESSAGE = 'User arn:aws:iam::123:role/x is not authorized on bucket/secret';

const key = (file: string, trip = TRIP) => `fitchecks/${IDENTITY}/${trip}/${file}`;
const FITCHECK = key('fitcheck.jpg');
const ITEM = key('item-1.png');
const KEYS = [FITCHECK, ITEM];
const ARGS = { tripId: TRIP, fitcheckPhotoKey: FITCHECK, itemPhotoKeys: [ITEM] };

/** [head] (bytes or latin1 text) padded with zeros to [size]. */
const bytes = (head: number[] | string, size = 64) => {
  const data = new Uint8Array(size);
  data.set(typeof head === 'string' ? Buffer.from(head, 'latin1') : head);
  return data;
};
const JPEG = bytes([0xff, 0xd8, 0xff, 0xe0]);
const PNG = bytes([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
const WEBP = bytes('RIFF\x24\x00\x00\x00WEBPVP8 ');
const GIF = bytes('GIF89a');

/** An object body as the SDK returns it in Node: a Readable with the SDK stream mixin. */
const body = (data: Uint8Array) =>
  Object.assign(Readable.from([data]), {
    transformToByteArray: async () => data,
    transformToString: async () => Buffer.from(data).toString(),
    transformToWebStream: (): ReadableStream => {
      throw new Error('not used');
    },
  });
const photo = (data: Uint8Array, owner: string | null = SUB): Partial<GetObjectCommandOutput> => ({
  Metadata: owner === null ? {} : { 'owner-sub': owner },
  ContentLength: data.length,
  Body: body(data),
});

const answer = (text: string): Partial<ConverseCommandOutput> => ({
  output: { message: { role: 'assistant', content: [{ text }] } },
  stopReason: 'end_turn',
});
const json = (value: unknown) => answer(JSON.stringify(value));
const item = (fields: Record<string, unknown> = {}) => ({
  name: 'silver jhumka, left ear',
  category: 'EARRINGS',
  description: 'silver dome jhumka with small bells',
  wornOn: 'left ear',
  sourcePhotoIndexes: [0],
  confidence: 0.9,
  ...fields,
});

const run = (args: unknown = ARGS) => tagFitcheck(deps, SUB, args);
/** A successful result; fails the test with the error code otherwise. */
const tagged = async (args: unknown = ARGS): Promise<TagResult> => {
  const result = await run(args);
  if ('error' in result) throw new Error(`unexpected ${result.error.code}`);
  return result;
};
const converseInputs = () => bedrock.commandCalls(ConverseCommand).map((c) => c.args[0].input);
const ledgerPuts = () => s3.commandCalls(PutObjectCommand).map((c) => c.args[0].input);
const deletes = () => s3.commandCalls(DeleteObjectCommand).map((c) => c.args[0].input);
const keysRead = () => s3.commandCalls(GetObjectCommand).map((c) => c.args[0].input.Key);
const awsError = (name: string) => Object.assign(new Error(RAW_AWS_MESSAGE), { name });
const expectEnvelope = (result: unknown, code: string) => {
  expect(result).toEqual({ error: { code, message: expect.any(String) } });
  expect(JSON.stringify(result)).not.toMatch(/arn:aws|secret/);
};
const expectNoAwsCalls = () => {
  expect(s3.calls()).toHaveLength(0);
  expect(bedrock.calls()).toHaveLength(0);
};

let stored: Record<string, Partial<GetObjectCommandOutput>>;
/** The tagging ledger as S3 keeps it: key → JSON body and LastModified. */
const ledger = new Map<string, { body: string; at: Date }>();
const seed = (ledgerKey: string, value: unknown, at = NOW) =>
  ledger.set(ledgerKey, { body: JSON.stringify(value), at });
const ledgerEntry = (): unknown => JSON.parse(ledger.get(LEDGER)?.body ?? 'null');

// The S3 behaviour the ledger relies on: prefix listing, If-None-Match "*" create, overwrite, delete.
const listObjects = (input: ListObjectsV2CommandInput) => {
  const Contents = [...ledger]
    .filter(([Key]) => Key.startsWith(input.Prefix ?? ''))
    .map(([Key, { at }]) => ({ Key, LastModified: at }));
  return { KeyCount: Contents.length, Contents };
};
const getObject = (input: GetObjectCommandInput) => {
  const entry = ledger.get(input.Key ?? '');
  if (entry) return { Body: body(Buffer.from(entry.body)) };
  const object = stored[input.Key ?? ''];
  if (!object) throw awsError('NoSuchKey');
  return object;
};
const putObject = (input: PutObjectCommandInput) => {
  const ledgerKey = input.Key ?? '';
  if (input.IfNoneMatch === '*' && ledger.has(ledgerKey)) throw awsError('PreconditionFailed');
  ledger.set(ledgerKey, { body: String(input.Body), at: NOW });
  return {};
};
const deleteObject = (input: DeleteObjectCommandInput) => {
  ledger.delete(input.Key ?? '');
  return {};
};

beforeEach(() => {
  logged.length = 0;
  s3.reset();
  bedrock.reset();
  ledger.clear();
  stored = { [FITCHECK]: photo(JPEG), [ITEM]: photo(PNG) };
  s3.on(ListObjectsV2Command).callsFake(listObjects);
  s3.on(GetObjectCommand).callsFake(getObject);
  s3.on(PutObjectCommand).callsFake(putObject);
  s3.on(DeleteObjectCommand).callsFake(deleteObject);
  bedrock.on(ConverseCommand).resolves(json({ items: [item()], skipped: [] }));
});

describe('firstJsonObject', () => {
  it.each([
    ['a bare object', '{"a":1}', { a: 1 }],
    ['prose before and after', 'Sure! {"a":1} Hope that helps.', { a: 1 }],
    ['a markdown code fence', '```json\n{"a":{"b":[1,2]}}\n```', { a: { b: [1, 2] } }],
    ['braces and escaped quotes inside strings', '{"a":"x } \\" {"}', { a: 'x } " {' }],
    ['a brace pair in the prose before it', 'Use {curly} braces: {"a":1}', { a: 1 }],
  ])('TC-07: extracts the object from %s', (_, text, expected) => {
    expect(firstJsonObject(text)).toEqual(expected);
  });

  it.each(['', 'no json here', '{"a":', '{"a" 1}', '}{', '[1, 2]'])(
    'finds no object in %j',
    (text) => {
      expect(firstJsonObject(text)).toBeUndefined();
    },
  );
});

describe('tagFitcheck: success', () => {
  it('TC-07: a JSON answer wrapped in prose and a markdown code fence is parsed', async () => {
    const text = JSON.stringify({ items: [item()], skipped: [] }, null, 2);
    bedrock
      .on(ConverseCommand)
      .resolves(answer(`Here is what I see {in the photos}:\n\`\`\`json\n${text}\n\`\`\`\nDone.`));

    expect(await run()).toEqual({ items: [item()], skipped: [], modelId: MODEL });
    expect(converseInputs()).toHaveLength(1);
  });

  it('sends ONE Converse request: modelId, temperature 0, 4096 tokens, system prompt, labelled photos in order, then the instruction', async () => {
    const third = key('item-2.jpg');
    stored[third] = photo(JPEG);

    await tagged({ ...ARGS, itemPhotoKeys: [ITEM, third] });

    expect(converseInputs()).toHaveLength(1);
    const [input] = converseInputs();
    expect(input).toMatchObject({
      modelId: MODEL,
      inferenceConfig: { temperature: 0, maxTokens: 4096 },
      system: [{ text: expect.stringMatching(/JSON/) }],
    });
    expect(input.messages).toHaveLength(1);
    expect(input.messages?.[0].role).toBe('user');
    const content = input.messages?.[0].content ?? [];
    expect(content).toHaveLength(7);
    expect(content.slice(0, 6)).toEqual([
      { text: 'photo 0 (full fitcheck)' },
      { image: { format: 'jpeg', source: { bytes: JPEG } } },
      { text: 'photo 1 (item photo)' },
      { image: { format: 'png', source: { bytes: PNG } } },
      { text: 'photo 2 (item photo)' },
      { image: { format: 'jpeg', source: { bytes: JPEG } } },
    ]);
    const instruction = content[6].text ?? '';
    for (const category of ALLOWED_CATEGORIES) expect(instruction).toContain(category);
    expect(instruction).toContain(
      'Do NOT list clothing, footwear, phones, earbuds or smartwatches',
    );
    expect(instruction).toMatch(/skipped.*CLOTHING.*FOOTWEAR.*PHONE.*SELF_TRACKED_DEVICE/s);
    expect(instruction).toContain('"silver jhumka, left ear", not "earring"');
    expect(instruction).toMatch(/ALL the photo indexes/);
    expect(instruction).toMatch(/JSON ONLY/);
    expect(instruction).toMatch(/compact JSON on a single line/i);
    expect(s3.commandCalls(GetObjectCommand).map((c) => c.args[0].input)).toEqual(
      [FITCHECK, ITEM, third].map((Key) => ({ Bucket: BUCKET, Key })),
    );
  });

  it.each([
    ['JPEG', JPEG, 'jpeg'],
    ['PNG', PNG, 'png'],
    ['WebP', WEBP, 'webp'],
    ['GIF', GIF, 'gif'],
  ])('detects %s from its magic bytes', async (_, data, format) => {
    stored[FITCHECK] = photo(data);

    await tagged({ tripId: TRIP, fitcheckPhotoKey: FITCHECK });

    expect(converseInputs()[0].messages?.[0].content?.[1]).toEqual({
      image: { format, source: { bytes: data } },
    });
  });

  // Wrapped in tuples: a bare [] would be spread into zero arguments.
  it.each([[undefined], [null], [[]]])(
    'itemPhotoKeys %j means the fitcheck photo alone',
    async (itemPhotoKeys: unknown) => {
      await tagged({ tripId: TRIP, fitcheckPhotoKey: FITCHECK, itemPhotoKeys });

      expect(s3.commandCalls(GetObjectCommand)).toHaveLength(1);
      expect(converseInputs()[0].messages?.[0].content).toHaveLength(3);
    },
  );

  it('accepts a photo of exactly 3.75 MB', async () => {
    stored[ITEM] = photo(bytes([0xff, 0xd8, 0xff], MAX_IMAGE_BYTES));

    await tagged();

    expect(MAX_IMAGE_BYTES).toBe(3_750_000);
  });

  it('TC-23: a watch seen in the fitcheck and an item photo stays ONE item with both photo indexes', async () => {
    const watch = item({
      name: 'steel analog watch',
      category: 'WATCH',
      sourcePhotoIndexes: [0, 1],
    });
    bedrock.on(ConverseCommand).resolves(json({ items: [watch], skipped: [] }));

    expect((await tagged()).items).toEqual([watch]);
  });

  it('reserves the trip (If-None-Match "*", pending, photo keys), lists only the caller\'s ledger prefix, then overwrites the entry with done, counts and the result', async () => {
    bedrock.on(ConverseCommand).resolves(
      json({
        items: [item(), item({ name: 'black phone', category: 'PHONE' })],
        skipped: [{ name: 'white t-shirt', category: 'CLOTHING' }],
      }),
    );

    const result = await tagged();

    expect(s3.commandCalls(ListObjectsV2Command).map((c) => c.args[0].input)).toEqual([
      { Bucket: BUCKET, Prefix: PREFIX, MaxKeys: 1000 },
    ]);
    expect(ledgerPuts()).toHaveLength(2);
    const [reserve, done] = ledgerPuts();
    expect(reserve).toMatchObject({
      Bucket: BUCKET,
      Key: LEDGER,
      IfNoneMatch: '*',
      ContentType: 'application/json',
    });
    expect(JSON.parse(String(reserve.Body))).toEqual({
      status: 'pending',
      tripId: TRIP,
      at: NOW.toISOString(),
      keys: KEYS,
    });
    expect(done).toMatchObject({ Bucket: BUCKET, Key: LEDGER, ContentType: 'application/json' });
    expect(done.IfNoneMatch).toBeUndefined();
    expect(JSON.parse(String(done.Body))).toEqual({
      status: 'done',
      tripId: TRIP,
      at: NOW.toISOString(),
      keys: KEYS,
      modelId: MODEL,
      itemCount: 1,
      skippedCount: 2,
      result,
    });
    expect(deletes()).toHaveLength(0);
  });

  it('fills optional fields (description/wornOn "", confidence 0.5), trims names and upper-cases categories', async () => {
    bedrock.on(ConverseCommand).resolves(
      json({
        items: [
          { name: '  house keys ', category: ' keys', sourcePhotoIndexes: [1], wornOn: null },
        ],
        skipped: [{ name: 'white t-shirt ', category: 'clothing' }],
      }),
    );

    expect(await tagged()).toEqual({
      items: [
        {
          name: 'house keys',
          category: 'KEYS',
          description: '',
          wornOn: '',
          sourcePhotoIndexes: [1],
          confidence: 0.5,
        },
      ],
      skipped: [{ name: 'white t-shirt', category: 'CLOTHING' }],
      modelId: MODEL,
    });
  });

  it('an invalid first answer is retried once and a valid second answer is used', async () => {
    bedrock
      .on(ConverseCommand)
      .resolvesOnce(answer('I can see a jhumka and some keys.'))
      .resolves(json({ items: [item()] }));

    expect(await tagged()).toEqual({ items: [item()], skipped: [], modelId: MODEL });
    expect(converseInputs()).toHaveLength(2);
    expect(ledgerEntry()).toMatchObject({ status: 'done' });
  });
});

describe('tagFitcheck: lenient per-item parsing (TC-07)', () => {
  it('TC-07: one unusable item among 11 good ones: the 11 are kept from ONE Converse call and the drop is logged as a count', async () => {
    const good = Array.from({ length: 11 }, (_, i) =>
      item({ name: `ring ${i}`, category: 'RING' }),
    );
    bedrock
      .on(ConverseCommand)
      .resolves(json({ items: [...good.slice(0, 4), item({ name: '  ' }), ...good.slice(4)] }));

    expect((await tagged()).items).toEqual(good);
    expect(converseInputs()).toHaveLength(1);
    expect(logged).toContainEqual(expect.objectContaining({ dropped: 1 }));
  });

  it.each([
    ['not an object', 'silver jhumka'],
    ['without a name', item({ name: undefined })],
    ['with a blank name', item({ name: '   ' })],
    ['with a numeric name', item({ name: 7 })],
    ['without a category', item({ category: undefined })],
    ['with a numeric category', item({ category: 3 })],
    ['without photo indexes', item({ sourcePhotoIndexes: undefined })],
    ['with fractional photo indexes', item({ sourcePhotoIndexes: [0.5] })],
    ['with photo indexes as strings', item({ sourcePhotoIndexes: ['0'] })],
  ])(
    'TC-07: an item %s is dropped and the rest of the answer is used without a retry',
    async (_, bad) => {
      const keys = item({ name: 'house keys', category: 'KEYS' });
      bedrock.on(ConverseCommand).resolves(json({ items: [bad, keys] }));

      expect((await tagged()).items).toEqual([keys]);
      expect(converseInputs()).toHaveLength(1);
    },
  );

  it.each([
    [0.92, 0.92],
    [0, 0],
    [1, 1],
    [92, 0.92],
    [100, 1],
    [150, 0.5],
    [-0.1, 0.5],
    ['high', 0.5],
    [null, 0.5],
    [undefined, 0.5],
  ])('TC-07: confidence %j becomes %j', async (confidence, expected) => {
    bedrock.on(ConverseCommand).resolves(json({ items: [item({ confidence })] }));

    expect((await tagged()).items[0].confidence).toBe(expected);
  });

  it('TC-07: a 100-character name is cut to 80 characters, never through an emoji', async () => {
    bedrock.on(ConverseCommand).resolves(
      json({
        items: [
          item({ name: 'x'.repeat(100) }),
          item({ name: `${'y'.repeat(79)}💍💍`, category: 'RING' }),
        ],
      }),
    );

    const [cut, emoji] = (await tagged()).items;

    expect(cut.name).toBe('x'.repeat(80));
    expect(emoji.name).toBe(`${'y'.repeat(79)}💍`);
  });

  it('TC-07: a description or wornOn that is not a string becomes ""', async () => {
    bedrock
      .on(ConverseCommand)
      .resolves(json({ items: [item({ description: 7, wornOn: { side: 'left' } })] }));

    expect((await tagged()).items[0]).toMatchObject({ description: '', wornOn: '' });
  });

  it('TC-07: unusable skipped entries are dropped; the usable ones are kept', async () => {
    bedrock.on(ConverseCommand).resolves(
      json({
        items: [item()],
        skipped: [
          { category: 'CLOTHING' },
          { name: 'shirt' },
          'jeans',
          { name: 'kurta', category: 'clothing' },
        ],
      }),
    );

    expect((await tagged()).skipped).toEqual([{ name: 'kurta', category: 'CLOTHING' }]);
    expect(converseInputs()).toHaveLength(1);
    expect(logged).toContainEqual(expect.objectContaining({ dropped: 3 }));
  });

  it('TC-07: a skipped value that is not a list counts as no skipped items', async () => {
    bedrock.on(ConverseCommand).resolves(json({ items: [item()], skipped: 'none' }));

    expect(await tagged()).toEqual({ items: [item()], skipped: [], modelId: MODEL });
  });

  it('TC-07: an answer whose items are all unusable is still an answer: no retry, nothing tracked', async () => {
    bedrock
      .on(ConverseCommand)
      .resolves(json({ items: [item({ name: '' }), item({ category: null })] }));

    expect(await tagged()).toEqual({ items: [], skipped: [], modelId: MODEL });
    expect(converseInputs()).toHaveLength(1);
  });
});

describe('tagFitcheck: BR-10 server-side filter', () => {
  it('TC-22: only the jhumka and the keys are kept; clothing, footwear, phone and AirPods come back in skipped', async () => {
    const jhumka = item();
    const keys = item({ name: 'house keys with red tag', category: 'KEYS', wornOn: '' });
    bedrock.on(ConverseCommand).resolves(
      json({
        items: [
          item({ name: 'white t-shirt', category: 'CLOTHING' }),
          item({ name: 'blue jeans', category: 'CLOTHING' }),
          jhumka,
          item({ name: 'white sneakers', category: 'FOOTWEAR' }),
          item({ name: 'black phone', category: 'PHONE' }),
          item({ name: 'AirPods in case', category: 'SELF_TRACKED_DEVICE' }),
          keys,
        ],
        skipped: [],
      }),
    );

    expect(await tagged()).toEqual({
      items: [jhumka, keys],
      skipped: [
        { name: 'white t-shirt', category: 'CLOTHING' },
        { name: 'blue jeans', category: 'CLOTHING' },
        { name: 'white sneakers', category: 'FOOTWEAR' },
        { name: 'black phone', category: 'PHONE' },
        { name: 'AirPods in case', category: 'SELF_TRACKED_DEVICE' },
      ],
      modelId: MODEL,
    });
  });

  it("categories outside the allowlist (unknown strings too) move to skipped after the model's own", async () => {
    bedrock.on(ConverseCommand).resolves(
      json({
        items: [
          item({ name: 'apple watch', category: 'SMARTWATCH' }),
          item({ name: 'laptop', category: 'LAPTOP' }),
          item({ name: 'thing', category: '' }),
        ],
        skipped: [{ name: 'kurta', category: 'CLOTHING' }],
      }),
    );

    expect(await tagged()).toEqual({
      items: [],
      skipped: [
        { name: 'kurta', category: 'CLOTHING' },
        { name: 'apple watch', category: 'SMARTWATCH' },
        { name: 'laptop', category: 'LAPTOP' },
        { name: 'thing', category: '' },
      ],
      modelId: MODEL,
    });
  });

  it('drops photo indexes that were not sent and repeated ones', async () => {
    bedrock
      .on(ConverseCommand)
      .resolves(json({ items: [item({ sourcePhotoIndexes: [1, 0, 1, 2, -1, 7] })] }));

    expect((await tagged()).items[0].sourcePhotoIndexes).toEqual([1, 0]);
  });

  it('caps items at MAX_ITEMS (25) and skipped at 25', async () => {
    bedrock.on(ConverseCommand).resolves(
      json({
        items: Array.from({ length: 30 }, (_, i) => item({ name: `ring ${i}`, category: 'RING' })),
        skipped: Array.from({ length: 30 }, (_, i) => ({
          name: `shirt ${i}`,
          category: 'CLOTHING',
        })),
      }),
    );

    const result = await tagged();

    expect(result.items.map((i) => i.name)).toEqual(
      Array.from({ length: 25 }, (_, i) => `ring ${i}`),
    );
    expect(result.skipped).toHaveLength(25);
  });
});

describe('tagFitcheck: refused before any AWS call', () => {
  it('TC-09: a 6th item photo is refused with TOO_MANY_PHOTOS and zero AWS calls', async () => {
    const itemPhotoKeys = Array.from({ length: 6 }, (_, i) => key(`item-${i}.jpg`));

    expectEnvelope(await run({ ...ARGS, itemPhotoKeys }), 'TOO_MANY_PHOTOS');
    expectNoAwsCalls();
  });

  it.each(['../x', '', 'x'.repeat(64), 'a_b', 42, undefined])(
    'refuses tripId %j with VALIDATION_ERROR and zero AWS calls',
    async (tripId) => {
      expectEnvelope(await run({ ...ARGS, tripId }), 'VALIDATION_ERROR');
      expectNoAwsCalls();
    },
  );

  it.each([
    ['a photo of another trip', { itemPhotoKeys: [key('item-1.jpg', 'another-trip')] }],
    ['a ".." file name', { itemPhotoKeys: [key('..')] }],
    ['a path that climbs out of the trip', { itemPhotoKeys: [key('../../x/y/z.jpg')] }],
    ['a file name with a space', { itemPhotoKeys: [key('item 1.jpg')] }],
    ['a file name over 100 characters', { itemPhotoKeys: [key(`${'x'.repeat(97)}.jpg`)] }],
    ['the ledger prefix', { fitcheckPhotoKey: LEDGER }],
    ['no identity segment', { fitcheckPhotoKey: `fitchecks/${TRIP}/fitcheck.jpg` }],
    ['a missing fitcheck key', { fitcheckPhotoKey: undefined }],
    ['a non-string key', { itemPhotoKeys: [42] }],
    ['a null item key', { itemPhotoKeys: [null] }],
    ['the fitcheck repeated as an item photo', { itemPhotoKeys: [FITCHECK] }],
    ['itemPhotoKeys that is not a list', { itemPhotoKeys: ITEM }],
  ])('refuses %s with VALIDATION_ERROR and zero AWS calls', async (_, fields) => {
    expectEnvelope(await run({ ...ARGS, ...fields }), 'VALIDATION_ERROR');
    expectNoAwsCalls();
  });

  it('refuses non-object arguments with VALIDATION_ERROR and zero AWS calls', async () => {
    expectEnvelope(await run(null), 'VALIDATION_ERROR');
    expectNoAwsCalls();
  });
});

describe('tagFitcheck: one AI call per trip (BR-3)', () => {
  it('TC-09: three concurrent calls for one trip make exactly ONE Converse call; S3 refuses the other reservations', async () => {
    const results = await Promise.all([run(), run(), run()]);

    const won = results.filter((r) => !('error' in r));
    expect(won).toEqual([{ items: [item()], skipped: [], modelId: MODEL }]);
    const lost = results.filter((r) => 'error' in r);
    expect(lost).toHaveLength(2);
    for (const result of lost) expectEnvelope(result, 'FITCHECK_ALREADY_TAKEN');
    expect(converseInputs()).toHaveLength(1);
    // All three passed the listing; the If-None-Match reservation is what stopped two of them.
    expect(ledgerPuts().filter((p) => p.IfNoneMatch === '*')).toHaveLength(3);
    expect(logged.filter((l) => l.awsError === 'PreconditionFailed')).toHaveLength(2);
  });

  it('TC-09: losing the reservation race (PutObject PreconditionFailed) is FITCHECK_ALREADY_TAKEN with zero Converse calls', async () => {
    s3.on(PutObjectCommand).rejects(awsError('PreconditionFailed'));

    expectEnvelope(await run(), 'FITCHECK_ALREADY_TAKEN');
    expect(bedrock.calls()).toHaveLength(0);
    expect(deletes()).toHaveLength(0);
  });

  it('TC-09: repeating a successful call with the same photos returns the stored result with zero Converse calls (a lost response)', async () => {
    const first = await tagged();

    expect(await run()).toEqual(first);
    expect(converseInputs()).toHaveLength(1);
    expect(keysRead()).toEqual([...KEYS, LEDGER]);
    expect(ledgerPuts()).toHaveLength(2);
  });

  it.each([
    ['fewer photos', { tripId: TRIP, fitcheckPhotoKey: FITCHECK }],
    [
      'the photos in another order',
      { tripId: TRIP, fitcheckPhotoKey: ITEM, itemPhotoKeys: [FITCHECK] },
    ],
  ])(
    'TC-09: the same trip again with %s is FITCHECK_ALREADY_TAKEN with zero Converse calls',
    async (_, args) => {
      await tagged();

      expectEnvelope(await run(args), 'FITCHECK_ALREADY_TAKEN');
      expect(converseInputs()).toHaveLength(1);
    },
  );

  it.each([
    ['in flight (pending)', { status: 'pending', tripId: TRIP, at: NOW.toISOString(), keys: KEYS }],
    ['spent on an invalid answer', { status: 'invalid', tripId: TRIP, keys: KEYS, attempts: 2 }],
    ['done for other photos', { status: 'done', keys: [FITCHECK], result: { items: [] } }],
    ['done without a result', { status: 'done', keys: KEYS }],
    ['not a JSON object', 'garbage'],
  ])(
    'TC-09: a trip whose ledger entry is %s is FITCHECK_ALREADY_TAKEN with zero Bedrock calls and no photo reads',
    async (_, entry) => {
      seed(LEDGER, entry);

      expectEnvelope(await run(), 'FITCHECK_ALREADY_TAKEN');
      expect(bedrock.calls()).toHaveLength(0);
      expect(keysRead()).toEqual([LEDGER]);
      expect(ledgerPuts()).toHaveLength(0);
    },
  );

  it('TC-08/TC-09: invalid twice spends the trip: TAGGING_INVALID_OUTPUT after 2 Converse calls, and a follow-up call is FITCHECK_ALREADY_TAKEN with zero Converse calls', async () => {
    bedrock.on(ConverseCommand).resolves(json({ things: [] }));

    expectEnvelope(await run(), 'TAGGING_INVALID_OUTPUT');
    expect(converseInputs()).toHaveLength(2);
    expect(ledgerEntry()).toEqual({
      status: 'invalid',
      tripId: TRIP,
      at: NOW.toISOString(),
      keys: KEYS,
      modelId: MODEL,
      attempts: 2,
    });

    bedrock.on(ConverseCommand).resolves(json({ items: [item()] }));
    expectEnvelope(await run(), 'FITCHECK_ALREADY_TAKEN');
    expect(converseInputs()).toHaveLength(2);
  });

  it('TC-09: the daily cap (MAX_TAGGINGS_PER_DAY taggings in the last 24 h) is RATE_LIMITED with zero Converse calls, photo reads or reservations', async () => {
    for (let i = 0; i < deps.maxPerDay; i++) {
      seed(`${PREFIX}trip-${i}.json`, {}, new Date(NOW.getTime() - i * HOUR));
    }

    expectEnvelope(await run(), 'RATE_LIMITED');
    expect(bedrock.calls()).toHaveLength(0);
    expect(keysRead()).toEqual([]);
    expect(ledgerPuts()).toHaveLength(0);
  });

  it('TC-09: taggings older than 24 h do not count towards the daily cap', async () => {
    for (let i = 0; i < deps.maxPerDay - 1; i++) seed(`${PREFIX}recent-${i}.json`, {});
    for (let i = 0; i < 5; i++) {
      seed(`${PREFIX}old-${i}.json`, {}, new Date(NOW.getTime() - 24 * HOUR - 1));
    }

    await tagged();

    expect(converseInputs()).toHaveLength(1);
  });

  it('TC-09: a lost response is still recovered at the daily cap', async () => {
    const result = await tagged();
    for (let i = 0; i < deps.maxPerDay; i++) seed(`${PREFIX}trip-${i}.json`, {});

    expect(await run()).toEqual(result);
    expect(converseInputs()).toHaveLength(1);
  });

  it('a failed final ledger write still returns the result; the pending entry keeps blocking a re-tagging', async () => {
    s3.on(PutObjectCommand).callsFake((input: PutObjectCommandInput) => {
      if (input.IfNoneMatch !== '*') throw awsError('InternalError');
      return putObject(input);
    });

    expect(await tagged()).toEqual({ items: [item()], skipped: [], modelId: MODEL });
    expect(logged).toContainEqual(
      expect.objectContaining({ awsError: 'InternalError', ledger: 'done' }),
    );
    expect(ledgerEntry()).toMatchObject({ status: 'pending' });
    expectEnvelope(await run(), 'FITCHECK_ALREADY_TAKEN');
    expect(converseInputs()).toHaveLength(1);
  });

  it.each([
    ['the ledger listing', () => s3.on(ListObjectsV2Command).rejects(awsError('InternalError'))],
    ['a photo read', () => s3.on(GetObjectCommand).rejects(awsError('SlowDown'))],
    ['the reservation', () => s3.on(PutObjectCommand).rejects(awsError('ServiceUnavailable'))],
    [
      'reading back the ledger entry',
      () => {
        seed(LEDGER, { status: 'done', keys: KEYS, result: {} });
        s3.on(GetObjectCommand).rejects(awsError('InternalError'));
      },
    ],
    [
      'reading back a ledger entry that vanished after the listing (403)',
      () => {
        seed(LEDGER, { status: 'pending', keys: KEYS });
        s3.on(GetObjectCommand).rejects(awsError('AccessDenied'));
      },
    ],
  ])(
    'a transient S3 failure on %s is NETWORK_OFFLINE with zero Converse calls',
    async (_, arrange) => {
      arrange();

      expectEnvelope(await run(), 'NETWORK_OFFLINE');
      expect(bedrock.calls()).toHaveLength(0);
    },
  );

  it.each([
    ['listing', 'AccessDenied'],
    ['listing', 'NoSuchBucket'],
    ['reservation', 'AccessDenied'],
    ['reservation', 'NoSuchBucket'],
  ])(
    'a ledger %s failing with %s is FORBIDDEN "Photo storage is misconfigured." with zero Converse calls',
    async (step, name) => {
      if (step === 'listing') s3.on(ListObjectsV2Command).rejects(awsError(name));
      else s3.on(PutObjectCommand).rejects(awsError(name));

      expect(await run()).toEqual({
        error: { code: 'FORBIDDEN', message: 'Photo storage is misconfigured.' },
      });
      expect(bedrock.calls()).toHaveLength(0);
    },
  );
});

describe('tagFitcheck: photo ownership and format (NFR-7)', () => {
  const unavailable = { error: { code: 'VALIDATION_ERROR', message: 'A photo is not available.' } };

  it.each([
    [
      'missing (NoSuchKey)',
      () => {
        stored = { [FITCHECK]: photo(JPEG) };
      },
    ],
    [
      'missing (AccessDenied: no ListBucket on fitchecks/)',
      () => s3.on(GetObjectCommand).rejects(awsError('AccessDenied')),
    ],
    [
      'owned by another user',
      () => {
        stored[ITEM] = photo(PNG, OTHER_SUB);
      },
    ],
    [
      'owned by nobody (no owner-sub metadata)',
      () => {
        stored[ITEM] = photo(PNG, null);
      },
    ],
  ])(
    'a photo that is %s gets the identical "not available" envelope (no existence oracle), with no reservation and zero Bedrock calls',
    async (_, arrange) => {
      arrange();

      expect(await run()).toEqual(unavailable);
      expect(bedrock.calls()).toHaveLength(0);
      expect(ledgerPuts()).toHaveLength(0);
    },
  );

  it('the refused photo is never downloaded: its stream is destroyed', async () => {
    stored[ITEM] = photo(PNG, OTHER_SUB);

    await run();

    const refused = stored[ITEM].Body;
    expect(refused instanceof Readable && refused.destroyed).toBe(true);
  });

  it('a photo over 3.75 MB (Content-Length) is VALIDATION_ERROR without reading it', async () => {
    stored[ITEM] = { ...photo(PNG), ContentLength: MAX_IMAGE_BYTES + 1 };

    expectEnvelope(await run(), 'VALIDATION_ERROR');
    const refused = stored[ITEM].Body;
    expect(refused instanceof Readable && refused.destroyed).toBe(true);
    expect(bedrock.calls()).toHaveLength(0);
    expect(ledgerPuts()).toHaveLength(0);
  });

  it('a body over 3.75 MB is VALIDATION_ERROR even without a Content-Length', async () => {
    stored[ITEM] = {
      ...photo(bytes([0xff, 0xd8, 0xff], MAX_IMAGE_BYTES + 1)),
      ContentLength: undefined,
    };

    expectEnvelope(await run(), 'VALIDATION_ERROR');
    expect(bedrock.calls()).toHaveLength(0);
  });

  it.each([
    ['plain text', bytes('hello world')],
    ['an empty file', new Uint8Array()],
    ['HEIC', bytes('\x00\x00\x00\x18ftypheic')],
    ['a truncated JPEG header', new Uint8Array([0xff, 0xd8])],
    ['RIFF that is not WebP', bytes('RIFF\x24\x00\x00\x00WAVEfmt ')],
  ])('%s is VALIDATION_ERROR with zero Bedrock calls and no reservation', async (_, data) => {
    stored[ITEM] = photo(data);

    expectEnvelope(await run(), 'VALIDATION_ERROR');
    expect(bedrock.calls()).toHaveLength(0);
    expect(ledgerPuts()).toHaveLength(0);
  });
});

describe('tagFitcheck: model failures', () => {
  it('TC-08: an invalid schema twice is TAGGING_INVALID_OUTPUT after exactly 2 Converse calls; the retry is stricter', async () => {
    bedrock.on(ConverseCommand).resolves(json({ things: [] }));

    expect(await run()).toEqual({
      error: {
        code: 'TAGGING_INVALID_OUTPUT',
        message: 'Model output did not match the schema after one retry.',
      },
    });
    expect(converseInputs()).toHaveLength(2);
    const [first, second] = converseInputs();
    expect(second.modelId).toBe(MODEL);
    expect(second.inferenceConfig).toEqual({ temperature: 0, maxTokens: 4096 });
    expect(second.messages).toHaveLength(3);
    expect(second.messages?.[0]).toEqual(first.messages?.[0]);
    expect(second.messages?.[1]).toEqual({
      role: 'assistant',
      content: [{ text: '{"things":[]}' }],
    });
    expect(second.messages?.[2].role).toBe('user');
    expect(second.messages?.[2].content?.[0].text).toMatch(/previous answer was invalid/i);
    expect(second.messages?.[2].content?.[0].text).toMatch(/only the JSON object/);
    expect(deletes()).toHaveLength(0);
  });

  it.each([
    ['no JSON at all', 'I cannot help with that.'],
    ['an empty answer', ''],
    ['truncated JSON', '{"items":[{"name":"silver jhumka"'],
    ['a JSON array', JSON.stringify([item()])],
    ['no items', JSON.stringify({ skipped: [] })],
    ['items that is not a list', JSON.stringify({ items: item() })],
    ['items that is null', JSON.stringify({ items: null })],
  ])('TC-08: %s, twice, is TAGGING_INVALID_OUTPUT after exactly 2 calls', async (_, text) => {
    bedrock.on(ConverseCommand).resolves(answer(text));

    expectEnvelope(await run(), 'TAGGING_INVALID_OUTPUT');
    expect(converseInputs()).toHaveLength(2);
    // Converse refuses blank text blocks, so the echoed answer is never empty.
    expect(converseInputs()[1].messages?.[1].content?.[0].text).not.toMatch(/^\s*$/);
    expect(ledgerEntry()).toMatchObject({ status: 'invalid' });
  });

  it('TC-08: a max_tokens stop is invalid even when it parses; the one retry says it was cut off and asks for compact JSON with fewer items', async () => {
    bedrock
      .on(ConverseCommand)
      .resolvesOnce({ ...json({ items: [item()] }), stopReason: 'max_tokens' })
      .resolves(json({ items: [item()] }));

    expect(await tagged()).toEqual({ items: [item()], skipped: [], modelId: MODEL });
    expect(converseInputs()).toHaveLength(2);
    const retry = converseInputs()[1].messages?.[2].content?.[0].text ?? '';
    expect(retry).toMatch(/cut off/i);
    expect(retry).toMatch(/compact JSON/i);
    expect(retry).toMatch(/fewer items/i);
  });

  it('TC-08: cut off twice is TAGGING_INVALID_OUTPUT', async () => {
    bedrock
      .on(ConverseCommand)
      .resolves({ ...answer('{"items":[{"name":"silver'), stopReason: 'max_tokens' });

    expectEnvelope(await run(), 'TAGGING_INVALID_OUTPUT');
    expect(converseInputs()).toHaveLength(2);
  });

  it('Bedrock throttling before any answer is RATE_LIMITED and frees the trip: the ledger entry is deleted and a retry calls Bedrock', async () => {
    bedrock
      .on(ConverseCommand)
      .rejectsOnce(awsError('ThrottlingException'))
      .resolves(json({ items: [item()] }));

    expectEnvelope(await run(), 'RATE_LIMITED');
    expect(deletes()).toEqual([{ Bucket: BUCKET, Key: LEDGER }]);
    expect(ledger.has(LEDGER)).toBe(false);

    expect(await tagged()).toEqual({ items: [item()], skipped: [], modelId: MODEL });
    expect(converseInputs()).toHaveLength(2);
  });

  it.each([
    'ServiceUnavailableException',
    'InternalServerException',
    'ModelNotReadyException',
    'ModelTimeoutException',
  ])('transient Bedrock %s is NETWORK_OFFLINE and the ledger entry is deleted', async (name) => {
    bedrock.on(ConverseCommand).rejects(awsError(name));

    expectEnvelope(await run(), 'NETWORK_OFFLINE');
    expect(deletes()).toEqual([{ Bucket: BUCKET, Key: LEDGER }]);
    expect(ledger.has(LEDGER)).toBe(false);
  });

  it.each(['AccessDeniedException', 'ValidationException', 'ModelErrorException', 'TypeError'])(
    'Bedrock %s is TAGGING_FAILED and the ledger entry is deleted',
    async (name) => {
      bedrock.on(ConverseCommand).rejects(awsError(name));

      expectEnvelope(await run(), 'TAGGING_FAILED');
      expect(ledger.has(LEDGER)).toBe(false);
    },
  );

  it('a failed release is logged and the Bedrock error is still returned', async () => {
    bedrock.on(ConverseCommand).rejects(awsError('ThrottlingException'));
    s3.on(DeleteObjectCommand).rejects(awsError('InternalError'));

    expectEnvelope(await run(), 'RATE_LIMITED');
    expect(logged).toContainEqual(
      expect.objectContaining({ awsError: 'InternalError', ledger: 'release' }),
    );
  });

  it('throttling on the retry is RATE_LIMITED too, but the trip stays spent: the model had answered', async () => {
    bedrock
      .on(ConverseCommand)
      .resolvesOnce(answer('not json'))
      .rejects(awsError('ThrottlingException'));

    expectEnvelope(await run(), 'RATE_LIMITED');
    expect(converseInputs()).toHaveLength(2);
    expect(deletes()).toHaveLength(0);
    expect(ledgerEntry()).toMatchObject({ status: 'pending' });
  });
});

describe('tagFitcheck: logs', () => {
  it('log counts, AWS error names and timings; never photo bytes, base64, photo keys or item names', async () => {
    bedrock
      .on(ConverseCommand)
      .resolvesOnce(answer('not json'))
      .resolves(
        json({
          items: [item(), item({ category: undefined })],
          skipped: [{ name: 'white t-shirt', category: 'CLOTHING' }],
        }),
      );
    await tagged();
    ledger.clear();
    bedrock.on(ConverseCommand).rejects(awsError('ThrottlingException'));
    await run();
    ledger.clear();
    s3.on(GetObjectCommand).rejects(awsError('SlowDown'));
    await run();

    expect(logged).toContainEqual(expect.objectContaining({ photos: 2, attempts: 2, dropped: 1 }));
    expect(logged).toContainEqual(expect.objectContaining({ awsError: 'ThrottlingException' }));
    expect(logged).toContainEqual(expect.objectContaining({ awsError: 'SlowDown' }));
    const text = JSON.stringify(logged);
    expect(text).not.toMatch(/jhumka|t-shirt|arn:aws|secret|fitchecks\/|tagging-ledger/);
    expect(text).not.toContain(Buffer.from(JPEG).toString('base64'));
    expect(text).not.toContain('"0":255'); // a serialised Uint8Array
  });
});

// Tagging through NVIDIA's hosted Nemotron Nano Omni (OpenAI-style chat completions over HTTPS).
describe('NVIDIA model', () => {
  const API_KEY = 'nvapi-test-key-never-logged';
  const NV_MODEL = 'nvidia/nemotron-3-nano-omni-30b-a3b-reasoning';
  type Call = { url: string; init: RequestInit };
  let calls: Call[];
  let replies: (Response | Error)[];
  const fakeFetch = async (url: string | URL | Request, init?: RequestInit) => {
    calls.push({ url: String(url), init: init ?? {} });
    const next = replies.shift() ?? new Error('no reply queued');
    if (next instanceof Error) throw next;
    return next;
  };
  const nvDeps = () => ({
    ...deps,
    modelId: NV_MODEL,
    nvidia: { apiKey: API_KEY, model: NV_MODEL, fetch: fakeFetch, sleep: async () => {} },
  });
  const nvRun = (args: unknown = ARGS) => tagFitcheck(nvDeps(), SUB, args);
  const chat = (content: string | null, finish = 'stop') =>
    new Response(
      JSON.stringify({
        choices: [{ message: { role: 'assistant', content }, finish_reason: finish }],
      }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    );
  const status = (code: number, headers: Record<string, string> = {}) =>
    new Response(code === 202 ? null : '{"detail":"x"}', { status: code, headers });
  const sent = (i = 0) => JSON.parse(String(calls[i]?.init.body)) as Record<string, unknown>;
  const good = JSON.stringify({ items: [item()], skipped: [] });

  beforeEach(() => {
    calls = [];
    replies = [];
  });

  it('TC-07 NVIDIA: one non-streamed chat request with the photos as data URLs, thinking off', async () => {
    replies.push(chat(good));
    const result = await nvRun();
    expect(result).toMatchObject({
      items: [{ name: 'silver jhumka, left ear' }],
      modelId: NV_MODEL,
    });
    expect(bedrock.calls()).toHaveLength(0);
    expect(calls).toHaveLength(1);
    expect(calls[0]?.url).toBe('https://integrate.api.nvidia.com/v1/chat/completions');
    expect(calls[0]?.init.method).toBe('POST');
    expect((calls[0]?.init.headers as Record<string, string>).Authorization).toBe(
      `Bearer ${API_KEY}`,
    );
    const body = sent();
    expect(body).toMatchObject({
      model: NV_MODEL,
      stream: false,
      temperature: 0,
      chat_template_kwargs: { enable_thinking: false },
    });
    const [system, user] = body.messages as { role: string; content: unknown }[];
    expect(system).toEqual({ role: 'system', content: expect.stringContaining('JSON') });
    const parts = user?.content as { type: string; text?: string; image_url?: { url: string } }[];
    expect(user?.role).toBe('user');
    expect(parts.filter((p) => p.type === 'image_url').map((p) => p.image_url?.url)).toEqual([
      `data:image/jpeg;base64,${Buffer.from(JPEG).toString('base64')}`,
      `data:image/png;base64,${Buffer.from(PNG).toString('base64')}`,
    ]);
    expect(parts.at(-1)?.text).toContain('Allowed categories');
    expect(ledgerEntry()).toMatchObject({ status: 'done', modelId: NV_MODEL });
  });

  it('TC-07 NVIDIA: a reasoning block before the answer is ignored', async () => {
    replies.push(chat(`<think>Is {"items":[]} right? No.</think>${good}`));
    expect(await nvRun()).toMatchObject({ items: [{ category: 'EARRINGS' }] });
  });

  it('TC-08 NVIDIA: an answer cut off at max_tokens is retried once with the cut-off text', async () => {
    replies.push(chat('{"items":[{"name":"silver', 'length'), chat(good));
    expect(await nvRun()).toMatchObject({ items: [{ name: 'silver jhumka, left ear' }] });
    const retry = sent(1).messages as { role: string; content: unknown }[];
    expect(retry.map((m) => m.role)).toEqual(['system', 'user', 'assistant', 'user']);
    expect(retry[2]?.content).toBe('{"items":[{"name":"silver');
    expect(JSON.stringify(retry[3]?.content)).toContain('cut off');
  });

  it('TC-08 NVIDIA: invalid output twice is TAGGING_INVALID_OUTPUT and spends the trip', async () => {
    replies.push(chat('I cannot see the photo.'), chat(null));
    expectEnvelope(await nvRun(), 'TAGGING_INVALID_OUTPUT');
    expect(ledgerEntry()).toMatchObject({ status: 'invalid', attempts: 2 });
  });

  it('NVIDIA: a 202 is polled on the status endpoint until the answer arrives', async () => {
    replies.push(status(202, { 'NVCF-REQID': 'req-1' }), status(202, { 'NVCF-REQID': 'req-1' }));
    replies.push(chat(good));
    expect(await nvRun()).toMatchObject({ items: [{ name: 'silver jhumka, left ear' }] });
    expect(calls.map((c) => c.url)).toEqual([
      'https://integrate.api.nvidia.com/v1/chat/completions',
      'https://integrate.api.nvidia.com/v1/status/req-1',
      'https://integrate.api.nvidia.com/v1/status/req-1',
    ]);
    expect((calls[1]?.init.headers as Record<string, string>).Authorization).toBe(
      `Bearer ${API_KEY}`,
    );
  });

  it.each([
    ['429', 'RATE_LIMITED', () => status(429)],
    ['503', 'NETWORK_OFFLINE', () => status(503)],
    ['a network failure', 'NETWORK_OFFLINE', () => new TypeError('fetch failed')],
    ['a timeout', 'NETWORK_OFFLINE', () => Object.assign(new Error('x'), { name: 'TimeoutError' })],
    ['401 (bad key)', 'TAGGING_FAILED', () => status(401)],
    ['422', 'TAGGING_FAILED', () => status(422)],
    ['a 200 that is not JSON', 'TAGGING_FAILED', () => new Response('<html>', { status: 200 })],
    ['a 202 without a request id', 'TAGGING_FAILED', () => status(202)],
  ])('NVIDIA: %s before an answer is %s and frees the trip for a retry', async (_, code, reply) => {
    replies.push(reply());
    expectEnvelope(await nvRun(), code);
    expect(ledger.has(LEDGER)).toBe(false);
    expect(JSON.stringify(logged)).not.toContain(API_KEY);
  });

  it('NVIDIA: the failure log names the HTTP status, never the key or the photos', async () => {
    replies.push(status(401));
    await nvRun();
    expect(logged).toContainEqual({ service: 'nvidia', httpStatus: 401 });
    const text = JSON.stringify(logged);
    expect(text).not.toContain(API_KEY);
    expect(text).not.toContain(Buffer.from(JPEG).toString('base64'));
  });

  it.each([
    ['WebP', WEBP],
    ['GIF', GIF],
  ])('NVIDIA: a %s photo is refused before the trip is reserved', async (_, data) => {
    stored[ITEM] = photo(data);
    expectEnvelope(await nvRun(), 'VALIDATION_ERROR');
    expect(calls).toHaveLength(0);
    expect(ledger.has(LEDGER)).toBe(false);
  });
});
