import 'package:jhumka_gira_re/core/result.dart';

/// Private photo storage (identity-scoped, FR-4.1).
abstract interface class PhotoStore {
  /// Uploads an already compressed photo; returns its storage key.
  Future<Result<String>> upload({
    required String localPath,
    required String tripId,
    required String fileName,
  });

  /// A short-lived URL to display a photo (presigned, or a local file).
  Future<Result<Uri>> viewUrl(String key);

  /// BR-8. Deleting a photo that is already gone succeeds.
  Future<Result<void>> delete(String key);
}
