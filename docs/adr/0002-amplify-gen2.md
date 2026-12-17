# ADR-0002: Amplify Gen 2 over hand-written CDK

- **Status:** Accepted (M0)

## Context
The backend needs Cognito auth, an owner-scoped GraphQL API over DynamoDB, S3 with per-identity
paths, Lambda custom operations, and per-developer sandboxes, built in days.

## Decision
Use AWS Amplify Gen 2 (TypeScript `defineAuth` / `defineData` / `defineStorage` / `defineFunction`),
with CDK escape hatches in `amplify/backend.ts` for what Amplify does not model (the Location Tracker,
IAM for Bedrock and Places, environment variables).

## Alternatives
- Hand-written CDK: full control, but owner authorization, AppSync resolvers, client config output and
  sandboxes would all be rebuilt by hand.
- Amplify Gen 1 CLI: superseded; less type safety.
- Serverless Framework / SAM: no generated GraphQL owner rules or Flutter client config.

## Consequences
- `npx ampx sandbox --once` deploys a personal stack and writes `amplify_outputs.dart` for Flutter.
- Owner rules (`allow.owner()`) give BR-5 for records without custom code.
- Known pitfall: a function that is both a data resolver and has storage access can create a circular
  stack dependency; S3 grants are therefore done in `backend.ts` (see ADR-0010 when written).
