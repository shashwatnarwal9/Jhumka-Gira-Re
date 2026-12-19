import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:amplify_storage_s3/amplify_storage_s3.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/ports/photo_store.dart';

/// [PhotoStore] over Amplify Storage: `fitchecks/<identityId>/<tripId>/...`,
/// readable and writable only by that identity. Each object carries the
/// user's `sub` as `owner-sub` metadata, which the tagging Lambda checks.
class AmplifyPhotoStore implements PhotoStore {
  const AmplifyPhotoStore();

  @override
  Future<Result<String>> upload({
    required String localPath,
    required String tripId,
    required String fileName,
  }) async {
    try {
      final user = await Amplify.Auth.getCurrentUser();
      final result = await Amplify.Storage.uploadFile(
        localFile: AWSFile.fromPath(localPath),
        path: StoragePath.fromIdentityId(
          (identityId) => 'fitchecks/$identityId/$tripId/$fileName',
        ),
        options: StorageUploadFileOptions(
          metadata: {'owner-sub': user.userId},
        ),
      ).result;
      return Ok(result.uploadedItem.path);
    } on AuthException catch (e) {
      return Err.of(ErrorCode.authRequired, e.message);
    } on StorageException catch (e) {
      return Err.of(ErrorCode.uploadFailed, e.message);
    }
  }

  @override
  Future<Result<void>> delete(String key) async {
    try {
      await Amplify.Storage.remove(path: StoragePath.fromString(key)).result;
      return const Ok(null);
    } on StorageException catch (e) {
      return Err.of(ErrorCode.networkOffline, e.message);
    }
  }

  @override
  Future<Result<Uri>> viewUrl(String key) async {
    try {
      final result = await Amplify.Storage.getUrl(
        path: StoragePath.fromString(key),
        options: const StorageGetUrlOptions(
          pluginOptions: S3GetUrlPluginOptions(expiresIn: Duration(hours: 1)),
        ),
      ).result;
      return Ok(result.url);
    } on StorageException catch (e) {
      return Err.of(ErrorCode.networkOffline, e.message);
    }
  }
}
