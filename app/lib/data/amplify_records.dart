import 'dart:convert';

import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/data/amplify_api.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';

/// [RemoteRecords] over the generated Amplify model CRUD (owner-scoped).
class AmplifyRecords implements RemoteRecords {
  const AmplifyRecords();

  static const Map<RecordType, String> _model = {
    RecordType.trip: 'Trip',
    RecordType.item: 'Item',
    RecordType.check: 'Check',
    RecordType.lostCase: 'LostCase',
  };

  static const Map<RecordType, String> _fields = {
    RecordType.trip:
        'id title status startedAt endedAt distanceM fitcheckPhotoKey '
        'itemPhotoKeys',
    RecordType.item:
        'id tripId name category description wornOn sourcePhotoKeys '
        'addedManually status',
    RecordType.check:
        'id tripId type status lat lng placeName arrivedAt departedAt '
        'stayMinutes presentItemIds missingItemIds answeredAt answeredVia '
        'previousAnswers',
    RecordType.lostCase:
        'id tripId itemId windowStart windowEnd lastPresentCheckId '
        'firstMissingCheckId candidates openedAt resolvedAt outcome',
  };

  /// AWSJSON fields travel as JSON strings.
  static const Map<RecordType, List<String>> _awsJson = {
    RecordType.check: ['previousAnswers'],
    RecordType.lostCase: ['candidates'],
  };

  /// Idempotent: if an earlier create reached the server but its response
  /// was lost, the retry hits DynamoDB's condition check and becomes an update.
  @override
  Future<void> create(RecordType type, Json json) async {
    try {
      await _mutate('create', type, json);
    } on AppError catch (e) {
      if (!e.message.contains('ConditionalCheckFailed')) rethrow;
      await _mutate('update', type, json);
    }
  }

  @override
  Future<void> update(RecordType type, Json json) =>
      _mutate('update', type, json);

  Future<void> _mutate(String verb, RecordType type, Json json) {
    final model = _model[type]!;
    final input = {...json};
    for (final field in _awsJson[type] ?? const <String>[]) {
      if (input[field] != null) input[field] = jsonEncode(input[field]);
    }
    return runGraphQL(
      'mutation M(\$input: ${_cap(verb)}${model}Input!) '
      '{ $verb$model(input: \$input) { id } }',
      variables: {'input': input},
      mutation: true,
    );
  }

  @override
  Future<List<Json>> listAll(RecordType type) async {
    final model = _model[type]!;
    final out = <Json>[];
    String? nextToken;
    do {
      final data = await runGraphQL(
        'query L(\$nextToken: String) { list${model}s(limit: 1000, '
        'nextToken: \$nextToken) { items { ${_fields[type]} } nextToken } }',
        variables: {'nextToken': nextToken},
      );
      final page = data['list${model}s']! as Json;
      for (final item in page['items']! as List<Object?>) {
        final json = {...item! as Json};
        for (final field in _awsJson[type] ?? const <String>[]) {
          if (json[field] case final String s) json[field] = jsonDecode(s);
        }
        out.add(json);
      }
      nextToken = page['nextToken'] as String?;
    } while (nextToken != null);
    return out;
  }

  /// A record that is already gone (never synced, or deleted by an earlier
  /// try) fails the resolver's condition check; that counts as deleted.
  @override
  Future<void> delete(RecordType type, String id) async {
    final model = _model[type]!;
    try {
      await runGraphQL(
        'mutation D(\$input: Delete${model}Input!) '
        '{ delete$model(input: \$input) { id } }',
        variables: {
          'input': {'id': id},
        },
        mutation: true,
      );
    } on AppError catch (e) {
      if (!e.message.contains('ConditionalCheckFailed')) rethrow;
    }
  }

  static String _cap(String s) => s[0].toUpperCase() + s.substring(1);
}
