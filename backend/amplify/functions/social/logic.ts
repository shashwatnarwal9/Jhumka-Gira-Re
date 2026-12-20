import {
  AppError,
  errorEnvelope,
  isRecord,
  parseAwsJson,
  type ErrorCode,
  type ErrorEnvelope,
} from '../../shared/lambda';

export { requireSub, type ErrorEnvelope } from '../../shared/lambda';

export type Key = { pk: string; sk: string };
export type Row = Key & Record<string, unknown>;

/** The social table (backend.ts): DynamoDB in db.ts, a map in the tests. */
export type Db = {
  get(key: Key): Promise<Row | undefined>;
  /** Rows of partition [pk] whose sort key starts with [prefix], in sort-key order, all pages. */
  query(pk: string, prefix: string): Promise<Row[]>;
  /** Puts, then deletes, as one transaction (larger writes are split into transactions of 100). */
  write(puts: Row[], deletes?: Key[]): Promise<void>;
  /** Writes [row] unless its key exists; false when it does. */
  putIfAbsent(row: Row): Promise<boolean>;
};

export type SocialDeps = {
  db: Db;
  now: () => Date;
  newId: () => string;
  /** A random 6-character code over [CODE_ALPHABET]. */
  newCode: () => string;
};

export type FriendState = 'REQUESTED' | 'INCOMING' | 'FRIENDS';
export type Profile = { name: string; code: string; sharing: boolean };
export type Location = { lat: number; lng: number; at: string };
export type Friend = { id: string; name: string; state: FriendState; location: Location | null };
export type ShareSummary = {
  id: string;
  itemName: string;
  withName: string;
  mine: boolean;
  createdAt: string;
};
export type Place = {
  placeId: string;
  title: string;
  address: string;
  lat: number;
  lng: number;
  phone: string | null;
  distanceM: number;
  nearbyS: number;
  estimate: number;
};
export type Snapshot = {
  itemName: string;
  windowStart: string;
  windowEnd: string;
  path: { lat: number; lng: number }[];
  places: Place[];
};
export type Message = { id: string; mine: boolean; name: string; text: string; at: string };
export type Share = {
  id: string;
  mine: boolean;
  ownerName: string;
  friendName: string;
  createdAt: string;
  snapshot: Snapshot;
  messages: Message[];
};

/** No 0/O or 1/I: codes are read aloud and typed. */
export const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CODE = /^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$/;
const ID = /^[A-Za-z0-9-]{1,64}$/;
const TRIP_ID = /^[A-Za-z0-9-]{1,63}$/;
const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/;
/** FR-9.3: a position is shown for 24 h; DynamoDB's TTL removes the row later. */
export const PRESENCE_TTL_S = 24 * 60 * 60;
const MAX_NAME = 40;
const MAX_TEXT = 500;
const MAX_POINTS = 300;
const MAX_PLACES = 5;
const MAX_MESSAGES = 200;
const CODE_TRIES = 5;

const AWS_CODES: Partial<Record<string, ErrorCode>> = {
  ProvisionedThroughputExceededException: 'RATE_LIMITED',
  ThrottlingException: 'RATE_LIMITED',
  RequestLimitExceeded: 'RATE_LIMITED',
};

/** Our own AppError messages pass through; AWS messages and stack traces never do. */
export const toEnvelope = (e: unknown): ErrorEnvelope =>
  errorEnvelope(e, 'Friends service request failed.', 'NETWORK_OFFLINE', AWS_CODES);

function fail(message: string): never {
  throw new AppError('VALIDATION_ERROR', message);
}

const user = (sub: string) => `USER#${sub}`;
const shareKey = (id: string): Key => ({ pk: `SHARE#${id}`, sk: 'SHARE' });
const str = (row: Row, field: string) => (typeof row[field] === 'string' ? row[field] : '');
const isNumber = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);

const idArg = (args: unknown, field: string, pattern = ID): string => {
  const v = isRecord(args) ? args[field] : undefined;
  return typeof v === 'string' && pattern.test(v) ? v : fail(`${field} is not valid.`);
};

const text = (v: unknown, max: number, field: string): string => {
  const t = typeof v === 'string' ? v.trim() : '';
  return t.length >= 1 && t.length <= max ? t : fail(`${field} must be 1 to ${max} characters.`);
};

const latLng = (v: unknown): { lat: number; lng: number } => {
  if (!isRecord(v) || !isNumber(v.lat) || !isNumber(v.lng)) fail('Not a position.');
  if (Math.abs(v.lat) > 90 || Math.abs(v.lng) > 180) fail('Not a position.');
  return { lat: v.lat, lng: v.lng };
};

/** BR-11: about 110 m. */
const round3 = (x: number) => Math.round(x * 1000) / 1000;

const toProfile = (row: Row): Profile => ({
  name: str(row, 'name'),
  code: str(row, 'code'),
  sharing: row.sharing === true,
});

const profileOf = async (deps: SocialDeps, sub: string) => {
  const row = await deps.db.get({ pk: user(sub), sk: 'PROFILE' });
  return row ? toProfile(row) : undefined;
};

const requireProfile = async (deps: SocialDeps, sub: string) =>
  (await profileOf(deps, sub)) ?? fail('Pick a name first.');

const toFriend = (edge: Row, location: Location | null): Friend => ({
  id: edge.sk.slice('FRIEND#'.length),
  name: str(edge, 'name'),
  state: str(edge, 'state') as FriendState,
  location,
});

const allocateCode = async (deps: SocialDeps, sub: string) => {
  for (let i = 0; i < CODE_TRIES; i++) {
    const code = deps.newCode();
    if (await deps.db.putIfAbsent({ pk: `CODE#${code}`, sk: 'CODE', sub })) return code;
  }
  throw new AppError('NETWORK_OFFLINE', 'No free friend code; try again.');
};

/** FR-9.1, FR-9.3: name (required the first time) and the location-sharing switch. */
export const setProfile = async (deps: SocialDeps, sub: string, args: unknown) => {
  const input = isRecord(args) ? args : {};
  const current = await profileOf(deps, sub);
  const name = input.name == null && current ? current.name : text(input.name, MAX_NAME, 'name');
  // AppSync passes an optional argument the client left out as null.
  if (input.sharing != null && typeof input.sharing !== 'boolean') {
    fail('sharing must be true or false.');
  }
  const sharing = typeof input.sharing === 'boolean' ? input.sharing : (current?.sharing ?? false);
  const code = current?.code ?? (await allocateCode(deps, sub));
  const profile: Profile = { name, code, sharing };
  // Switching off deletes the stored position at once (FR-9.3).
  await deps.db.write(
    [{ pk: user(sub), sk: 'PROFILE', ...profile }],
    sharing ? [] : [{ pk: user(sub), sk: 'PRESENCE' }],
  );
  return { profile };
};

/** Friend edge rows of both users become FRIENDS. */
const accept = async (deps: SocialDeps, sub: string, friendId: string, edge: Row) => {
  const since = deps.now().toISOString();
  const theirs = (await deps.db.get({ pk: user(friendId), sk: `FRIEND#${sub}` })) ?? {
    pk: user(friendId),
    sk: `FRIEND#${sub}`,
    name: (await requireProfile(deps, sub)).name,
  };
  await deps.db.write([
    { ...edge, state: 'FRIENDS', since },
    { ...theirs, state: 'FRIENDS', since },
  ]);
  return { friend: toFriend({ ...edge, state: 'FRIENDS' }, null) };
};

/** FR-9.2: a request to the code's owner, or the acceptance of theirs. */
export const addFriend = async (deps: SocialDeps, sub: string, args: unknown) => {
  const raw = isRecord(args) && typeof args.code === 'string' ? args.code : '';
  const code = raw.replace(/\s+/g, '').toUpperCase();
  if (!CODE.test(code)) fail('A friend code is 6 letters and digits.');
  const me = await requireProfile(deps, sub);
  if (code === me.code) fail('That is your own code.');
  const holder = await deps.db.get({ pk: `CODE#${code}`, sk: 'CODE' });
  const friendId = holder ? str(holder, 'sub') : '';
  const them = friendId ? await profileOf(deps, friendId) : undefined;
  if (!them) throw new AppError('FRIEND_CODE_UNKNOWN', 'No one has that friend code.');

  const edge = await deps.db.get({ pk: user(sub), sk: `FRIEND#${friendId}` });
  if (edge?.state === 'INCOMING') return accept(deps, sub, friendId, edge);
  if (edge) return { friend: toFriend(edge, null) };
  const since = deps.now().toISOString();
  const mine: Row = {
    pk: user(sub),
    sk: `FRIEND#${friendId}`,
    state: 'REQUESTED',
    name: them.name,
  };
  await deps.db.write([
    { ...mine, since },
    { pk: user(friendId), sk: `FRIEND#${sub}`, state: 'INCOMING', name: me.name, since },
  ]);
  return { friend: toFriend(mine, null) };
};

export const acceptFriend = async (deps: SocialDeps, sub: string, args: unknown) => {
  const friendId = idArg(args, 'friendId');
  const edge = await deps.db.get({ pk: user(sub), sk: `FRIEND#${friendId}` });
  if (edge?.state !== 'INCOMING') fail('There is no request from this person.');
  return accept(deps, sub, friendId, edge);
};

/** A share, its messages and both list rows. */
const deleteShare = async (deps: SocialDeps, id: string) => {
  const meta = await deps.db.get(shareKey(id));
  const messages = await deps.db.query(`SHARE#${id}`, 'MSG#');
  const keys: Key[] = [shareKey(id), ...messages.map(({ pk, sk }) => ({ pk, sk }))];
  if (meta) {
    keys.push(
      { pk: user(str(meta, 'owner')), sk: `SHARE#${id}` },
      { pk: user(str(meta, 'friend')), sk: `SHARE#${id}` },
    );
  }
  await deps.db.write([], keys);
};

/** FR-9.2: decline, cancel or unfriend. Their shared searches end too. */
export const removeFriend = async (deps: SocialDeps, sub: string, args: unknown) => {
  const friendId = idArg(args, 'friendId');
  for (const row of await deps.db.query(user(sub), 'SHARE#')) {
    if (row.other === friendId) await deleteShare(deps, str(row, 'shareId'));
  }
  await deps.db.write(
    [],
    [
      { pk: user(sub), sk: `FRIEND#${friendId}` },
      { pk: user(friendId), sk: `FRIEND#${sub}` },
    ],
  );
  return { removed: true };
};

/** FR-9.3, BR-11: only while sharing is on, only rounded. */
export const setPresence = async (deps: SocialDeps, sub: string, args: unknown) => {
  if (!(await profileOf(deps, sub))?.sharing) {
    throw new AppError('FORBIDDEN', 'Location sharing is off.');
  }
  const { lat, lng } = latLng(args);
  const at = deps.now();
  const presence: Location = { lat: round3(lat), lng: round3(lng), at: at.toISOString() };
  const expiresAt = Math.floor(at.getTime() / 1000) + PRESENCE_TTL_S;
  await deps.db.write([{ pk: user(sub), sk: 'PRESENCE', ...presence, expiresAt }]);
  return { presence };
};

const freshLocation = (row: Row | undefined, now: Date): Location | null => {
  const at = row ? str(row, 'at') : '';
  if (!row || !at || now.getTime() - Date.parse(at) > PRESENCE_TTL_S * 1000) return null;
  return { lat: Number(row.lat), lng: Number(row.lng), at };
};

/** FR-9.4: profile, friends (with a fresh position for accepted friends who share), searches. */
export const getSocial = async (deps: SocialDeps, sub: string) => {
  const rows = await deps.db.query(user(sub), '');
  const profile = rows.find((r) => r.sk === 'PROFILE');
  const now = deps.now();
  // ponytail: two reads per friend; BatchGetItem if friend lists ever reach the hundreds.
  const friends = await Promise.all(
    rows
      .filter((r) => r.sk.startsWith('FRIEND#'))
      .map(async (edge) => {
        if (edge.state !== 'FRIENDS') return toFriend(edge, null);
        const friendId = edge.sk.slice('FRIEND#'.length);
        const [presence, theirs] = await Promise.all([
          deps.db.get({ pk: user(friendId), sk: 'PRESENCE' }),
          deps.db.get({ pk: user(friendId), sk: 'PROFILE' }),
        ]);
        // BR-11 is checked here too: a send racing "sharing off" can write after the delete.
        return toFriend(edge, theirs?.sharing === true ? freshLocation(presence, now) : null);
      }),
  );
  const shares: ShareSummary[] = rows
    .filter((r) => r.sk.startsWith('SHARE#'))
    .map((r) => ({
      id: str(r, 'shareId'),
      itemName: str(r, 'itemName'),
      withName: str(r, 'withName'),
      mine: r.mine === true,
      createdAt: str(r, 'createdAt'),
    }))
    .sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  return {
    profile: profile ? toProfile(profile) : null,
    friends: friends.sort((a, b) => a.name.localeCompare(b.name)),
    shares,
  };
};

const iso = (v: unknown, field: string) =>
  typeof v === 'string' && ISO.test(v) && !Number.isNaN(Date.parse(v))
    ? v
    : fail(`${field} must be an ISO-8601 date-time.`);

const list = (v: unknown, max: number, field: string): unknown[] =>
  Array.isArray(v) && v.length <= max ? v : fail(`${field} must be a list of at most ${max}.`);

const range = (v: unknown, max: number, field: string) =>
  isNumber(v) && v >= 0 && v <= max ? v : fail(`${field} is out of range.`);

const toPlace = (v: unknown): Place => {
  if (!isRecord(v)) fail('A place must be an object.');
  return {
    // Places v2 ids are long opaque strings.
    placeId: text(v.placeId, 500, 'placeId'),
    title: text(v.title, 120, 'title'),
    address:
      v.address === undefined || v.address === null || v.address === ''
        ? ''
        : text(v.address, 200, 'address'),
    ...latLng(v),
    phone: v.phone === undefined || v.phone === null ? null : text(v.phone, 40, 'phone'),
    distanceM: range(v.distanceM, 1e6, 'distanceM'),
    nearbyS: range(v.nearbyS, 1e7, 'nearbyS'),
    estimate: range(v.estimate, 1, 'estimate'),
  };
};

/** FR-9.5: only the known fields, within their limits. */
const toSnapshot = (v: unknown): Snapshot => {
  if (!isRecord(v)) fail('snapshot must be an object.');
  return {
    itemName: text(v.itemName, 80, 'itemName'),
    windowStart: iso(v.windowStart, 'windowStart'),
    windowEnd: iso(v.windowEnd, 'windowEnd'),
    path: list(v.path, MAX_POINTS, 'path').map((p) => latLng(p)),
    places: list(v.places, MAX_PLACES, 'places').map((p) => toPlace(p)),
  };
};

/** FR-9.5, BR-12: a lost-item search shared with an accepted friend. */
export const shareLost = async (deps: SocialDeps, sub: string, args: unknown) => {
  const input = isRecord(args) ? args : {};
  const friendId = idArg(input, 'friendId');
  const tripId = idArg(input, 'tripId', TRIP_ID);
  const snapshot = toSnapshot(parseAwsJson(input.snapshot));
  const me = await requireProfile(deps, sub);
  const edge = await deps.db.get({ pk: user(sub), sk: `FRIEND#${friendId}` });
  if (edge?.state !== 'FRIENDS') {
    throw new AppError('NOT_FRIENDS', 'You can only share with friends who accepted.');
  }
  const id = deps.newId();
  const createdAt = deps.now().toISOString();
  const friendName = str(edge, 'name');
  const row = { shareId: id, itemName: snapshot.itemName, tripId, createdAt };
  await deps.db.write([
    {
      ...shareKey(id),
      owner: sub,
      ownerName: me.name,
      friend: friendId,
      friendName,
      tripId,
      createdAt,
      snapshot: JSON.stringify(snapshot),
    },
    { pk: user(sub), sk: `SHARE#${id}`, ...row, other: friendId, withName: friendName, mine: true },
    { pk: user(friendId), sk: `SHARE#${id}`, ...row, other: sub, withName: me.name, mine: false },
  ]);
  return { share: { id } };
};

/** BR-12: the share's row when [sub] is one of its two participants; FORBIDDEN otherwise, also
 * when it does not exist (no probing for ids). */
const participantShare = async (deps: SocialDeps, sub: string, id: string) => {
  const row = await deps.db.get(shareKey(id));
  if (!row || (row.owner !== sub && row.friend !== sub)) {
    throw new AppError('FORBIDDEN', 'This search is not shared with you.');
  }
  return row;
};

const nameOf = (share: Row, sub: string) =>
  str(share, share.owner === sub ? 'ownerName' : 'friendName');

export const getShare = async (deps: SocialDeps, sub: string, args: unknown) => {
  const id = idArg(args, 'shareId');
  const share = await participantShare(deps, sub, id);
  // ponytail: reads every message and keeps the last 200; query backwards with a Limit if chats
  // ever get long.
  const messages = (await deps.db.query(`SHARE#${id}`, 'MSG#')).slice(-MAX_MESSAGES);
  const result: Share = {
    id,
    mine: share.owner === sub,
    ownerName: str(share, 'ownerName'),
    friendName: str(share, 'friendName'),
    createdAt: str(share, 'createdAt'),
    snapshot: JSON.parse(str(share, 'snapshot')) as Snapshot,
    messages: messages.map((m) => ({
      id: str(m, 'id'),
      mine: m.from === sub,
      name: nameOf(share, str(m, 'from')),
      text: str(m, 'text'),
      at: str(m, 'at'),
    })),
  };
  return { share: result };
};

/** FR-9.6 */
export const sendMessage = async (deps: SocialDeps, sub: string, args: unknown) => {
  const input = isRecord(args) ? args : {};
  const id = idArg(input, 'shareId');
  const share = await participantShare(deps, sub, id);
  const body = text(input.text, MAX_TEXT, 'text');
  const at = deps.now().toISOString();
  const messageId = deps.newId();
  await deps.db.write([
    { pk: `SHARE#${id}`, sk: `MSG#${at}#${messageId}`, id: messageId, from: sub, text: body, at },
  ]);
  const message: Message = { id: messageId, mine: true, name: nameOf(share, sub), text: body, at };
  return { message };
};

/** FR-9.6: either participant ends the search for both. */
export const endShare = async (deps: SocialDeps, sub: string, args: unknown) => {
  const id = idArg(args, 'shareId');
  await participantShare(deps, sub, id);
  await deleteShare(deps, id);
  return { ended: true };
};

/** FR-2.5: the caller's own searches of a deleted trip. */
export const deleteTripShares = async (deps: SocialDeps, sub: string, args: unknown) => {
  const tripId = idArg(args, 'tripId', TRIP_ID);
  const own = (await deps.db.query(user(sub), 'SHARE#')).filter(
    (r) => r.mine === true && r.tripId === tripId,
  );
  for (const row of own) await deleteShare(deps, str(row, 'shareId'));
  return { deleted: own.length };
};
