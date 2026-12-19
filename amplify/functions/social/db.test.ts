// The DynamoDB adapter's own rules: every page, no empty begins_with, transactions of at most 100,
// and "already exists" as false rather than an error.
import {
  DynamoDBDocumentClient,
  PutCommand,
  QueryCommand,
  TransactWriteCommand,
} from '@aws-sdk/lib-dynamodb';
import { DynamoDBClient } from '@aws-sdk/client-dynamodb';
import { mockClient } from 'aws-sdk-client-mock';
import { beforeEach, describe, expect, it } from 'vitest';
import { dynamoDb } from './db';

const ddb = mockClient(DynamoDBDocumentClient);
const db = dynamoDb(DynamoDBDocumentClient.from(new DynamoDBClient({ region: 'ap-south-1' })), 't');
const row = (n: number) => ({ pk: 'USER#a', sk: `MSG#${String(n).padStart(3, '0')}` });

beforeEach(() => ddb.reset());

describe('dynamoDb', () => {
  it('query follows LastEvaluatedKey to the last page', async () => {
    ddb
      .on(QueryCommand)
      .resolvesOnce({ Items: [row(1)], LastEvaluatedKey: row(1) })
      .resolvesOnce({ Items: [row(2)] });
    expect(await db.query('USER#a', 'MSG#')).toEqual([row(1), row(2)]);
    const [first, second] = ddb.commandCalls(QueryCommand).map((c) => c.args[0].input);
    expect(first.KeyConditionExpression).toBe('pk = :pk AND begins_with(sk, :p)');
    expect(second.ExclusiveStartKey).toEqual(row(1));
  });

  it('query without a prefix sends no begins_with (DynamoDB rejects an empty one)', async () => {
    ddb.on(QueryCommand).resolves({ Items: [] });
    expect(await db.query('USER#a', '')).toEqual([]);
    const input = ddb.commandCalls(QueryCommand)[0].args[0].input;
    expect(input.KeyConditionExpression).toBe('pk = :pk');
    expect(input.ExpressionAttributeValues).toEqual({ ':pk': 'USER#a' });
  });

  it('write splits 250 actions into transactions of 100, 100 and 50, puts first', async () => {
    ddb.on(TransactWriteCommand).resolves({});
    const rows = Array.from({ length: 250 }, (_, i) => row(i));
    await db.write(rows.slice(0, 1), rows.slice(1));
    const sizes = ddb
      .commandCalls(TransactWriteCommand)
      .map((c) => c.args[0].input.TransactItems?.length);
    expect(sizes).toEqual([100, 100, 50]);
    expect(
      ddb.commandCalls(TransactWriteCommand)[0].args[0].input.TransactItems?.[0],
    ).toHaveProperty('Put');
  });

  it('write with nothing to do sends nothing', async () => {
    await db.write([]);
    expect(ddb.calls()).toHaveLength(0);
  });

  it('putIfAbsent is false when the key exists and rethrows anything else', async () => {
    const exists = Object.assign(new Error('The conditional request failed'), {
      name: 'ConditionalCheckFailedException',
    });
    ddb.on(PutCommand).rejectsOnce(exists).rejectsOnce(new Error('network'));
    expect(await db.putIfAbsent(row(1))).toBe(false);
    await expect(db.putIfAbsent(row(1))).rejects.toThrow('network');
    expect(ddb.commandCalls(PutCommand)[0].args[0].input.ConditionExpression).toBe(
      'attribute_not_exists(pk)',
    );
  });
});
