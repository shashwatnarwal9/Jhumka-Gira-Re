import 'dart:convert';

import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/domain/entities/departure_settings.dart';
import 'package:jhumka_gira_re/domain/ports/settings_store.dart';
import 'package:sqflite/sqflite.dart';

/// Defaults come from `--dart-define` (DWELL_MINUTES=1 for demos).
DepartureSettings configuredDefaults() {
  try {
    return const DepartureSettings(
      // ignore: avoid_redundant_argument_values, set by --dart-define.
      dwellMinutes: AppConfig.dwellMinutes,
      // ignore: avoid_redundant_argument_values, set by --dart-define.
      leaveDistanceM: AppConfig.leaveDistanceM,
    )..validate();
  } on Object {
    return const DepartureSettings();
  }
}

class SqfliteSettingsStore implements SettingsStore {
  SqfliteSettingsStore(this._db);

  final Database _db;
  static const _key = 'departure';

  @override
  Future<DepartureSettings> load() async {
    final rows = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [_key],
    );
    if (rows.isEmpty) return configuredDefaults();
    return DepartureSettings.fromJson(
      jsonDecode(rows.single['json']! as String) as Json,
    );
  }

  @override
  Future<void> save(DepartureSettings settings) async {
    settings.validate();
    await _db.rawInsert(
      'INSERT OR REPLACE INTO settings (key, json) VALUES (?, ?)',
      [_key, jsonEncode(settings.toJson())],
    );
  }
}

class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([this._settings]);

  DepartureSettings? _settings;

  @override
  Future<DepartureSettings> load() async => _settings ?? configuredDefaults();

  @override
  Future<void> save(DepartureSettings settings) async {
    settings.validate();
    _settings = settings;
  }
}
