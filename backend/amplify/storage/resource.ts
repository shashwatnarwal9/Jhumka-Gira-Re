import { defineStorage } from '@aws-amplify/backend';

/**
 * Fitcheck and item photos, readable and writable only by their owner's Cognito identity (BR-5).
 * The tag-fitcheck Lambda's `tagging-ledger/` prefix has no client rule (IAM in backend.ts).
 */
export const storage = defineStorage({
  name: 'jhumkaPhotos',
  access: (allow) => ({
    'fitchecks/{entity_id}/*': [allow.entity('identity').to(['read', 'write', 'delete'])],
  }),
});
