import 'package:jhumka_gira_re/core/json.dart';

enum RecordType { trip, item, check, lostCase }

/// A cached record plus its sync bookkeeping.
class StoredRecord {
  const StoredRecord({
    required this.type,
    required this.json,
    required this.remote,
    required this.rev,
  });

  final RecordType type;
  final Json json;

  /// Already exists on the server: sync updates it, otherwise creates it.
  final bool remote;

  /// Bumped on every local write; sync clears `dirty` only for the revision
  /// it sent, so a write made during a sync is not lost.
  final int rev;

  String get id => json.str('id');
}

/// Local, offline-first cache of the user's records.
abstract interface class LocalStore {
  /// Local write: visible immediately and marked dirty for sync.
  Future<void> putLocal(RecordType type, Json json, {required String tripId});

  /// Server copy: stored clean, unless a dirty local version exists (the
  /// local change wins until it is synced).
  Future<void> putRemote(RecordType type, Json json, {required String tripId});

  Future<List<Json>> list(RecordType type, {String? tripId});

  Future<List<StoredRecord>> dirty();

  Future<void> markSynced(StoredRecord sent);

  /// Every record of the trip, synced or not.
  Future<void> deleteTrip(String tripId);

  Future<void> clear();
}

/// In-memory [LocalStore] for tests and as a reference implementation.
class MemoryLocalStore implements LocalStore {
  final _rows = <(RecordType, String), _Row>{};

  @override
  Future<void> putLocal(
    RecordType type,
    Json json, {
    required String tripId,
  }) async {
    final key = (type, json.str('id'));
    final old = _rows[key];
    _rows[key] = _Row(
      json,
      tripId,
      dirty: true,
      remote: old?.remote ?? false,
      rev: (old?.rev ?? 0) + 1,
    );
  }

  @override
  Future<void> putRemote(
    RecordType type,
    Json json, {
    required String tripId,
  }) async {
    final key = (type, json.str('id'));
    final old = _rows[key];
    if (old != null && old.dirty) return;
    _rows[key] = _Row(
      json,
      tripId,
      dirty: false,
      remote: true,
      rev: old?.rev ?? 0,
    );
  }

  @override
  Future<List<Json>> list(RecordType type, {String? tripId}) async => [
    for (final MapEntry(:key, :value) in _rows.entries)
      if (key.$1 == type && (tripId == null || value.tripId == tripId))
        value.json,
  ];

  @override
  Future<List<StoredRecord>> dirty() async => [
    for (final MapEntry(:key, :value) in _rows.entries)
      if (value.dirty)
        StoredRecord(
          type: key.$1,
          json: value.json,
          remote: value.remote,
          rev: value.rev,
        ),
  ];

  @override
  Future<void> markSynced(StoredRecord sent) async {
    final key = (sent.type, sent.id);
    final row = _rows[key];
    if (row == null) return;
    _rows[key] = _Row(
      row.json,
      row.tripId,
      dirty: row.rev != sent.rev,
      remote: true,
      rev: row.rev,
    );
  }

  @override
  Future<void> deleteTrip(String tripId) async =>
      _rows.removeWhere((_, row) => row.tripId == tripId);

  @override
  Future<void> clear() async => _rows.clear();
}

class _Row {
  _Row(
    this.json,
    this.tripId, {
    required this.dirty,
    required this.remote,
    required this.rev,
  });

  final Json json;
  final String tripId;
  final bool dirty;
  final bool remote;
  final int rev;
}
