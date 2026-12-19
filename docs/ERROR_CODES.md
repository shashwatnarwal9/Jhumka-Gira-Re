# Error codes

The app uses `Result<T>` with `AppError(ErrorCode, message)` (`app/lib/core/`); Lambdas return
`{ "error": { "code", "message" } }`. Wire codes are identical on both sides. User messages are
defined once in `app/lib/core/errors.dart`.

| Code | Layer | User message | Recovery |
|---|---|---|---|
| AUTH_REQUIRED | API, app | Please sign in again. | Session expired: show the Authenticator. |
| FORBIDDEN | Lambda | You don't have access to this. | Client bug or tampering; nothing to retry. |
| VALIDATION_ERROR | Lambda, domain | Something in the request was not valid. | Fix input. For positions only the bad points are rejected; a whole-call VALIDATION_ERROR (malformed request) is not retried. |
| LOCATION_PERMISSION_DENIED | data (location) | Location permission is needed to record your path. | Show the rationale screen, ask again. |
| LOCATION_PERMISSION_PERMANENTLY_DENIED | data (location) | Location is blocked. Enable it in Settings to track trips. | Offer "Open settings" on the next attempt. |
| LOCATION_SERVICES_OFF | data (location) | Turn on location services to start tracking. | Ask the user to switch on device location. |
| TRIP_ALREADY_ACTIVE | domain | You already have an active trip. End it first. | Open the active trip. |
| TRIP_NOT_ACTIVE | domain | This trip is not active. | Refresh; the trip was ended elsewhere. |
| ILLEGAL_STATE_TRANSITION | domain | That action isn't possible right now. | Programming error guard; refresh state. |
| FITCHECK_ALREADY_TAKEN | domain, Lambda | This trip already has its fitcheck. | The trip's one AI call is used: add items by hand (a repeat with the same photos instead returns the stored result). |
| TOO_MANY_PHOTOS | domain, Lambda | Too many item photos for one fitcheck. | Remove photos down to the limit (5). |
| UPLOAD_FAILED | data (S3) | Photo upload failed. Check your connection and retry. | Retry; or enter items by hand. |
| TAGGING_FAILED | Lambda, app | Couldn't tag your photos. Add your items by hand. | Manual entry on the confirm screen. |
| TAGGING_INVALID_OUTPUT | Lambda | The AI answer could not be read. Add your items by hand. | Manual entry (after one stricter retry server-side). |
| NO_TRACKABLE_ITEMS | app | No small items found. Add at least one item by hand. | Manual entry; a trip needs at least one item. |
| NOTIFICATION_PERMISSION_DENIED | data (notifier) | Notifications are off, so checks will appear in the app instead. | PENDING checks shown in-app; offer settings. |
| NO_PATH_IN_WINDOW | application (Lost Mode) | No path was recorded in that time window. | Show the window times only; suggest answering pending checks. |
| PLACES_UNAVAILABLE | Lambda, app | Couldn't load nearby places. Try again. | Keep the map; Retry button. |
| NETWORK_OFFLINE | data, Lambda | You're offline. We'll sync when you're back online. | Work from local cache; buffer and retry with backoff. Lambdas also use it for transient service errors (retryable). Deleting a trip is not queued: the sheet says "Couldn't delete this trip. Check your connection and try again." and the trip stays listed. |
| RATE_LIMITED | Lambda (Bedrock/Location throttling, daily tagging cap) | Too many requests. Try again in a minute. | Back off and retry; the tagging slot is released, so "Try again" works. |
| FRIEND_CODE_UNKNOWN | Lambda (social) | No one has that friend code. Check it and try again. | Ask the friend to read their code again (no 0, O, 1 or I). |
| NOT_FRIENDS | Lambda (social) | You can only share with friends who accepted your request. | Wait for them to accept, or pick another friend. |
