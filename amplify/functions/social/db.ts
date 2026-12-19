import {
  GetCommand,
  PutCommand,
  QueryCommand,
  TransactWriteCommand,
  type DynamoDBDocumentClient,
} from '@aws-sdk/lib-dynamodb';
import type { Db, Row } from './logic';

/** TransactWriteItems takes at most 100 actions. */
const TRANSACTION_LIMIT = 100;

/** [Db] over the social table (string keys `pk`, `sk`), strongly consistent reads. */
export const dynamoDb = (doc: DynamoDBDocumentClient, table: string): Db => ({
  get: async (key) => {
    const out = await doc.send(
      new GetCommand({ TableName: table, Key: key, ConsistentRead: true }),
    );
    return out.Item as Row | undefined;
  },

  query: async (pk, prefix) => {
    const rows: Row[] = [];
    let start: Record<string, unknown> | undefined;
    do {
      const out = await doc.send(
        new QueryCommand({
          TableName: table,
          // begins_with does not take an empty string.
          KeyConditionExpression: prefix ? 'pk = :pk AND begins_with(sk, :p)' : 'pk = :pk',
          ExpressionAttributeValues: prefix ? { ':pk': pk, ':p': prefix } : { ':pk': pk },
          ExclusiveStartKey: start,
          ConsistentRead: true,
        }),
      );
      rows.push(...((out.Items ?? []) as Row[]));
      start = out.LastEvaluatedKey;
    } while (start);
    return rows;
  },

  // ponytail: atomic per 100 rows only (a share with more than ~95 messages is deleted in several
  // transactions); a half-deleted chat is retried by the next end/delete call.
  write: async (puts, deletes = []) => {
    const actions = [
      ...puts.map((Item) => ({ Put: { TableName: table, Item } })),
      ...deletes.map((Key) => ({ Delete: { TableName: table, Key } })),
    ];
    for (let i = 0; i < actions.length; i += TRANSACTION_LIMIT) {
      await doc.send(
        new TransactWriteCommand({ TransactItems: actions.slice(i, i + TRANSACTION_LIMIT) }),
      );
    }
  },

  putIfAbsent: async (row) => {
    try {
      await doc.send(
        new PutCommand({
          TableName: table,
          Item: row,
          ConditionExpression: 'attribute_not_exists(pk)',
        }),
      );
      return true;
    } catch (e) {
      if (e instanceof Error && e.name === 'ConditionalCheckFailedException') return false;
      throw e;
    }
  },
});
