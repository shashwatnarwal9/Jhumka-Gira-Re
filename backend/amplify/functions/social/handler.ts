import { randomInt, randomUUID } from 'node:crypto';
import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import { DynamoDBDocumentClient } from '@aws-sdk/lib-dynamodb';
import { AppError, errorName } from '../../shared/lambda';
import { dynamoDb } from './db';
import {
  CODE_ALPHABET,
  acceptFriend,
  addFriend,
  deleteTripShares,
  endShare,
  getShare,
  getSocial,
  removeFriend,
  requireSub,
  sendMessage,
  setPresence,
  setProfile,
  shareLost,
  toEnvelope,
  type ErrorEnvelope,
  type SocialDeps,
} from './logic';

const table = process.env.SOCIAL_TABLE;
// Fail at cold start rather than answer every call with a misleading error code.
if (!table) throw new Error('SOCIAL_TABLE is not set');

const deps: SocialDeps = {
  db: dynamoDb(DynamoDBDocumentClient.from(new DynamoDBClient()), table),
  now: () => new Date(),
  newId: () => randomUUID(),
  newCode: () =>
    Array.from({ length: 6 }, () => CODE_ALPHABET[randomInt(CODE_ALPHABET.length)]).join(''),
};

type Operation = (deps: SocialDeps, sub: string, args: unknown) => Promise<object>;
const operations: Partial<Record<string, Operation>> = {
  getSocial: (d, sub) => getSocial(d, sub),
  setProfile,
  addFriend,
  acceptFriend,
  removeFriend,
  setPresence,
  shareLost,
  getShare,
  sendMessage,
  endShare,
  deleteTripShares,
};

type SocialEvent = {
  fieldName?: unknown; // Amplify's a.handler.function() resolver sends fieldName at the top level
  info?: { fieldName?: unknown }; // a direct AppSync Lambda resolver sends info.fieldName
  identity?: unknown;
  arguments?: unknown;
};

const run = async (op: unknown, event: SocialEvent): Promise<object> => {
  const sub = requireSub(event.identity);
  // Own keys only: "toString" or "constructor" must not reach Object.prototype.
  const operation =
    typeof op === 'string' && Object.hasOwn(operations, op) ? operations[op] : undefined;
  if (!operation) throw new AppError('VALIDATION_ERROR', 'Unknown operation.');
  return operation(deps, sub, event.arguments);
};

/** Operation, duration and error code or AWS error name: never names, positions or messages. */
export const handler = async (event: SocialEvent): Promise<object> => {
  const started = Date.now();
  const op = event.fieldName ?? event.info?.fieldName;
  let failure: Record<string, string> = {};
  const result = await run(op, event).catch((e: unknown): ErrorEnvelope => {
    const envelope = toEnvelope(e);
    failure = {
      code: envelope.error.code,
      ...(e instanceof AppError ? {} : { awsError: errorName(e) }),
    };
    return envelope;
  });
  console.log(JSON.stringify({ op, ms: Date.now() - started, ...failure }));
  return result;
};
