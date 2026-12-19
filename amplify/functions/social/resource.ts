import { defineFunction } from '@aws-amplify/backend';

/** F9 resolver (friends, positions, shared searches, chat) over the social table (backend.ts). */
export const social = defineFunction({
  name: 'social',
  entry: './handler.ts',
  runtime: 22,
  timeoutSeconds: 10,
  memoryMB: 256,
});
