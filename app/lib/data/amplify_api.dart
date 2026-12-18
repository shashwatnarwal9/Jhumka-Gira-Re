import 'dart:convert';

import 'package:amplify_flutter/amplify_flutter.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';

/// Runs one GraphQL operation through Amplify (Cognito user-pool auth) and
/// returns the decoded `data` object. Failures become [AppError]s.
Future<Json> runGraphQL(
  String document, {
  Json variables = const {},
  bool mutation = false,
}) async {
  final request = GraphQLRequest<String>(
    document: document,
    variables: variables,
  );
  try {
    final operation = mutation
        ? Amplify.API.mutate(request: request)
        : Amplify.API.query(request: request);
    final response = await operation.response;
    if (response.hasErrors) {
      final first = response.errors.first;
      throw AppError(
        first.errorType == 'Unauthorized'
            ? ErrorCode.forbidden
            : ErrorCode.validationError,
        '${first.errorType}: ${first.message}',
      );
    }
    final data = response.data;
    if (data == null) {
      throw const AppError(ErrorCode.networkOffline, 'empty response');
    }
    return jsonDecode(data) as Json;
  } on SignedOutException {
    throw const AppError(ErrorCode.authRequired);
  } on SessionExpiredException {
    throw const AppError(ErrorCode.authRequired);
  } on NetworkException catch (e) {
    throw AppError(ErrorCode.networkOffline, e.message);
  } on HttpStatusException catch (e) {
    throw AppError(
      e.response.statusCode == 401
          ? ErrorCode.authRequired
          : ErrorCode.networkOffline,
      'HTTP ${e.response.statusCode}',
    );
  } on ApiException catch (e) {
    throw AppError(ErrorCode.networkOffline, e.message);
  }
}
