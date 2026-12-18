import { defineBackend } from '@aws-amplify/backend';
import { Names } from 'aws-cdk-lib';
import { PolicyStatement } from 'aws-cdk-lib/aws-iam';
import { CfnTracker } from 'aws-cdk-lib/aws-location';
import { auth } from './auth/resource';
import { data } from './data/resource';
import { geo } from './functions/geo/resource';

const backend = defineBackend({
  auth,
  data,
  geo,
});

// Path points (ADR-0003). DistanceBased: updates within 30 m of the last stored one are dropped.
const locationStack = backend.createStack('location');
const tracker = new CfnTracker(locationStack, 'PathTracker', {
  // Built from the root stack name (it carries the sandbox/branch id) plus a hash: unique per backend.
  trackerName: Names.uniqueResourceName(locationStack, { maxLength: 100, separator: '-' }),
  positionFiltering: 'DistanceBased',
});

backend.geo.addEnvironment('TRACKER_NAME', tracker.trackerName);
backend.geo.resources.lambda.addToRolePolicy(
  new PolicyStatement({
    actions: [
      'geo:BatchUpdateDevicePosition',
      'geo:GetDevicePositionHistory',
      // geo:BatchDeleteDevicePositionHistory is added with deleteTripData (M8): the tracker is
      // shared, so IAM cannot scope a delete to one user.
    ],
    resources: [tracker.attrArn],
  }),
);
