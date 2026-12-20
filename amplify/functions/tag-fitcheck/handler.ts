import { BedrockRuntimeClient } from '@aws-sdk/client-bedrock-runtime';
import { S3Client } from '@aws-sdk/client-s3';
import { AppError, errorEnvelope, requireSub, type ErrorEnvelope } from '../../shared/lambda';
import { tagFitcheck, type TagResult } from './logic';

// Fail at cold start rather than answer every call with a misleading error code.
const env = (name: string): string => {
  const value = process.env[name];
  if (!value) throw new Error(`${name} is not set`);
  return value;
};
const count = (name: string, fallback?: string): number => {
  const value = Number(process.env[name] || fallback);
  if (!Number.isInteger(value) || value < 1) throw new Error(`${name} is not a count`);
  return value;
};
// TAGGING_PROVIDER picks the model: 'nvidia' (hosted Nemotron Nano Omni) or 'bedrock' (Nova Lite).
const useNvidia = env('TAGGING_PROVIDER') === 'nvidia';
const deps = {
  s3: new S3Client(),
  bedrock: new BedrockRuntimeClient(),
  ...(useNvidia && {
    nvidia: {
      apiKey: env('NVIDIA_API_KEY'), // an Amplify secret, resolved at cold start; never logged
      model: env('NVIDIA_MODEL_ID'),
      fetch,
      sleep: (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms)),
    },
  }),
  bucket: env('PHOTO_BUCKET'),
  modelId: useNvidia ? env('NVIDIA_MODEL_ID') : env('BEDROCK_MODEL_ID'),
  maxItems: count('MAX_ITEMS'),
  maxPerDay: count('MAX_TAGGINGS_PER_DAY', '20'),
  now: () => new Date(),
  log: (fields: Record<string, unknown>) => console.warn(JSON.stringify(fields)),
};

type TagEvent = {
  fieldName?: unknown; // Amplify's a.handler.function() resolver sends fieldName at the top level
  info?: { fieldName?: unknown }; // a direct AppSync Lambda resolver sends info.fieldName
  identity?: unknown;
  arguments?: unknown;
};
type TagOutcome = TagResult | ErrorEnvelope;

const run = async (op: unknown, event: TagEvent): Promise<TagOutcome> => {
  const sub = requireSub(event.identity);
  if (op !== 'tagFitcheck') throw new AppError('VALIDATION_ERROR', 'Unknown operation.');
  return tagFitcheck(deps, sub, event.arguments);
};

/** Counts and error codes only: never item names or photo data. */
const summary = (result: TagOutcome) =>
  'error' in result
    ? { code: result.error.code }
    : { items: result.items.length, skipped: result.skipped.length };

export const handler = async (event: TagEvent): Promise<TagOutcome> => {
  const started = Date.now();
  const op = event.fieldName ?? event.info?.fieldName;
  const result = await run(op, event).catch((e: unknown) =>
    errorEnvelope(e, 'Tagging failed.', 'TAGGING_FAILED'),
  );
  console.log(JSON.stringify({ op, ms: Date.now() - started, ...summary(result) }));
  return result;
};
