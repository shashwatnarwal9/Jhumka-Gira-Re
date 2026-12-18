import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/data/api_codec.dart';

void main() {
  group('graphQLErrorCode (AppSync errorType → app error code)', () {
    test('TC-35 a passing outage is retryable, never a dropped request', () {
      for (final type in [
        'ExecutionTimeout',
        'Lambda:Unhandled',
        'Lambda:ExecutionTimeout',
        'Throttling',
        'DynamoDB:ProvisionedThroughputExceededException',
        'InternalFailure',
        'ServiceUnavailable',
      ]) {
        expect(graphQLErrorCode(type), ErrorCode.networkOffline, reason: type);
      }
    });

    test('a refused identity is FORBIDDEN', () {
      expect(graphQLErrorCode('Unauthorized'), ErrorCode.forbidden);
    });

    test('a malformed request is VALIDATION_ERROR (retrying cannot help)', () {
      for (final type in [
        null,
        'ValidationError',
        'BadRequestException',
        'DynamoDB:ConditionalCheckFailedException',
        'MappingTemplate',
        'SomethingNew',
      ]) {
        expect(
          graphQLErrorCode(type),
          ErrorCode.validationError,
          reason: '$type',
        );
      }
    });
  });
}
