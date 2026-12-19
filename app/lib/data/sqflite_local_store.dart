import 'dart:convert';

import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// sqflite-backed [LocalStore]. Tables are created with `IF NOT EXISTS` on
/// every open, so later milestones add tables without migrations. Uses
/// select-then-write instead of UPSERT: Android 8 ships SQLite 3.18.
class SqfliteLocalStore implements LocalStore {
  SqfliteLocalStore(this.db);

  final Database db;

  static Future<SqfliteLocalStore> open({String name = 'jhumka.db'}) async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), name),
      onOpen: (db) async {
        await db.execute(SqflitePositionBuffer.createTable);
        await db.execute('''
        CREATE TABLE IF NOT EXISTS records (
          type TEXT NOT NULL,
          id TEXT NOT NULL,
          trip_id TEXT NOT NULL,
          json TEXT NOT NULL,
          dirty INTEGER NOT NULL,
          remote INTEGER NOT NULL,
          rev INTEGER NOT NULL,
          PRIMARY KEY (type, id)
        )''');
        // "All good" taps written by the notification background isolate.
        await db.execute('''
        CREATE TABLE IF NOT EXISTS quick_answers (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          trip_id TEXT NOT NULL,
          check_id TEXT NOT NULL,
          at INTEGER NOT NULL
        )''');
        await db.execute('''
        CREATE TABLE IF NOT EXISTS settings (
          key TEXT PRIMARY KEY,
          json TEXT NOT NULL
        )''');
      },
    );
    return SqfliteLocalStore(db);
  }

  @override
  Future<void> putLocal(
    RecordType type,
    Json json, {
    required String tripId,
  }) => db.transaction((tx) async {
    final old = await _row(tx, type, json.str('id'));
    await _write(
      tx,
      type,
      json,
      tripId,
      dirty: true,
      remote: old?['remote'] == 1,
      rev: ((old?['rev'] as int?) ?? 0) + 1,
      exists: old != null,
    );
  });

  @override
  Future<void> putRemote(
    RecordType type,
    Json json, {
    required String tripId,
  }) => db.transaction((tx) async {
    final old = await _row(tx, type, json.str('id'));
    if (old?['dirty'] == 1) return;
    await _write(
      tx,
      type,
      json,
      tripId,
      dirty: false,
      remote: true,
      rev: (old?['rev'] as int?) ?? 0,
      exists: old != null,
    );
  });

  @override
  Future<List<Json>> list(RecordType type, {String? tripId}) async {
    final rows = await db.query(
      'records',
      columns: ['json'],
      where: tripId == null ? 'type = ?' : 'type = ? AND trip_id = ?',
      whereArgs: [type.name, ?tripId],
      orderBy: 'rowid',
    );
    return [for (final r in rows) jsonDecode(r['json']! as String) as Json];
  }

  @override
  Future<List<StoredRecord>> dirty() async {
    final rows = await db.query('records', where: 'dirty = 1');
    return [
      for (final r in rows)
        StoredRecord(
          type: RecordType.values.byName(r['type']! as String),
          json: jsonDecode(r['json']! as String) as Json,
          remote: r['remote'] == 1,
          rev: r['rev']! as int,
        ),
    ];
  }

  @override
  Future<void> markSynced(StoredRecord sent) => db.rawUpdate(
    'UPDATE records SET remote = 1, '
    'dirty = CASE WHEN rev = ? THEN 0 ELSE 1 END '
    'WHERE type = ? AND id = ?',
    [sent.rev, sent.type.name, sent.id],
  );

  @override
  Future<void> deleteTrip(String tripId) =>
      db.delete('records', where: 'trip_id = ?', whereArgs: [tripId]);

  @override
  Future<void> clear() => db.delete('records');

  Future<Map<String, Object?>?> _row(
    DatabaseExecutor tx,
    RecordType type,
    String id,
  ) async {
    final rows = await tx.query(
      'records',
      where: 'type = ? AND id = ?',
      whereArgs: [type.name, id],
    );
    return rows.firstOrNull;
  }

  Future<void> _write(
    DatabaseExecutor tx,
    RecordType type,
    Json json,
    String tripId, {
    required bool dirty,
    required bool remote,
    required int rev,
    required bool exists,
  }) async {
    final values = {
      'trip_id': tripId,
      'json': jsonEncode(json),
      'dirty': dirty ? 1 : 0,
      'remote': remote ? 1 : 0,
      'rev': rev,
    };
    if (exists) {
      await tx.update(
        'records',
        values,
        where: 'type = ? AND id = ?',
        whereArgs: [type.name, json.str('id')],
      );
    } else {
      await tx.insert('records', {
        'type': type.name,
        'id': json.str('id'),
        ...values,
      });
    }
  }
}
