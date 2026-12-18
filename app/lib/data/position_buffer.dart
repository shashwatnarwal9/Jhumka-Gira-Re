import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/ports/position_buffer.dart';
import 'package:sqflite/sqflite.dart';

/// sqflite [PositionBuffer] in the app database (table created by
/// `SqfliteLocalStore.open`). Survives app kills and offline periods.
class SqflitePositionBuffer implements PositionBuffer {
  SqflitePositionBuffer(this._db);

  final Database _db;

  static const createTable = '''
    CREATE TABLE IF NOT EXISTS positions (
      seq INTEGER PRIMARY KEY AUTOINCREMENT,
      trip_id TEXT NOT NULL,
      lat REAL NOT NULL,
      lng REAL NOT NULL,
      t INTEGER NOT NULL,
      accuracy REAL NOT NULL,
      uploaded INTEGER NOT NULL DEFAULT 0
    )''';

  @override
  Future<void> append(String tripId, PathPoint point) => _db.insert(
    'positions',
    {
      'trip_id': tripId,
      'lat': point.lat,
      'lng': point.lng,
      't': point.t.millisecondsSinceEpoch,
      'accuracy': point.accuracy,
    },
  );

  @override
  Future<List<BufferedPoint>> pending({int limit = 100}) async {
    final rows = await _db.query(
      'positions',
      where: 'uploaded = 0',
      orderBy: 'seq',
      limit: limit,
    );
    return [
      for (final r in rows)
        (
          seq: r['seq']! as int,
          tripId: r['trip_id']! as String,
          point: _point(r),
        ),
    ];
  }

  @override
  Future<int> pendingCount() async =>
      Sqflite.firstIntValue(
        await _db.rawQuery('SELECT COUNT(*) FROM positions WHERE uploaded = 0'),
      ) ??
      0;

  @override
  Future<void> markUploaded(List<int> seqs) async {
    if (seqs.isEmpty) return;
    await _db.rawUpdate(
      'UPDATE positions SET uploaded = 1 '
      'WHERE seq IN (${List.filled(seqs.length, '?').join(',')})',
      seqs,
    );
  }

  @override
  Future<List<PathPoint>> path(String tripId) async {
    final rows = await _db.query(
      'positions',
      where: 'trip_id = ?',
      whereArgs: [tripId],
      orderBy: 't, seq',
    );
    return [for (final r in rows) _point(r)];
  }

  @override
  Future<void> deleteTrip(String tripId) =>
      _db.delete('positions', where: 'trip_id = ?', whereArgs: [tripId]);

  @override
  Future<void> clear() => _db.delete('positions');

  static PathPoint _point(Map<String, Object?> r) => PathPoint(
    lat: r['lat']! as double,
    lng: r['lng']! as double,
    t: DateTime.fromMillisecondsSinceEpoch(r['t']! as int, isUtc: true),
    accuracy: (r['accuracy']! as num).toDouble(),
  );
}

/// In-memory [PositionBuffer] (tests, reference behaviour).
class MemoryPositionBuffer implements PositionBuffer {
  final _rows = <({int seq, String tripId, PathPoint point, bool uploaded})>[];
  var _seq = 0;

  @override
  Future<void> append(String tripId, PathPoint point) async =>
      _rows.add((seq: ++_seq, tripId: tripId, point: point, uploaded: false));

  @override
  Future<List<BufferedPoint>> pending({int limit = 100}) async => [
    for (final r in _rows.where((r) => !r.uploaded).take(limit))
      (seq: r.seq, tripId: r.tripId, point: r.point),
  ];

  @override
  Future<int> pendingCount() async => _rows.where((r) => !r.uploaded).length;

  @override
  Future<void> markUploaded(List<int> seqs) async {
    for (var i = 0; i < _rows.length; i++) {
      final r = _rows[i];
      if (seqs.contains(r.seq)) {
        _rows[i] = (
          seq: r.seq,
          tripId: r.tripId,
          point: r.point,
          uploaded: true,
        );
      }
    }
  }

  @override
  Future<List<PathPoint>> path(String tripId) async => [
    for (final r in _rows)
      if (r.tripId == tripId) r.point,
  ]..sort((a, b) => a.t.compareTo(b.t));

  @override
  Future<void> deleteTrip(String tripId) async =>
      _rows.removeWhere((r) => r.tripId == tripId);

  @override
  Future<void> clear() async => _rows.clear();
}
