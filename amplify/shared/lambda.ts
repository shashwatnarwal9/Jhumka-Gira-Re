/** Wire error codes: identical to docs/ERROR_CODES.md and app/lib/core/errors.dart. */
export type ErrorCode =
  | 'AUTH_REQUIRED'
  | 'FORBIDDEN'
  | 'VALIDATION_ERROR'
  | 'LOCATION_PERMISSION_DENIED'
  | 'LOCATION_PERMISSION_PERMANENTLY_DENIED'
  | 'LOCATION_SERVICES_OFF'
  | 'TRIP_ALREADY_ACTIVE'
  | 'TRIP_NOT_ACTIVE'
  | 'ILLEGAL_STATE_TRANSITION'
  | 'FITCHECK_ALREADY_TAKEN'
  | 'TOO_MANY_PHOTOS'
  | 'UPLOAD_FAILED'
  | 'TAGGING_FAILED'
  | 'TAGGING_INVALID_OUTPUT'
  | 'NO_TRACKABLE_ITEMS'
  | 'NOTIFICATION_PERMISSION_DENIED'
  | 'NO_PATH_IN_WINDOW'
  | 'PLACES_UNAVAILABLE'
  | 'NETWORK_OFFLINE'
  | 'RATE_LIMITED'
  | 'FRIEND_CODE_UNKNOWN'
  | 'NOT_FRIENDS';

export type ErrorEnvelope = { error: { code: ErrorCode; message: string } };

export class AppError extends Error {
  constructor(
    readonly code: ErrorCode,
    message: string,
  ) {
    super(message);
  }
}

export const isRecord = (v: unknown): v is Record<string, unknown> =>
  typeof v === 'object' && v !== null && !Array.isArray(v);

/** An error's name (ThrottlingException, NoSuchKey, ...): safe to log, unlike its message. */
export const errorName = (e: unknown): string => (e instanceof Error ? e.name : typeof e);

/**
 * Our own AppError messages pass through; AWS messages and stack traces never do: any other error
 * becomes `codes[its name]` (else [fallback]) with the fixed [message].
 */
export const errorEnvelope = (
  e: unknown,
  message: string,
  fallback: ErrorCode,
  codes: Partial<Record<string, ErrorCode>> = {},
): ErrorEnvelope => {
  if (e instanceof AppError) return { error: { code: e.code, message: e.message } };
  return { error: { code: codes[errorName(e)] ?? fallback, message } };
};

export const requireSub = (identity: unknown): string => {
  const sub = isRecord(identity) ? identity.sub : undefined;
  if (typeof sub !== 'string' || sub === '') {
    throw new AppError('AUTH_REQUIRED', 'Sign-in required.');
  }
  return sub;
};

/** AWSJSON arrives either as a JSON string or already parsed. */
export const parseAwsJson = (value: unknown): unknown => {
  if (typeof value !== 'string') return value;
  try {
    return JSON.parse(value) as unknown;
  } catch {
    throw new AppError('VALIDATION_ERROR', 'Value is not valid JSON.');
  }
};
