import 'dart:async';

import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/logger.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/trip_repository.dart';

/// Server side of record sync. Methods throw [AppError] on failure.
/// [create] must succeed when the record already exists (a retry after a lost
/// response), so sync can never get stuck on a duplicate create.
abstract interface class RemoteRecords {
  Future<void> create(RecordType type, Json json);
  Future<void> update(RecordType type, Json json);
  Future<List<Json>> listAll(RecordType type);

  /// Deleting a record that does not exist succeeds.
  Future<void> delete(RecordType type, String id);
}

/// Offline-first [TripRepository]: every write lands in [LocalStore] first;
/// [sync] pushes dirty records to [RemoteRecords] (none = local-only mode).
class RecordTripRepository implements TripRepository {
  RecordTripRepository(this._local, {RemoteRecords? remote}) : _remote = remote;

  final LocalStore _local;
  final RemoteRecords? _remote;
  Future<Result<void>>? _inFlight;
  bool _again = false;

  @override
  Future<List<Trip>> trips() async {
    final trips = [
      for (final json in await _local.list(RecordType.trip))
        Trip.fromJson(json),
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return trips;
  }

  @override
  Future<Trip?> activeTrip() async {
    for (final trip in await trips()) {
      if (trip.isActive) return trip;
    }
    return null;
  }

  @override
  Future<void> saveTrip(Trip trip) async {
    await _local.putLocal(RecordType.trip, trip.toJson(), tripId: trip.id);
    unawaited(sync());
  }

  @override
  Future<List<Item>> items(String tripId) async => [
    for (final json in await _local.list(RecordType.item, tripId: tripId))
      Item.fromJson(json),
  ];

  @override
  Future<void> saveItems(List<Item> items) async {
    for (final item in items) {
      await _local.putLocal(
        RecordType.item,
        item.toJson(),
        tripId: item.tripId,
      );
    }
    unawaited(sync());
  }

  @override
  Future<List<Check>> checks(String tripId) async => [
    for (final json in await _local.list(RecordType.check, tripId: tripId))
      Check.fromJson(json),
  ]..sort((a, b) => a.evidenceTime.compareTo(b.evidenceTime));

  @override
  Future<void> saveCheck(Check check) async {
    await _local.putLocal(
      RecordType.check,
      check.toJson(),
      tripId: check.tripId,
    );
    unawaited(sync());
  }

  @override
  Future<List<LostCase>> lostCases(String tripId) async => [
    for (final json in await _local.list(RecordType.lostCase, tripId: tripId))
      LostCase.fromJson(json),
  ]..sort((a, b) => a.openedAt.compareTo(b.openedAt));

  @override
  Future<void> saveLostCase(LostCase lostCase) async {
    await _local.putLocal(
      RecordType.lostCase,
      lostCase.toJson(),
      tripId: lostCase.tripId,
    );
    unawaited(sync());
  }

  /// One sync at a time; a request during a sync triggers one more pass so
  /// records saved meanwhile are not left behind.
  @override
  Future<Result<void>> sync() {
    if (_inFlight != null) {
      _again = true;
      return _inFlight!;
    }
    return _inFlight = _pushLoop().whenComplete(() => _inFlight = null);
  }

  Future<Result<void>> _pushLoop() async {
    Result<void> result;
    do {
      _again = false;
      result = await _push();
    } while (_again && result.isOk);
    return result;
  }

  Future<Result<void>> _push() async {
    final remote = _remote;
    if (remote == null) return const Ok(null);
    final dirty = await _local.dirty()
      ..sort((a, b) => a.type.index.compareTo(b.type.index));
    for (final record in dirty) {
      try {
        if (record.remote) {
          await remote.update(record.type, record.json);
        } else {
          await remote.create(record.type, record.json);
        }
        await _local.markSynced(record);
      } on AppError catch (e) {
        Log.info('sync.failed', {
          'type': record.type.name,
          'code': e.code.wire,
        });
        return Err(e);
      }
    }
    return const Ok(null);
  }

  @override
  Future<Result<void>> refresh() async {
    final pushed = await sync();
    final remote = _remote;
    if (pushed is Err<void> || remote == null) return pushed;
    try {
      for (final type in RecordType.values) {
        for (final json in await remote.listAll(type)) {
          await _local.putRemote(type, json, tripId: _tripIdOf(type, json));
        }
      }
      return const Ok(null);
    } on AppError catch (e) {
      return Err(e);
    }
  }

  @override
  Future<bool> hasUnsyncedChanges() async =>
      _remote != null && (await _local.dirty()).isNotEmpty;

  @override
  Future<void> clearLocal() => _local.clear();

  /// Pulls first, so records this phone has not seen yet are deleted too;
  /// children before the trip, so a failure never leaves orphans behind a
  /// deleted trip.
  // ponytail: needs a connection (no tombstone queue); the trip stays listed
  // and the user retries.
  @override
  Future<Result<void>> deleteTrip(String tripId) async {
    final remote = _remote;
    if (remote != null) {
      final pulled = await refresh();
      if (pulled is Err<void>) return pulled;
      try {
        for (final type in RecordType.values.reversed) {
          for (final json in await _local.list(type, tripId: tripId)) {
            await remote.delete(type, json.str('id'));
          }
        }
      } on AppError catch (e) {
        return Err(e);
      }
    }
    await _local.deleteTrip(tripId);
    return const Ok(null);
  }

  static String _tripIdOf(RecordType type, Json json) =>
      type == RecordType.trip ? json.str('id') : json.str('tripId');
}
