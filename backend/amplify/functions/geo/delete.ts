import { BatchDeleteDevicePositionHistoryCommand } from '@aws-sdk/client-location';
import { ListObjectsV2Command, PutObjectCommand, type S3Client } from '@aws-sdk/client-s3';
import { AppError, isRecord, type ErrorEnvelope } from '../../shared/lambda';
import { AWS_CODES, deviceIdFor, toEnvelope, type GeoDeps } from './logic';

export type DeleteDeps = GeoDeps & { s3: S3Client; bucket: string };
export type DeleteResult = { deleted: { history: boolean; ledger: boolean } };

/**
 * BR-8, the server data no client can reach: the trip's tracker history (DeviceId from the verified
 * sub) and its tagging-ledger entry. The entry is overwritten, not deleted: the item names go, but it
 * still counts toward the daily tagging cap, so delete-and-retag cannot bypass the cap (ADR-0010).
 * Photos and records are deleted by the owner's app through their owner-scoped APIs.
 */
export const deleteTripData = async (
  deps: DeleteDeps,
  sub: string,
  args: unknown,
): Promise<DeleteResult | ErrorEnvelope> => {
  try {
    const input = isRecord(args) ? args : {};
    const deviceId = deviceIdFor(sub, input.tripId);
    const out = await deps.location.send(
      new BatchDeleteDevicePositionHistoryCommand({
        TrackerName: deps.trackerName,
        DeviceIds: [deviceId],
      }),
    );
    for (const { Error: itemError } of out.Errors ?? []) {
      const code = itemError?.Code ?? '';
      deps.log?.({ itemError: code });
      // ResourceNotFound only means "no history".
      if (code !== 'ResourceNotFoundError') {
        throw new AppError(AWS_CODES[code] ?? 'NETWORK_OFFLINE', 'Path history delete failed.');
      }
    }

    // Listed rather than HEAD: without s3:ListBucket a missing key answers 403, not 404, and the
    // listing permission is scoped to the ledger prefix (backend.ts).
    const Key = `tagging-ledger/${sub}/${String(input.tripId)}.json`;
    const listed = await deps.s3.send(
      new ListObjectsV2Command({ Bucket: deps.bucket, Prefix: Key, MaxKeys: 1 }),
    );
    if (!(listed.Contents ?? []).some((o) => o.Key === Key)) {
      return { deleted: { history: true, ledger: false } };
    }
    await deps.s3.send(
      new PutObjectCommand({
        Bucket: deps.bucket,
        Key,
        Body: JSON.stringify({ status: 'deleted' }),
        ContentType: 'application/json',
      }),
    );
    return { deleted: { history: true, ledger: true } };
  } catch (e) {
    if (!(e instanceof AppError)) deps.log?.({ awsError: e instanceof Error ? e.name : typeof e });
    return toEnvelope(e);
  }
};
