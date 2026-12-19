# ADR-0010: Photo ownership via S3 metadata, one AI call per trip via a server ledger

- **Status:** Accepted (M3); revised in M3 after an adversarial review (reserve before calling Bedrock).

## Context
Fitcheck photos live under the identity-scoped prefix `fitchecks/{identityId}/...` (Cognito identity
pool ID). The tagging Lambda runs behind AppSync with user-pool auth and only knows the caller's `sub`;
it cannot map `sub` to the identity ID. Yet it must never read another user's photo (NFR-7, BR-5), and
it must allow at most one AI call per trip (BR-3, NFR-11) even against a modified client. The trip does
not exist on the server while tagging runs (BR-4: nothing is saved before the user confirms).

## Decision
**Ownership.** The app uploads each photo with user metadata `owner-sub=<sub>`. Only the owning identity
can write under its prefix (S3 access rule), so the metadata on an object is set by that prefix's owner.
The Lambda reads each photo and continues only if `Metadata['owner-sub']` equals `event.identity.sub`.
A missing photo and another user's photo get the same answer (VALIDATION_ERROR "A photo is not
available."), so the Lambda reveals nothing about other users' objects. Keys must match
`fitchecks/<identity>/<tripId>/<file>` for the requested trip.

**One AI call per trip.** A ledger object `tagging-ledger/<sub>/<tripId>.json` (no client access) tracks
each trip's tagging:
1. One `ListObjectsV2` of `tagging-ledger/<sub>/` answers two questions: does this trip already have an
   entry, and how many taggings did this user start in the last 24 h (cap `MAX_TAGGINGS_PER_DAY` = 20,
   else RATE_LIMITED: bounds the "mint new trip ids" route).
2. Existing entry: if it is `done` for the same photo keys, its stored result is returned (recovers a
   response the client lost), otherwise FITCHECK_ALREADY_TAKEN.
3. The photos are loaded and checked **before** the reservation, so a bad request does not use the slot.
4. Reserve with `PutObject(IfNoneMatch: '*', {status: 'pending'})`; `PreconditionFailed` →
   FITCHECK_ALREADY_TAKEN. Only the winner of concurrent calls reaches Bedrock.
5. The slot is spent once the model has answered (valid or not). If Bedrock fails **before** any answer
   (throttled, unavailable, refused), the entry is deleted so the trip can be retried.
6. A valid answer is filtered (BR-10) and stored as `{status: 'done', keys, result}`; two invalid answers
   are stored as `invalid` and return TAGGING_INVALID_OUTPUT (manual entry).

## Alternatives
- Ledger written only after a successful answer (the first M3 version): concurrent calls and repeated
  invalid answers each made billed calls (found by the review).
- Mapping `sub` to the identity ID with the user's ID token (`GetId` with logins): AppSync does not hand
  the ID token to the Lambda.
- Lambda-issued presigned upload URLs under `fitchecks/<sub>/...`: secure, but drops Amplify Storage and
  the identity-scoped paths the brief asks for.
- DynamoDB for the ledger: the Trip record does not exist yet, and data-stack access from the function
  risks a CDK cycle; S3 conditional writes give the same atomicity.

## Consequences
- A user can only ever get tags for photos they uploaded themselves.
- At most one billed Converse request (plus the one documented stricter retry) per trip, and at most 20
  taggings per user per day.
- Two to three extra small S3 requests per tagging.
- Known ceilings (marked `ponytail:` in `logic.ts`): the listing sees the first 1000 ledger objects of a
  user; a Lambda killed mid-call leaves a `pending` entry, so that trip falls back to manual entry.
- `deleteTripData` (M8) must remove the trip's ledger object with its photos.

## Amendment (M8)
`deleteTripData` does not remove the ledger object: it overwrites it with `{status: "deleted"}`. The
item names go (BR-8), but the entry still counts toward the 20-a-day cap, so deleting trips cannot
reset the cap. The overwrite refreshes the object's LastModified, so a deleted entry counts for 24 h
from the deletion: stricter, never looser. A later tagging call for that trip id gets
FITCHECK_ALREADY_TAKEN (the entry is not `done`). The geo Lambda finds the entry with a
`ListObjectsV2` on the exact key (a HEAD would answer 403 for a missing key without `s3:ListBucket`)
and has `s3:ListBucket` conditioned on `tagging-ledger/*` plus `s3:PutObject` on `tagging-ledger/*`.
Photos are deleted by the owner's app (identity-scoped storage rule), not by a Lambda.
