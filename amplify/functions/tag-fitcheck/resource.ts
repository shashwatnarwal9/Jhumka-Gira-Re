import { defineFunction, secret } from '@aws-amplify/backend';

/** tagFitcheck resolver: one AI tagging per trip. Env and IAM are set in backend.ts. */
export const tagFitcheck = defineFunction({
  name: 'tag-fitcheck',
  entry: './handler.ts',
  runtime: 22,
  // AppSync abandons a resolver after 30 s; ending first means the result is returned, and a
  // response the client still loses is recovered by repeating the call (stored in the ledger).
  timeoutSeconds: 25,
  memoryMB: 1024,
  // Set once with `npx ampx sandbox secret set NVIDIA_API_KEY` (HANDOFF §3).
  environment: { NVIDIA_API_KEY: secret('NVIDIA_API_KEY') },
});
