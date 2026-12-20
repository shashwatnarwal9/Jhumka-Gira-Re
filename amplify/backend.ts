import { defineBackend } from '@aws-amplify/backend';
import { Names, RemovalPolicy, Stack } from 'aws-cdk-lib';
import { AttributeType, BillingMode, Table } from 'aws-cdk-lib/aws-dynamodb';
import { PolicyStatement } from 'aws-cdk-lib/aws-iam';
import { CfnTracker } from 'aws-cdk-lib/aws-location';
import { auth } from './auth/resource';
import { data } from './data/resource';
import { geo } from './functions/geo/resource';
import { social } from './functions/social/resource';
import { tagFitcheck } from './functions/tag-fitcheck/resource';
import { storage } from './storage/resource';

const backend = defineBackend({
  auth,
  data,
  storage,
  geo,
  tagFitcheck,
  social,
});

// Path points (ADR-0003). DistanceBased: updates within 30 m of the last stored one are dropped.
const locationStack = backend.createStack('location');
const tracker = new CfnTracker(locationStack, 'PathTracker', {
  // Built from the root stack name (it carries the sandbox/branch id) plus a hash: unique per backend.
  trackerName: Names.uniqueResourceName(locationStack, { maxLength: 100, separator: '-' }),
  positionFiltering: 'DistanceBased',
});

const bucket = backend.storage.resources.bucket;
backend.geo.addEnvironment('TRACKER_NAME', tracker.trackerName);
backend.geo.addEnvironment('PLACES_RADIUS_M', '80');
backend.geo.addEnvironment('PHOTO_BUCKET', bucket.bucketName);
backend.geo.resources.lambda.addToRolePolicy(
  new PolicyStatement({
    actions: [
      'geo:BatchUpdateDevicePosition',
      'geo:GetDevicePositionHistory',
      // deleteTripData (BR-8). The tracker is shared, so IAM cannot scope this to one user: the
      // Lambda only ever names the DeviceId it derives from the caller's sub.
      'geo:BatchDeleteDevicePositionHistory',
    ],
    resources: [tracker.attrArn],
  }),
);
// deleteTripData overwrites the trip's tagging-ledger entry (ADR-0010): listed first, then written.
backend.geo.resources.lambda.addToRolePolicy(
  new PolicyStatement({
    actions: ['s3:PutObject'],
    resources: [bucket.arnForObjects('tagging-ledger/*')],
  }),
);
backend.geo.resources.lambda.addToRolePolicy(
  new PolicyStatement({
    actions: ['s3:ListBucket'],
    resources: [bucket.bucketArn],
    conditions: { StringLike: { 's3:prefix': 'tagging-ledger/*' } },
  }),
);

// Places v2 (F7, naming a stay): SearchNearby on the default provider only.
backend.geo.resources.lambda.addToRolePolicy(
  new PolicyStatement({
    actions: ['geo-places:SearchNearby'],
    resources: [
      `arn:aws:geo-places:${Stack.of(backend.geo.resources.lambda).region}::provider/default`,
    ],
  }),
);

// Fitcheck tagging (BR-3, BR-10). The default model is NVIDIA's hosted Nemotron Nano Omni
// (DECISIONS #117): the account's Bedrock quotas are 0. Set TAGGING_PROVIDER to 'bedrock' to go
// back to Nova Lite, which in ap-south-1 is served only through the APAC cross-region inference
// profile (it may route to the foundation model in any APAC region).
const MODEL_PROFILE = 'apac.amazon.nova-lite-v1:0';
const tagger = backend.tagFitcheck.resources.lambda;
const { region, account } = Stack.of(tagger);
backend.tagFitcheck.addEnvironment('PHOTO_BUCKET', bucket.bucketName);
backend.tagFitcheck.addEnvironment('TAGGING_PROVIDER', 'nvidia');
backend.tagFitcheck.addEnvironment(
  'NVIDIA_MODEL_ID',
  'nvidia/nemotron-3-nano-omni-30b-a3b-reasoning',
);
backend.tagFitcheck.addEnvironment('BEDROCK_MODEL_ID', MODEL_PROFILE);
backend.tagFitcheck.addEnvironment('MAX_ITEMS', '25');
backend.tagFitcheck.addEnvironment('MAX_TAGGINGS_PER_DAY', '20');
// Every user's photos: ownership is checked per object (owner-sub metadata) in logic.ts.
tagger.addToRolePolicy(
  new PolicyStatement({
    actions: ['s3:GetObject'],
    resources: [bucket.arnForObjects('fitchecks/*')],
  }),
);
// Once-per-trip ledger (ADR-0010): listed for the trip and the daily cap, reserved with
// If-None-Match, read back to recover a lost response, deleted when Bedrock fails before answering.
// No client can reach it.
tagger.addToRolePolicy(
  new PolicyStatement({
    actions: ['s3:GetObject', 's3:PutObject', 's3:DeleteObject'],
    resources: [bucket.arnForObjects('tagging-ledger/*')],
  }),
);
tagger.addToRolePolicy(
  new PolicyStatement({
    actions: ['s3:ListBucket'],
    resources: [bucket.bucketArn],
    conditions: { StringLike: { 's3:prefix': 'tagging-ledger/*' } },
  }),
);
const modelProfileArn = `arn:aws:bedrock:${region}:${account}:inference-profile/${MODEL_PROFILE}`;
tagger.addToRolePolicy(
  new PolicyStatement({
    actions: ['bedrock:InvokeModel'], // Converse is authorised as InvokeModel
    resources: [modelProfileArn],
  }),
);
// The model itself only through that profile: bedrock:InferenceProfileArn is set when the profile
// forwards the call to the foundation model.
tagger.addToRolePolicy(
  new PolicyStatement({
    actions: ['bedrock:InvokeModel'],
    resources: ['arn:aws:bedrock:*::foundation-model/amazon.nova-lite-v1:0'],
    conditions: { StringLike: { 'bedrock:InferenceProfileArn': modelProfileArn } },
  }),
);

// Friends, positions, shared searches and chat (F9, ADR-0011): one table, keys built in
// functions/social/logic.ts. DynamoDB's TTL removes positions a day after they stop updating.
const socialTable = new Table(backend.createStack('social'), 'SocialTable', {
  partitionKey: { name: 'pk', type: AttributeType.STRING },
  sortKey: { name: 'sk', type: AttributeType.STRING },
  billingMode: BillingMode.PAY_PER_REQUEST,
  timeToLiveAttribute: 'expiresAt',
  // Deleted with the backend, like the Amplify data tables and the tracker (no orphaned user data).
  removalPolicy: RemovalPolicy.DESTROY,
});
backend.social.addEnvironment('SOCIAL_TABLE', socialTable.tableName);
// Only what db.ts sends; TransactWriteItems is authorised per Put and Delete inside it.
socialTable.grant(
  backend.social.resources.lambda,
  'dynamodb:GetItem',
  'dynamodb:Query',
  'dynamodb:PutItem',
  'dynamodb:DeleteItem',
);
