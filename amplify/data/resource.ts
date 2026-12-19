import { type ClientSchema, a, defineData } from '@aws-amplify/backend';
import { ALLOWED_CATEGORIES } from '../shared/categories';
import { geo } from '../functions/geo/resource';
import { tagFitcheck } from '../functions/tag-fitcheck/resource';

/** Owners may read their `owner` field but never reassign it (no planting records in another account). */
const ownerField = () =>
  a.string().authorization((allow) => [allow.owner().to(['read', 'delete'])]);

/**
 * Records are owner-scoped (BR-5): `allow.owner()` stores `<sub>::<username>` in `owner` and filters
 * every read and write by the caller's token. Path points are not here (Location Tracker, ADR-0003).
 */
export const schema = a.schema({
  TripStatus: a.enum(['ACTIVE', 'ENDED']),
  ItemStatus: a.enum(['WITH_ME', 'MISSING', 'LOST', 'FOUND']),
  ItemCategory: a.enum([...ALLOWED_CATEGORIES]),
  CheckType: a.enum(['START_FITCHECK', 'DEPARTURE']),
  CheckStatus: a.enum(['PENDING', 'ANSWERED']),
  AnsweredVia: a.enum(['NOTIFICATION_ACTION', 'APP']),
  LostOutcome: a.enum(['FOUND', 'NOT_FOUND']),

  Trip: a
    .model({
      title: a.string(),
      status: a.ref('TripStatus').required(),
      startedAt: a.datetime().required(),
      endedAt: a.datetime(),
      distanceM: a.float(),
      fitcheckPhotoKey: a.string(),
      itemPhotoKeys: a.string().array(),
      items: a.hasMany('Item', 'tripId'),
      checks: a.hasMany('Check', 'tripId'),
      lostCases: a.hasMany('LostCase', 'tripId'),
      owner: ownerField(),
    })
    .authorization((allow) => [allow.owner()]),

  Item: a
    .model({
      tripId: a.id().required(),
      trip: a.belongsTo('Trip', 'tripId'),
      name: a.string().required(),
      category: a.ref('ItemCategory').required(),
      description: a.string(),
      wornOn: a.string(),
      sourcePhotoKeys: a.string().array(),
      addedManually: a.boolean(),
      status: a.ref('ItemStatus').required(),
      owner: ownerField(),
    })
    .authorization((allow) => [allow.owner()]),

  Check: a
    .model({
      tripId: a.id().required(),
      trip: a.belongsTo('Trip', 'tripId'),
      type: a.ref('CheckType').required(),
      status: a.ref('CheckStatus').required(),
      lat: a.float(),
      lng: a.float(),
      placeName: a.string(),
      arrivedAt: a.datetime(),
      departedAt: a.datetime(),
      stayMinutes: a.integer(),
      presentItemIds: a.string().array(),
      missingItemIds: a.string().array(),
      answeredAt: a.datetime(),
      answeredVia: a.ref('AnsweredVia'),
      previousAnswers: a.json(),
      owner: ownerField(),
    })
    .authorization((allow) => [allow.owner()]),

  LostCase: a
    .model({
      tripId: a.id().required(),
      trip: a.belongsTo('Trip', 'tripId'),
      itemId: a.id().required(),
      windowStart: a.datetime().required(),
      windowEnd: a.datetime().required(),
      lastPresentCheckId: a.id(),
      firstMissingCheckId: a.id(),
      candidates: a.json(),
      openedAt: a.datetime(),
      resolvedAt: a.datetime(),
      outcome: a.ref('LostOutcome'),
      owner: ownerField(),
    })
    .authorization((allow) => [allow.owner()]),

  // Path points (ADR-0003). The Lambda derives the tracker DeviceId from identity.sub + tripId.
  pushPositions: a
    .mutation()
    .arguments({ tripId: a.id().required(), points: a.json().required() })
    .returns(a.json())
    .authorization((allow) => [allow.authenticated()])
    .handler(a.handler.function(geo)),

  getTripPath: a
    .query()
    .arguments({ tripId: a.id().required(), from: a.datetime(), to: a.datetime() })
    .returns(a.json())
    .authorization((allow) => [allow.authenticated()])
    .handler(a.handler.function(geo)),

  // F7 / A6 step 4: nearby places (public data) for sample points along a path or one stay.
  findPlacesAlong: a
    .query()
    .arguments({
      tripId: a.id().required(),
      samplePoints: a.json().required(),
      radiusM: a.integer(),
    })
    .returns(a.json())
    .authorization((allow) => [allow.authenticated()])
    .handler(a.handler.function(geo)),

  // FR-2.5 / BR-8: the trip's tracker history and tagging-ledger entry (records and photos are
  // deleted by the owner's app through the owner-scoped model and storage rules).
  deleteTripData: a
    .mutation()
    .arguments({ tripId: a.id().required() })
    .returns(a.json())
    .authorization((allow) => [allow.authenticated()])
    .handler(a.handler.function(geo)),

  // A1 / BR-3: one AI tagging per trip over photos in the caller's own S3 folder.
  tagFitcheck: a
    .mutation()
    .arguments({
      tripId: a.id().required(),
      fitcheckPhotoKey: a.string().required(),
      itemPhotoKeys: a.string().array(),
    })
    .returns(a.json())
    .authorization((allow) => [allow.authenticated()])
    .handler(a.handler.function(tagFitcheck)),
});

export type Schema = ClientSchema<typeof schema>;

export const data = defineData({
  schema,
  authorizationModes: { defaultAuthorizationMode: 'userPool' },
});
