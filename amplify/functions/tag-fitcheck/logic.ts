import {
  ConverseCommand,
  type BedrockRuntimeClient,
  type ContentBlock,
  type ImageFormat,
  type Message,
} from '@aws-sdk/client-bedrock-runtime';
import {
  DeleteObjectCommand,
  GetObjectCommand,
  ListObjectsV2Command,
  PutObjectCommand,
  type S3Client,
} from '@aws-sdk/client-s3';
import { Readable } from 'node:stream';
import {
  ALLOWED_CATEGORIES,
  isAllowedCategory,
  type AllowedCategory,
} from '../../shared/categories';
import {
  AppError,
  errorEnvelope,
  errorName,
  isRecord,
  type ErrorEnvelope,
} from '../../shared/lambda';

/** BR-3: one fitcheck photo plus at most 5 item photos. */
const MAX_ITEM_PHOTOS = 5;
/** Converse's per-image limit (3.75 MB), read as decimal megabytes so it holds either way. */
export const MAX_IMAGE_BYTES = 3_750_000;
const MAX_SKIPPED = 25;
const MAX_NAME = 80;
const MAX_TOKENS = 4096;
const DAY_MS = 24 * 60 * 60 * 1000;
const TRIP_ID = /^[A-Za-z0-9-]{1,63}$/;
const SUB_ID = /^[A-Za-z0-9-]{1,64}$/;
/** fitchecks/<Cognito identity id>/<tripId>/<file>; group 1 is the tripId. */
const PHOTO_KEY = /^fitchecks\/[\w-]+:[0-9a-f-]+\/([A-Za-z0-9-]{1,63})\/[A-Za-z0-9._-]{1,100}$/;
/** Leading bytes (hex) of the image formats Converse accepts. */
const MAGIC: [RegExp, ImageFormat][] = [
  [/^ffd8ff/, 'jpeg'],
  [/^89504e470d0a1a0a/, 'png'],
  [/^474946383[79]61/, 'gif'], // GIF87a, GIF89a
  [/^52494646.{8}57454250/, 'webp'], // RIFF <size> WEBP
];
// ponytail: pixel size (8000 px) and the total request size (Nova Lite: 25 MB, and six maximal
// photos are ~30 MB as base64) are not checked here; Bedrock refuses them with ValidationException,
// which surfaces as TAGGING_FAILED. The app sends 1600 px photos of a few hundred KB.

const SYSTEM_PROMPT =
  'You list the small, losable personal items a person is carrying, for an app that later asks ' +
  'them whether they still have everything. You answer with one JSON object and nothing else.';
const instruction = (maxItems: number) =>
  [
    'Photo 0 is the full fitcheck of one person at the start of a trip; any other photos are ' +
      'close-ups of items the same person carries.',
    `List the small, losable items. Allowed categories: ${ALLOWED_CATEGORIES.join(', ')}.`,
    'Do NOT list clothing, footwear, phones, earbuds or smartwatches: report them in "skipped" ' +
      'with the category CLOTHING, FOOTWEAR, PHONE or SELF_TRACKED_DEVICE (earbuds, smartwatches ' +
      'and anything with a finder tag are SELF_TRACKED_DEVICE).',
    'Use specific names of at most 80 characters: "silver jhumka, left ear", not "earring".',
    'One entry per physical item: an item seen in several photos is listed once, with ALL the ' +
      'photo indexes it appears in.',
    `At most ${maxItems} items. confidence is a number from 0 to 1.`,
    'Reply with JSON ONLY: compact JSON on a single line, no prose and no markdown, matching:',
    '{"items":[{"name":string,"category":string,"description":string,"wornOn":string,' +
      '"sourcePhotoIndexes":[integer],"confidence":number}],' +
      '"skipped":[{"name":string,"category":string}]}',
  ].join('\n');
const STRICT_RETRY =
  'Your previous answer was invalid: it was not one JSON object matching the schema. Reply with ' +
  'only the JSON object, starting with { and ending with }, and nothing else.';
const CUT_OFF_RETRY =
  'Your previous answer was cut off: it was too long. Reply with only the JSON object as compact ' +
  'JSON on a single line, and list fewer items.';
/** Bedrock errors worth retrying soon; throttling is RATE_LIMITED, anything else TAGGING_FAILED. */
const BEDROCK_TRANSIENT = [
  'ServiceUnavailableException',
  'InternalServerException',
  'ModelNotReadyException',
  'ModelTimeoutException',
];
const NVIDIA_API = 'https://integrate.api.nvidia.com/v1';
/** One model call, polls included; two calls stay inside the Lambda's 25 s. */
const NVIDIA_TIMEOUT_MS = 11_000;
const NVIDIA_POLL_MS = 500;

export type TaggedItem = {
  name: string;
  category: AllowedCategory;
  description: string;
  wornOn: string;
  sourcePhotoIndexes: number[];
  confidence: number;
};
export type SkippedItem = { name: string; category: string };
export type TagResult = { items: TaggedItem[]; skipped: SkippedItem[]; modelId: string };
/** NVIDIA's hosted API (build.nvidia.com); when set it is used instead of Bedrock. */
export type NvidiaConfig = {
  apiKey: string;
  model: string;
  fetch: typeof fetch;
  sleep: (ms: number) => Promise<void>;
};
export type TagDeps = {
  s3: S3Client;
  bedrock: BedrockRuntimeClient;
  nvidia?: NvidiaConfig;
  bucket: string;
  modelId: string;
  maxItems: number;
  /** Taggings per user in any 24 h (MAX_TAGGINGS_PER_DAY). */
  maxPerDay: number;
  now: () => Date;
  /** Diagnostics: counts, AWS error names and timings; never photo data or item names. */
  log?: (fields: Record<string, unknown>) => void;
};
type ModelItem = Omit<TaggedItem, 'category'> & { category: string };
/** [dropped]: unusable items and skipped entries left out (a count, never logged by name). */
type ModelAnswer = { items: ModelItem[]; skipped: SkippedItem[]; dropped: number };
type Photo = { format: ImageFormat; bytes: Uint8Array };
type Reply = { text: string; cutOff: boolean };

const alreadyTaken = () =>
  new AppError('FITCHECK_ALREADY_TAKEN', 'This trip already has its fitcheck.');
/** Ledger list/put failures that are a deployment fault, not the caller's or a passing outage. */
const ledgerFaults = () => {
  const misconfigured = new AppError('FORBIDDEN', 'Photo storage is misconfigured.');
  return { AccessDenied: misconfigured, NoSuchBucket: misconfigured };
};

/** tripId and the photo keys (fitcheck first), validated before any AWS call. */
const parseArgs = (args: unknown) => {
  const input = isRecord(args) ? args : {};
  const { tripId } = input;
  if (typeof tripId !== 'string' || !TRIP_ID.test(tripId)) {
    throw new AppError('VALIDATION_ERROR', 'tripId must match ^[A-Za-z0-9-]{1,63}$.');
  }
  const itemKeys: unknown = input.itemPhotoKeys ?? [];
  if (!Array.isArray(itemKeys)) {
    throw new AppError('VALIDATION_ERROR', 'itemPhotoKeys must be a list of photo keys.');
  }
  if (itemKeys.length > MAX_ITEM_PHOTOS) {
    throw new AppError('TOO_MANY_PHOTOS', `At most ${MAX_ITEM_PHOTOS} item photos per fitcheck.`);
  }
  const keys = [input.fitcheckPhotoKey, ...itemKeys].map((key: unknown) => {
    // The trip segment must be this trip: another trip's photos cannot be tagged again here.
    if (typeof key !== 'string' || key.includes('..') || PHOTO_KEY.exec(key)?.[1] !== tripId) {
      throw new AppError(
        'VALIDATION_ERROR',
        'Photo keys must look like fitchecks/<identity>/<tripId>/<file>.',
      );
    }
    return key;
  });
  if (new Set(keys).size !== keys.length) {
    throw new AppError('VALIDATION_ERROR', 'Photo keys must be distinct.');
  }
  return { tripId, keys };
};

/** An S3 call; failures become [expected] by AWS error name, else NETWORK_OFFLINE (retry later). */
const fromS3 = async <T>(
  deps: TagDeps,
  call: () => Promise<T>,
  expected: Partial<Record<string, AppError>> = {},
): Promise<T> => {
  try {
    return await call();
  } catch (e) {
    deps.log?.({ awsError: errorName(e), service: 's3' });
    throw (
      expected[errorName(e)] ?? new AppError('NETWORK_OFFLINE', 'Photo storage is unavailable.')
    );
  }
};

/** A best-effort ledger write or delete: a failure is logged, then ignored. */
const bestEffort = async (deps: TagDeps, ledger: string, call: () => Promise<unknown>) => {
  try {
    await call();
  } catch (e) {
    deps.log?.({ awsError: errorName(e), service: 's3', ledger });
  }
};

const putLedger = (deps: TagDeps, key: string, body: object, ifNoneMatch?: string) =>
  deps.s3.send(
    new PutObjectCommand({
      Bucket: deps.bucket,
      Key: key,
      IfNoneMatch: ifNoneMatch,
      ContentType: 'application/json',
      Body: JSON.stringify(body),
    }),
  );

/**
 * A trip that already has a ledger entry: its stored result when that tagging is done for the same
 * photos (the client lost the response), else FITCHECK_ALREADY_TAKEN.
 */
const storedResult = async (deps: TagDeps, key: string, keys: string[]): Promise<TagResult> => {
  // Any failure is NETWORK_OFFLINE (retry): an entry released since the listing may answer 403.
  const out = await fromS3(deps, () =>
    deps.s3.send(new GetObjectCommand({ Bucket: deps.bucket, Key: key })),
  );
  const entry = firstJsonObject(
    await fromS3(deps, async () => (await out.Body?.transformToString()) ?? ''),
  );
  const done =
    isRecord(entry) &&
    entry.status === 'done' &&
    JSON.stringify(entry.keys) === JSON.stringify(keys) &&
    isRecord(entry.result);
  if (done) return entry.result as TagResult;
  throw alreadyTaken();
};

/** NFR-7: the object must carry the caller's `owner-sub` metadata (set by the app on upload). */
const loadPhoto = async (deps: TagDeps, sub: string, key: string): Promise<Photo> => {
  // Missing and not-yours answer alike, so the error never reveals whether a key exists.
  const unavailable = () => new AppError('VALIDATION_ERROR', 'A photo is not available.');
  const out = await fromS3(
    deps,
    () => deps.s3.send(new GetObjectCommand({ Bucket: deps.bucket, Key: key })),
    // With no s3:ListBucket on fitchecks/, a missing object answers 403 AccessDenied.
    { NoSuchKey: unavailable(), AccessDenied: unavailable() },
  );
  const refuse = (error: AppError) => {
    if (out.Body instanceof Readable) out.Body.destroy(); // an unread body holds a pooled socket
    return error;
  };
  const tooLarge = 'Photos must be at most 3.75 MB.';
  if (out.Metadata?.['owner-sub'] !== sub) throw refuse(unavailable());
  if ((out.ContentLength ?? 0) > MAX_IMAGE_BYTES) {
    throw refuse(new AppError('VALIDATION_ERROR', tooLarge));
  }
  const bytes = await fromS3(
    deps,
    async () => (await out.Body?.transformToByteArray()) ?? new Uint8Array(),
  );
  if (bytes.length > MAX_IMAGE_BYTES) throw new AppError('VALIDATION_ERROR', tooLarge);
  const head = Buffer.from(bytes.subarray(0, 12)).toString('hex');
  const format = MAGIC.find(([magic]) => magic.test(head))?.[1];
  if (!format) throw new AppError('VALIDATION_ERROR', 'Photos must be JPEG, PNG, WebP or GIF.');
  if (deps.nvidia && format !== 'jpeg' && format !== 'png') {
    throw new AppError('VALIDATION_ERROR', 'Photos must be JPEG or PNG.');
  }
  return { format, bytes };
};

/** Converse messages as OpenAI-style chat messages (images as base64 data URLs). */
const toChat = (messages: Message[]) => [
  { role: 'system', content: SYSTEM_PROMPT },
  ...messages.map(({ role, content = [] }) => ({
    role,
    content:
      role === 'user'
        ? content.map((block) => {
            const bytes = block.image?.source?.bytes;
            return block.image && bytes
              ? {
                  type: 'image_url',
                  image_url: {
                    url: `data:image/${block.image.format};base64,${Buffer.from(bytes).toString('base64')}`,
                  },
                }
              : { type: 'text', text: block.text ?? '' };
          })
        : content.map((block) => block.text ?? '').join(''),
  })),
];

/**
 * One chat completion on NVIDIA's hosted API, thinking off. A 202 is polled on the status endpoint.
 * ponytail: the hosted endpoint's image size and count limits are not published; the app sends
 * 1600 px JPEGs of a few hundred KB, and a refusal surfaces as TAGGING_FAILED.
 */
const nvidiaChat = async (deps: TagDeps, nv: NvidiaConfig, messages: Message[]): Promise<Reply> => {
  const failed = (httpStatus?: number) => {
    deps.log?.({ service: 'nvidia', ...(httpStatus === undefined ? {} : { httpStatus }) });
    if (httpStatus === 429) {
      return new AppError('RATE_LIMITED', 'Too many tagging requests. Try again in a minute.');
    }
    if (httpStatus === undefined || httpStatus >= 500) {
      return new AppError(
        'NETWORK_OFFLINE',
        'Tagging is unavailable right now. Try again shortly.',
      );
    }
    return new AppError('TAGGING_FAILED', 'Tagging failed.');
  };
  const signal = AbortSignal.timeout(NVIDIA_TIMEOUT_MS);
  const headers = {
    Authorization: `Bearer ${nv.apiKey}`,
    Accept: 'application/json',
    'Content-Type': 'application/json',
  };
  let res: Response;
  try {
    res = await nv.fetch(`${NVIDIA_API}/chat/completions`, {
      method: 'POST',
      headers,
      signal,
      body: JSON.stringify({
        model: nv.model,
        messages: toChat(messages),
        max_tokens: MAX_TOKENS,
        temperature: 0,
        stream: false,
        chat_template_kwargs: { enable_thinking: false },
      }),
    });
    while (res.status === 202) {
      const id = res.headers.get('NVCF-REQID');
      if (!id) throw failed(202);
      await nv.sleep(NVIDIA_POLL_MS);
      res = await nv.fetch(`${NVIDIA_API}/status/${encodeURIComponent(id)}`, { headers, signal });
    }
  } catch (e) {
    throw e instanceof AppError ? e : failed(); // network failure or timeout
  }
  if (!res.ok) throw failed(res.status);
  const out: unknown = await res.json().catch(() => undefined);
  const choice: unknown = isRecord(out) && Array.isArray(out.choices) ? out.choices[0] : undefined;
  if (!isRecord(choice)) throw failed(res.status);
  const message = isRecord(choice.message) ? choice.message : {};
  const text = typeof message.content === 'string' ? message.content : '';
  // With thinking on, the reasoning comes first in a <think> block; only the answer is parsed.
  return {
    text: text.replace(/<think>[\s\S]*?<\/think>/g, '').trim(),
    cutOff: choice.finish_reason === 'length',
  };
};

/** One model call (NVIDIA when configured, else Converse): its text, and whether it was cut off. */
const converse = async (deps: TagDeps, messages: Message[]): Promise<Reply> => {
  if (deps.nvidia) return nvidiaChat(deps, deps.nvidia, messages);
  try {
    const out = await deps.bedrock.send(
      new ConverseCommand({
        modelId: deps.modelId,
        system: [{ text: SYSTEM_PROMPT }],
        messages,
        inferenceConfig: { temperature: 0, maxTokens: MAX_TOKENS },
      }),
    );
    const text = out.output?.message?.content?.map((block) => block.text ?? '').join('') ?? '';
    return { text, cutOff: out.stopReason === 'max_tokens' };
  } catch (e) {
    const name = errorName(e);
    deps.log?.({ awsError: name, service: 'bedrock' });
    if (name === 'ThrottlingException') {
      throw new AppError('RATE_LIMITED', 'Too many tagging requests. Try again in a minute.');
    }
    if (BEDROCK_TRANSIENT.includes(name)) {
      throw new AppError('NETWORK_OFFLINE', 'Tagging is unavailable right now. Try again shortly.');
    }
    throw new AppError('TAGGING_FAILED', 'Tagging failed.');
  }
};

/** The first {...} in [text] that parses as JSON (string-aware brace matching), or undefined. */
export const firstJsonObject = (text: string): unknown => {
  for (let start = text.indexOf('{'); start !== -1; start = text.indexOf('{', start + 1)) {
    let depth = 0;
    let inString = false;
    for (let i = start; i < text.length; i++) {
      const c = text[i];
      if (inString) {
        if (c === '\\') i++;
        else if (c === '"') inString = false;
      } else if (c === '"') inString = true;
      else if (c === '{') depth++;
      else if (c === '}' && --depth === 0) {
        try {
          return JSON.parse(text.slice(start, i + 1)) as unknown;
        } catch {
          break;
        }
      }
    }
  }
  return undefined;
};

/** Trimmed and cut to MAX_NAME code points (an emoji is never split); blank → undefined. */
const toName = (v: unknown) => {
  const name = typeof v === 'string' ? [...v.trim()].slice(0, MAX_NAME).join('').trim() : '';
  return name === '' ? undefined : name;
};
const optionalText = (v: unknown) => (typeof v === 'string' ? v.trim() : '');
/** 0..1 as is, a percentage (1, 100] scaled down, anything else 0.5. */
const toConfidence = (v: unknown) => {
  if (typeof v !== 'number') return 0.5;
  if (v >= 0 && v <= 1) return v;
  return v > 1 && v <= 100 ? v / 100 : 0.5;
};
const isIntegerList = (v: unknown): v is number[] =>
  Array.isArray(v) && v.every((x) => Number.isInteger(x));

/** An item, or undefined when it has no usable name, category or photo index list. */
const toItem = (v: unknown): ModelItem | undefined => {
  if (!isRecord(v)) return undefined;
  const name = toName(v.name);
  const { category, sourcePhotoIndexes } = v;
  if (name === undefined || typeof category !== 'string' || !isIntegerList(sourcePhotoIndexes)) {
    return undefined;
  }
  return {
    name,
    category: category.trim().toUpperCase(),
    description: optionalText(v.description),
    wornOn: optionalText(v.wornOn),
    sourcePhotoIndexes,
    confidence: toConfidence(v.confidence),
  };
};

const toSkipped = (v: unknown): SkippedItem | undefined => {
  const name = isRecord(v) ? toName(v.name) : undefined;
  const category = isRecord(v) ? v.category : undefined;
  return name !== undefined && typeof category === 'string'
    ? { name, category: category.trim().toUpperCase() }
    : undefined;
};

/**
 * The usable part of the model's answer, item by item. Undefined (invalid: retry once) unless the
 * answer was complete and its root is an object with an items list.
 */
const parseAnswer = (reply: Reply): ModelAnswer | undefined => {
  const root = reply.cutOff ? undefined : firstJsonObject(reply.text);
  if (!isRecord(root) || !Array.isArray(root.items)) return undefined;
  const rawSkipped: unknown[] = Array.isArray(root.skipped) ? root.skipped : [];
  const items = root.items.map(toItem).filter((i) => i !== undefined);
  const skipped = rawSkipped.map(toSkipped).filter((s) => s !== undefined);
  const dropped = root.items.length + rawSkipped.length - items.length - skipped.length;
  return { items, skipped, dropped };
};

/** BR-10 defence in depth: only allowlisted categories are tracked; everything else is skipped. */
const keepAllowed = (answer: ModelAnswer, photoCount: number, maxItems: number) => {
  const items: TaggedItem[] = [];
  const skipped = [...answer.skipped];
  for (const item of answer.items) {
    const { category } = item;
    if (!isAllowedCategory(category)) {
      skipped.push({ name: item.name, category });
      continue;
    }
    const indexes = [...new Set(item.sourcePhotoIndexes)].filter((i) => i >= 0 && i < photoCount);
    items.push({ ...item, category, sourcePhotoIndexes: indexes });
  }
  return { items: items.slice(0, maxItems), skipped: skipped.slice(0, MAX_SKIPPED) };
};

/**
 * A1 / BR-3: ONE AI call per trip. Tags the trip's fitcheck and item photos with one Converse
 * request (plus at most one retry) and filters by BR-10. The trip's ledger entry is created with
 * If-None-Match before Bedrock is called, so only one concurrent call can reach it; the entry is
 * released only when Bedrock fails before answering.
 */
export const tagFitcheck = async (
  deps: TagDeps,
  sub: string,
  args: unknown,
): Promise<TagResult | ErrorEnvelope> => {
  try {
    const { tripId, keys } = parseArgs(args);
    if (!SUB_ID.test(sub)) throw new AppError('VALIDATION_ERROR', 'Caller identity is not usable.');

    // Listed rather than HeadObject'd: ListBucket is granted for this prefix only, and a HEAD on a
    // missing key could answer 403 instead of 404. One listing serves the trip and the daily cap.
    // ponytail: linear in the user's ledger objects and sees only the first 1000 (past that the
    // If-None-Match put still holds BR-3, but the cap undercounts and a lost response is not
    // recovered); beyond 1000 trips count from dated keys (tagging-ledger/<sub>/<day>/...).
    const prefix = `tagging-ledger/${sub}/`;
    const ledgerKey = `${prefix}${tripId}.json`;
    const listed = await fromS3(
      deps,
      () =>
        deps.s3.send(
          new ListObjectsV2Command({ Bucket: deps.bucket, Prefix: prefix, MaxKeys: 1000 }),
        ),
      ledgerFaults(),
    );
    const entries = listed.Contents ?? [];
    if (entries.some((o) => o.Key === ledgerKey)) return await storedResult(deps, ledgerKey, keys);
    const dayAgo = deps.now().getTime() - DAY_MS;
    const today = entries.filter((o) => (o.LastModified?.getTime() ?? 0) > dayAgo).length;
    if (today >= deps.maxPerDay) {
      throw new AppError('RATE_LIMITED', 'Too many taggings today. Try again later.');
    }

    // Before the reservation, so a bad photo does not spend the trip's call.
    // ponytail: sequential reads (~6 small objects); parallelise if photo loading shows in latency.
    const photos: Photo[] = [];
    for (const key of keys) photos.push(await loadPhoto(deps, sub, key));

    // ponytail: a Lambda killed mid-call (timeout) never releases its 'pending' entry, so that trip
    // cannot be tagged again; free stale pending entries with an If-Match overwrite if that shows up.
    const entry = { tripId, at: deps.now().toISOString(), keys };
    await fromS3(deps, () => putLedger(deps, ledgerKey, { status: 'pending', ...entry }, '*'), {
      ...ledgerFaults(),
      PreconditionFailed: alreadyTaken(), // a concurrent call for this trip reserved it first
    });

    const request: Message = {
      role: 'user',
      content: [
        ...photos.flatMap(({ format, bytes }, i): ContentBlock[] => [
          { text: `photo ${i} (${i === 0 ? 'full fitcheck' : 'item photo'})` },
          { image: { format, source: { bytes } } },
        ]),
        { text: instruction(deps.maxItems) },
      ],
    };
    const started = deps.now().getTime();
    // The call is spent once the model has answered; failing before that frees the trip for a retry.
    const first = await converse(deps, [request]).catch(async (e: unknown) => {
      await bestEffort(deps, 'release', () =>
        deps.s3.send(new DeleteObjectCommand({ Bucket: deps.bucket, Key: ledgerKey })),
      );
      throw e;
    });
    let answer = parseAnswer(first);
    const attempts = answer ? 1 : 2;
    if (!answer) {
      answer = parseAnswer(
        await converse(deps, [
          request,
          // Converse refuses blank text blocks.
          { role: 'assistant', content: [{ text: first.text.trim() || '(no answer)' }] },
          { role: 'user', content: [{ text: first.cutOff ? CUT_OFF_RETRY : STRICT_RETRY }] },
        ]),
      );
    }
    if (!answer) {
      const invalid = { status: 'invalid', ...entry, modelId: deps.modelId, attempts };
      await bestEffort(deps, 'invalid', () => putLedger(deps, ledgerKey, invalid));
      throw new AppError(
        'TAGGING_INVALID_OUTPUT',
        'Model output did not match the schema after one retry.',
      );
    }
    const result: TagResult = {
      ...keepAllowed(answer, photos.length, deps.maxItems),
      modelId: deps.modelId,
    };
    // If this write fails the 'pending' entry stays and still blocks a re-tagging.
    const done = {
      status: 'done',
      ...entry,
      modelId: deps.modelId,
      itemCount: result.items.length,
      skippedCount: result.skipped.length,
      result,
    };
    await bestEffort(deps, 'done', () => putLedger(deps, ledgerKey, done));

    deps.log?.({
      photos: photos.length,
      bytes: photos.reduce((sum, p) => sum + p.bytes.length, 0),
      attempts,
      dropped: answer.dropped,
      bedrockMs: deps.now().getTime() - started,
    });
    return result;
  } catch (e) {
    if (!(e instanceof AppError)) deps.log?.({ error: errorName(e) });
    return errorEnvelope(e, 'Tagging failed.', 'TAGGING_FAILED');
  }
};
