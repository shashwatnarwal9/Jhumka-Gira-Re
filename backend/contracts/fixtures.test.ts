// Contract fixtures must be self-consistent: the GraphQL (AWSJSON-as-string) form of each result
// parses to exactly the object form, and string/object forms of AWSJSON arguments agree.
import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const dir = join(__dirname, 'fixtures');
const files = readdirSync(dir).filter((f) => f.endsWith('.json'));

describe('contract fixtures', () => {
  it('exist', () => {
    expect(files.length).toBeGreaterThan(0);
  });

  it.each(files)('%s: graphql string form equals result', (file) => {
    const fixture = JSON.parse(readFileSync(join(dir, file), 'utf8'));
    const [op] = Object.keys(fixture.graphql.data);
    expect(JSON.parse(fixture.graphql.data[op])).toEqual(fixture.result);
  });
});
