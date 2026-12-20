// TC-20, offline part (BR-5): the synthesized schema leaves every record to its owner. The two-user
// check against a deployed AppSync API is listed under "Not executed" in docs/TEST_REPORT.md.
import { describe, expect, it } from 'vitest';
import { schema } from './resource';

const lines = schema
  .transform()
  .schema.split('\n')
  .map((l) => l.trim());

describe('TC-20 records are owner-only (BR-5)', () => {
  it.each(['Trip', 'Item', 'Check', 'LostCase'])(
    '%s can be read and written only by its owner',
    (model) => {
      expect(lines.filter((l) => l.startsWith(`type ${model} `))).toEqual([
        `type ${model} @model @auth(rules: [{allow: owner, ownerField: "owner"}])`,
      ]);
    },
  );

  // The app picks record ids (offline first). With field auth on `owner`, create checks every input
  // field against the owner's allowed fields, and an implicit `id` is not among them: "Unauthorized
  // on [id]" on the deployed API (2026-12-20). A declared `id` is.
  it.each(['Trip', 'Item', 'Check', 'LostCase'])(
    '%s declares `id`, so a client id is allowed',
    (model) => {
      const start = lines.findIndex((l) => l.startsWith(`type ${model} `));
      const body = lines.slice(start, lines.indexOf('}', start));
      expect(body.filter((l) => l.startsWith('id: ID!'))).toHaveLength(1);
    },
  );

  it('no record can be handed to another account: `owner` is read and delete only', () => {
    const owners = lines.filter((l) => l.startsWith('owner:'));
    expect(owners).toHaveLength(4);
    for (const field of owners) {
      expect(field).toBe(
        'owner: String @auth(rules: [{allow: owner, operations: [read, delete], ownerField: "owner"}])',
      );
    }
  });

  it('every custom operation needs a signed-in user (identity comes from the token)', () => {
    const operations = lines.filter((l) => l.includes('@function('));
    expect(operations.map((l) => l.slice(0, l.search(/[(:]/))).sort()).toEqual(
      [
        'pushPositions',
        'getTripPath',
        'findPlacesAlong',
        'tagFitcheck',
        'deleteTripData',
        // F9 (TC-41 to TC-46): friendship and share participation are checked in the Lambda.
        'getSocial',
        'setProfile',
        'addFriend',
        'acceptFriend',
        'removeFriend',
        'setPresence',
        'shareLost',
        'getShare',
        'sendMessage',
        'endShare',
        'deleteTripShares',
      ].sort(),
    );
    for (const operation of operations) {
      expect(operation).toMatch(/@auth\(rules: \[\{allow: private\}\]\)$/);
    }
  });
});
