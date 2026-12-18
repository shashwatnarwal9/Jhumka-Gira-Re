import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/core/clock.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:riverpod/riverpod.dart';

class FakeClock implements Clock {
  FakeClock(this.current);

  DateTime current;

  @override
  DateTime now() => current;

  void advance(Duration by) => current = current.add(by);
}

String Function() sequentialIds([String prefix = 'id']) {
  var next = 0;
  return () => '$prefix-${++next}';
}

/// In-memory server for record sync; [offline] makes every call fail.
class FakeRemoteRecords implements RemoteRecords {
  final records = <(RecordType, String), Json>{};
  bool offline = false;
  int creates = 0;
  int updates = 0;

  @override
  Future<void> create(RecordType type, Json json) async {
    _guard();
    // Same contract as AmplifyRecords: a duplicate create acts as an update.
    records[(type, json.str('id'))] = json;
    creates++;
  }

  @override
  Future<void> update(RecordType type, Json json) async {
    _guard();
    final key = (type, json.str('id'));
    if (!records.containsKey(key)) {
      throw const AppError(ErrorCode.validationError, 'missing');
    }
    records[key] = json;
    updates++;
  }

  @override
  Future<List<Json>> listAll(RecordType type) async {
    _guard();
    return [
      for (final MapEntry(:key, :value) in records.entries)
        if (key.$1 == type) value,
    ];
  }

  void _guard() {
    if (offline) throw const AppError(ErrorCode.networkOffline);
  }
}

/// A container wired like the app in fake mode, with deterministic time/ids.
ProviderContainer testContainer({
  required FakeClock clock,
  RecordTripRepository? repository,
  List<Override> extra = const [],
}) => ProviderContainer.test(
  retry: (_, _) => null,
  overrides: [
    clockProvider.overrideWithValue(clock),
    idGeneratorProvider.overrideWithValue(sequentialIds('trip')),
    tripRepositoryProvider.overrideWithValue(
      repository ?? RecordTripRepository(MemoryLocalStore()),
    ),
    authGatewayProvider.overrideWithValue(const LocalOnlyAuthGateway()),
    ...extra,
  ],
);
