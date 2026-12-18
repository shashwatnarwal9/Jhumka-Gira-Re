import { defineFunction } from '@aws-amplify/backend';

/** pushPositions / getTripPath resolver over the path Tracker (TRACKER_NAME is set in backend.ts). */
export const geo = defineFunction({
  name: 'geo',
  entry: './handler.ts',
  runtime: 22,
  timeoutSeconds: 30,
  memoryMB: 512,
});
