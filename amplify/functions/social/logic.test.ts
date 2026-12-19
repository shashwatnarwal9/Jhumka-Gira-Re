// TC-41 to TC-46 (F9, BR-11, BR-12): the social Lambda's rules over an in-memory table. Identity is
// always the `sub` argument; nothing in `args` can act for another user.
import { describe, expect, it } from 'vitest';
import {
  acceptFriend,
  addFriend,
  deleteTripShares,
  endShare,
  getShare,
  getSocial,
  removeFriend,
  sendMessage,
  setPresence,
  setProfile,
  shareLost,
  type Db,
  type Key,
  type Row,
  type SocialDeps,
} from './logic';

const T0 = new Date('2026-12-19T10:00:00.000Z');
const [A, B, C] = ['sub-a', 'sub-b', 'sub-c'];

/** The table as a sorted map; `write` applies puts then deletes, like one transaction. */
const memoryDb = () => {
  const rows = new Map<string, Row>();
  const id = (k: Key) => `${k.pk}|${k.sk}`;
  const db: Db = {
    get: async (k) => structuredClone(rows.get(id(k))),
    query: async (pk, prefix) =>
      [...rows.values()]
        .filter((r) => r.pk === pk && r.sk.startsWith(prefix))
        .sort((a, b) => (a.sk < b.sk ? -1 : a.sk > b.sk ? 1 : 0))
        .map((r) => structuredClone(r)),
    write: async (puts, deletes = []) => {
      for (const r of puts) rows.set(id(r), structuredClone(r));
      for (const k of deletes) rows.delete(id(k));
    },
    putIfAbsent: async (r) => {
      if (rows.has(id(r))) return false;
      rows.set(id(r), structuredClone(r));
      return true;
    },
  };
  return { db, rows };
};

const setup = (codes = ['K7Q2MX', 'B3NR8T', 'H4WZ9P', 'M5TX2C']) => {
  const { db, rows } = memoryDb();
  let now = T0;
  let ids = 0;
  const deps: SocialDeps = {
    db,
    now: () => now,
    newId: () => `id-${++ids}`,
    newCode: () => codes.shift() ?? 'ZZZZZZ',
  };
  const advance = (ms: number) => {
    now = new Date(now.getTime() + ms);
  };
  const keys = (prefix: string) => [...rows.keys()].filter((k) => k.startsWith(prefix)).sort();
  return { deps, rows, advance, keys };
};

const name = async (deps: SocialDeps, sub: string, n: string) =>
  (await setProfile(deps, sub, { name: n })).profile.code;

/** a asks b (by b's code), b accepts. */
const befriend = async (deps: SocialDeps, a: string, b: string, bCode: string) => {
  await addFriend(deps, a, { code: bCode });
  await acceptFriend(deps, b, { friendId: a });
};

const snapshot = (over: Record<string, unknown> = {}) => ({
  itemName: 'silver jhumka, left ear',
  windowStart: '2026-12-19T07:10:00.000Z',
  windowEnd: '2026-12-19T07:40:00.000Z',
  path: [
    { lat: 28.6315, lng: 77.2146 },
    { lat: 28.6334, lng: 77.2166 },
  ],
  places: [
    {
      placeId: 'demo-shop-y',
      title: 'Shop Y',
      address: 'Block C, Connaught Place',
      lat: 28.63342,
      lng: 77.21664,
      phone: '+91 00000 00002',
      distanceM: 12,
      nearbyS: 900,
      estimate: 0.53,
    },
  ],
  ...over,
});

/** A, B and C named; A-B and A-C friends. */
const trio = async () => {
  const s = setup();
  await name(s.deps, A, 'Asha');
  const bCode = await name(s.deps, B, 'Bilal');
  const cCode = await name(s.deps, C, 'Chitra');
  await befriend(s.deps, A, B, bCode);
  await befriend(s.deps, A, C, cCode);
  return { ...s, bCode, cCode };
};

const code = (p: Promise<unknown>) =>
  p.then(
    () => 'resolved',
    (e: { code?: string }) => e.code,
  );

describe('TC-41 name and friend code (FR-9.1)', () => {
  it('the first name gets a 6-character code; a rename keeps it', async () => {
    const { deps } = setup();
    const first = await setProfile(deps, A, { name: '  Asha  ' });
    expect(first.profile).toEqual({ name: 'Asha', code: 'K7Q2MX', sharing: false });
    const renamed = await setProfile(deps, A, { name: 'Asha K' });
    expect(renamed.profile).toEqual({ name: 'Asha K', code: 'K7Q2MX', sharing: false });
  });

  it('a null name or sharing keeps the current value (optional arguments may arrive as null)', async () => {
    const { deps } = setup();
    await setProfile(deps, A, { name: 'Riya', sharing: true });
    expect((await setProfile(deps, A, { name: null, sharing: null })).profile).toMatchObject({
      name: 'Riya',
      sharing: true,
    });
  });

  it('a code someone already holds is skipped, so codes stay unique', async () => {
    const { deps } = setup(['K7Q2MX', 'K7Q2MX', 'B3NR8T']);
    expect(await name(deps, A, 'Asha')).toBe('K7Q2MX');
    expect(await name(deps, B, 'Bilal')).toBe('B3NR8T');
  });

  it.each([
    ['no name', {}],
    ['a blank name', { name: '   ' }],
    ['a 41-character name', { name: 'x'.repeat(41) }],
    ['a name that is not text', { name: 42 }],
  ])('refuses %s (VALIDATION_ERROR) and stores nothing', async (_, args) => {
    const { deps, rows } = setup();
    expect(await code(setProfile(deps, A, args))).toBe('VALIDATION_ERROR');
    expect(rows.size).toBe(0);
  });

  it('a code is matched in any case and spacing', async () => {
    const { deps } = setup();
    await name(deps, A, 'Asha');
    await name(deps, B, 'Bilal'); // B3NR8T
    const { friend } = await addFriend(deps, A, { code: ' b3n r8t ' });
    expect(friend).toEqual({ id: B, name: 'Bilal', state: 'REQUESTED', location: null });
  });

  it('refuses an unknown code (FRIEND_CODE_UNKNOWN), your own code and a malformed one', async () => {
    const { deps } = setup();
    const own = await name(deps, A, 'Asha');
    expect(await code(addFriend(deps, A, { code: 'QQQQQQ' }))).toBe('FRIEND_CODE_UNKNOWN');
    expect(await code(addFriend(deps, A, { code: own }))).toBe('VALIDATION_ERROR');
    expect(await code(addFriend(deps, A, { code: 'K7Q2M0' }))).toBe('VALIDATION_ERROR');
  });

  it('adding a friend before picking a name is refused', async () => {
    const { deps } = setup();
    const bCode = await name(deps, B, 'Bilal');
    expect(await code(addFriend(deps, A, { code: bCode }))).toBe('VALIDATION_ERROR');
  });
});

describe('TC-42 friend requests need consent (FR-9.2)', () => {
  it('a request is REQUESTED for the sender and INCOMING for the receiver', async () => {
    const { deps } = setup();
    await name(deps, A, 'Asha');
    const bCode = await name(deps, B, 'Bilal');
    await addFriend(deps, A, { code: bCode });
    expect((await getSocial(deps, A)).friends).toEqual([
      { id: B, name: 'Bilal', state: 'REQUESTED', location: null },
    ]);
    expect((await getSocial(deps, B)).friends).toEqual([
      { id: A, name: 'Asha', state: 'INCOMING', location: null },
    ]);
  });

  it('accepting makes both FRIENDS; the sender cannot accept their own request', async () => {
    const { deps } = setup();
    await name(deps, A, 'Asha');
    const bCode = await name(deps, B, 'Bilal');
    await addFriend(deps, A, { code: bCode });
    expect(await code(acceptFriend(deps, A, { friendId: B }))).toBe('VALIDATION_ERROR');
    expect(await code(acceptFriend(deps, C, { friendId: A }))).toBe('VALIDATION_ERROR');
    const { friend } = await acceptFriend(deps, B, { friendId: A });
    expect(friend.state).toBe('FRIENDS');
    expect((await getSocial(deps, A)).friends[0].state).toBe('FRIENDS');
  });

  it('adding someone who already asked you accepts their request', async () => {
    const { deps } = setup();
    const aCode = await name(deps, A, 'Asha');
    const bCode = await name(deps, B, 'Bilal');
    await addFriend(deps, A, { code: bCode });
    const { friend } = await addFriend(deps, B, { code: aCode });
    expect(friend.state).toBe('FRIENDS');
    expect((await getSocial(deps, A)).friends[0].state).toBe('FRIENDS');
  });

  it('asking twice changes nothing', async () => {
    const { deps, keys } = setup();
    await name(deps, A, 'Asha');
    const bCode = await name(deps, B, 'Bilal');
    await addFriend(deps, A, { code: bCode });
    const before = keys('USER#');
    const { friend } = await addFriend(deps, A, { code: bCode });
    expect(friend.state).toBe('REQUESTED');
    expect(keys('USER#')).toEqual(before);
  });

  it('removing deletes both sides and ends only the searches between the two', async () => {
    const { deps, keys } = await trio();
    const ab = (await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: snapshot() })).share
      .id;
    const ac = (await shareLost(deps, A, { friendId: C, tripId: 't1', snapshot: snapshot() })).share
      .id;
    await sendMessage(deps, B, { shareId: ab, text: 'On my way' });

    expect(await removeFriend(deps, B, { friendId: A })).toEqual({ removed: true });

    expect(keys(`USER#${A}|FRIEND#`)).toEqual([`USER#${A}|FRIEND#${C}`]);
    expect(keys(`USER#${B}|FRIEND#`)).toEqual([]);
    expect(keys(`SHARE#${ab}|`)).toEqual([]);
    expect(keys(`USER#${A}|SHARE#`)).toEqual([`USER#${A}|SHARE#${ac}`]);
    expect(keys(`USER#${B}|SHARE#`)).toEqual([]);
    expect(keys(`SHARE#${ac}|`)).toHaveLength(1);
  });

  it('declining or cancelling a request is the same removal', async () => {
    const { deps, keys } = setup();
    await name(deps, A, 'Asha');
    const bCode = await name(deps, B, 'Bilal');
    await addFriend(deps, A, { code: bCode });
    await removeFriend(deps, B, { friendId: A });
    expect(keys('USER#').filter((k) => k.includes('FRIEND#'))).toEqual([]);
  });

  it('refuses a malformed friendId', async () => {
    const { deps } = setup();
    expect(await code(removeFriend(deps, A, { friendId: 'x|y' }))).toBe('VALIDATION_ERROR');
    expect(await code(acceptFriend(deps, A, {}))).toBe('VALIDATION_ERROR');
  });
});

describe('TC-43 location reaches friends only, only rounded, only while on (FR-9.3, FR-9.4, BR-11)', () => {
  it('is refused while sharing is off, and nothing is stored', async () => {
    const { deps, keys } = setup();
    await name(deps, A, 'Asha');
    expect(await code(setPresence(deps, A, { lat: 28.6, lng: 77.2 }))).toBe('FORBIDDEN');
    expect(await code(setPresence(deps, C, { lat: 28.6, lng: 77.2 }))).toBe('FORBIDDEN');
    expect(keys(`USER#${A}|PRESENCE`)).toEqual([]);
  });

  it('is stored rounded to 3 decimals with a 24 h expiry', async () => {
    const { deps, rows } = setup();
    await name(deps, A, 'Asha');
    await setProfile(deps, A, { sharing: true });
    const { presence } = await setPresence(deps, A, { lat: 28.633421, lng: 77.216644 });
    expect(presence).toEqual({ lat: 28.633, lng: 77.217, at: T0.toISOString() });
    expect(rows.get(`USER#${A}|PRESENCE`)).toMatchObject({
      lat: 28.633,
      lng: 77.217,
      expiresAt: T0.getTime() / 1000 + 24 * 3600,
    });
  });

  it('friends see it with its time; a pending request does not', async () => {
    const { deps } = await trio();
    const dCode = await name(deps, 'sub-d', 'Dev');
    await addFriend(deps, A, { code: dCode }); // pending
    await setProfile(deps, A, { sharing: true });
    await setPresence(deps, A, { lat: 28.6334, lng: 77.2166 });

    const seen = { lat: 28.633, lng: 77.217, at: T0.toISOString() };
    expect((await getSocial(deps, B)).friends).toEqual([
      { id: A, name: 'Asha', state: 'FRIENDS', location: seen },
    ]);
    expect((await getSocial(deps, 'sub-d')).friends).toEqual([
      { id: A, name: 'Asha', state: 'INCOMING', location: null },
    ]);
  });

  it('switching off deletes the stored position at once', async () => {
    const { deps, keys } = await trio();
    await setProfile(deps, A, { sharing: true });
    await setPresence(deps, A, { lat: 28.6334, lng: 77.2166 });
    const { profile } = await setProfile(deps, A, { sharing: false });
    expect(profile.sharing).toBe(false);
    expect(keys(`USER#${A}|PRESENCE`)).toEqual([]);
    expect((await getSocial(deps, B)).friends[0].location).toBeNull();
  });

  it('a send that lands after switching off is still not shown', async () => {
    const { deps, rows } = await trio();
    await setProfile(deps, A, { sharing: true });
    await setPresence(deps, A, { lat: 28.6334, lng: 77.2166 });
    const late = structuredClone(rows.get(`USER#${A}|PRESENCE`)) as Row;
    await setProfile(deps, A, { sharing: false });
    rows.set(`USER#${A}|PRESENCE`, late); // the in-flight write wins the race with the delete
    expect((await getSocial(deps, B)).friends[0].location).toBeNull();
  });

  it('a position older than 24 h is not shown', async () => {
    const { deps, advance } = await trio();
    await setProfile(deps, A, { sharing: true });
    await setPresence(deps, A, { lat: 28.6334, lng: 77.2166 });
    advance(24 * 3600 * 1000);
    expect((await getSocial(deps, B)).friends[0].location).not.toBeNull();
    advance(1000);
    expect((await getSocial(deps, B)).friends[0].location).toBeNull();
  });

  it.each([
    ['lat out of range', { lat: 91, lng: 77 }],
    ['lng not a number', { lat: 28, lng: '77' }],
    ['missing lng', { lat: 28 }],
  ])('refuses %s', async (_, args) => {
    const { deps } = setup();
    await name(deps, A, 'Asha');
    await setProfile(deps, A, { sharing: true });
    expect(await code(setPresence(deps, A, args))).toBe('VALIDATION_ERROR');
  });

  it('sharing must be a boolean', async () => {
    const { deps } = setup();
    await name(deps, A, 'Asha');
    expect(await code(setProfile(deps, A, { sharing: 'yes' }))).toBe('VALIDATION_ERROR');
  });
});

describe('TC-45 a shared search belongs to its two participants (FR-9.5, BR-12)', () => {
  it("both sides list it, newest first, with the other person's name", async () => {
    const { deps, advance } = await trio();
    const first = (await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: snapshot() }))
      .share.id;
    advance(60_000);
    const second = (
      await shareLost(deps, A, {
        friendId: B,
        tripId: 't1',
        snapshot: snapshot({ itemName: 'keys' }),
      })
    ).share.id;
    expect((await getSocial(deps, A)).shares).toEqual([
      {
        id: second,
        itemName: 'keys',
        withName: 'Bilal',
        mine: true,
        createdAt: '2026-12-19T10:01:00.000Z',
      },
      {
        id: first,
        itemName: 'silver jhumka, left ear',
        withName: 'Bilal',
        mine: true,
        createdAt: T0.toISOString(),
      },
    ]);
    expect((await getSocial(deps, B)).shares.map((s) => [s.withName, s.mine])).toEqual([
      ['Asha', false],
      ['Asha', false],
    ]);
  });

  it('cannot be created with someone who is not an accepted friend (NOT_FRIENDS)', async () => {
    const { deps, keys } = await trio();
    const dCode = await name(deps, 'sub-d', 'Dev');
    await addFriend(deps, A, { code: dCode }); // pending
    for (const friendId of ['sub-d', 'sub-e']) {
      expect(await code(shareLost(deps, A, { friendId, tripId: 't1', snapshot: snapshot() }))).toBe(
        'NOT_FRIENDS',
      );
    }
    expect(keys('SHARE#')).toEqual([]);
  });

  it('keeps only the known snapshot fields', async () => {
    const { deps } = await trio();
    const extra = snapshot();
    (extra as Record<string, unknown>).secret = 'x';
    (extra.places[0] as Record<string, unknown>).owner = A;
    const id = (
      await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: JSON.stringify(extra) })
    ).share.id;
    const { share } = await getShare(deps, B, { shareId: id });
    expect(share.snapshot).toEqual(snapshot());
  });

  it.each([
    [
      '301 path points',
      snapshot({ path: Array.from({ length: 301 }, () => ({ lat: 28.6, lng: 77.2 })) }),
    ],
    ['6 places', snapshot({ places: Array.from({ length: 6 }, () => snapshot().places[0]) })],
    ['no item name', snapshot({ itemName: '' })],
    ['a bad window time', snapshot({ windowEnd: 'later' })],
    ['an estimate above 1', snapshot({ places: [{ ...snapshot().places[0], estimate: 1.5 }] })],
    ['a point off the map', snapshot({ path: [{ lat: 95, lng: 77 }] })],
    ['not an object', 'just text'],
  ])('refuses a snapshot with %s', async (_, bad) => {
    const { deps } = await trio();
    expect(await code(shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: bad }))).toBe(
      'VALIDATION_ERROR',
    );
  });

  it('anyone else gets FORBIDDEN, the same answer as for a share that does not exist', async () => {
    const { deps } = await trio();
    const id = (await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: snapshot() })).share
      .id;
    expect(await code(getShare(deps, C, { shareId: id }))).toBe('FORBIDDEN');
    expect(await code(getShare(deps, A, { shareId: 'missing' }))).toBe('FORBIDDEN');
    expect(await code(sendMessage(deps, C, { shareId: id, text: 'hi' }))).toBe('FORBIDDEN');
    expect(await code(endShare(deps, C, { shareId: id }))).toBe('FORBIDDEN');
  });

  it("identity is the caller's sub: an owner or friend in the arguments changes nothing", async () => {
    const { deps } = await trio();
    const id = (
      await shareLost(deps, C, { friendId: A, tripId: 't1', snapshot: snapshot(), owner: B })
    ).share.id;
    const { share } = await getShare(deps, A, { shareId: id, owner: C });
    expect([share.ownerName, share.friendName, share.mine]).toEqual(['Chitra', 'Asha', false]);
  });
});

describe('TC-46 chat (FR-9.6)', () => {
  it('messages come back oldest first with names and whose they are', async () => {
    const { deps, advance } = await trio();
    const id = (await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: snapshot() })).share
      .id;
    await sendMessage(deps, A, { shareId: id, text: '  Can you check Shop Y?  ' });
    advance(30_000);
    const { message } = await sendMessage(deps, B, { shareId: id, text: 'On my way', from: A });
    expect(message).toMatchObject({ mine: true, name: 'Bilal', text: 'On my way' });

    const { share } = await getShare(deps, A, { shareId: id });
    expect(share.messages.map((m) => [m.mine, m.name, m.text, m.at])).toEqual([
      [true, 'Asha', 'Can you check Shop Y?', T0.toISOString()],
      [false, 'Bilal', 'On my way', '2026-12-19T10:00:30.000Z'],
    ]);
  });

  it.each([
    ['empty', '   '],
    ['501 characters', 'x'.repeat(501)],
    ['not text', 7],
  ])('refuses an %s message', async (_, text) => {
    const { deps } = await trio();
    const id = (await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: snapshot() })).share
      .id;
    expect(await code(sendMessage(deps, A, { shareId: id, text }))).toBe('VALIDATION_ERROR');
  });

  it('returns the last 200 messages', async () => {
    const { deps, advance } = await trio();
    const id = (await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: snapshot() })).share
      .id;
    for (let i = 0; i < 203; i++) {
      advance(1000);
      await sendMessage(deps, A, { shareId: id, text: `m${i}` });
    }
    const { messages } = (await getShare(deps, B, { shareId: id })).share;
    expect(messages).toHaveLength(200);
    expect([messages[0].text, messages[199].text]).toEqual(['m3', 'm202']);
  });

  it('either participant can end it: the share, its messages and both list rows go', async () => {
    const { deps, keys } = await trio();
    const id = (await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: snapshot() })).share
      .id;
    await sendMessage(deps, A, { shareId: id, text: 'hi' });
    expect(await endShare(deps, B, { shareId: id })).toEqual({ ended: true });
    expect([
      ...keys(`SHARE#${id}`),
      ...keys('USER#').filter((k) => k.includes(`SHARE#${id}`)),
    ]).toEqual([]);
    expect(await code(getShare(deps, A, { shareId: id }))).toBe('FORBIDDEN');
  });
});

describe('deleteTripShares (FR-2.5 with F9)', () => {
  it("deletes only the caller's own shares of that trip", async () => {
    const { deps, keys } = await trio();
    await shareLost(deps, A, { friendId: B, tripId: 't1', snapshot: snapshot() });
    await shareLost(deps, A, { friendId: C, tripId: 't1', snapshot: snapshot() });
    const keep = (await shareLost(deps, A, { friendId: B, tripId: 't2', snapshot: snapshot() }))
      .share.id;
    const bOwn = (await shareLost(deps, B, { friendId: A, tripId: 't1', snapshot: snapshot() }))
      .share.id;

    expect(await deleteTripShares(deps, A, { tripId: 't1' })).toEqual({ deleted: 2 });
    expect(
      keys('SHARE#')
        .map((k) => k.split('|')[0])
        .filter((v, i, all) => all.indexOf(v) === i),
    ).toEqual([`SHARE#${keep}`, `SHARE#${bOwn}`].sort());
  });

  it('refuses a malformed tripId', async () => {
    const { deps } = setup();
    expect(await code(deleteTripShares(deps, A, { tripId: '../t1' }))).toBe('VALIDATION_ERROR');
  });
});
