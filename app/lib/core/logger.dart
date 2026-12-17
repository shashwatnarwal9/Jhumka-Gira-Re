import 'dart:developer' as developer;

/// Minimal structured logger. Never log coordinates, photo bytes or keys at
/// info level (privacy, docs/ARCHITECTURE.md).
abstract final class Log {
  static void info(String event, [Map<String, Object?> data = const {}]) =>
      developer.log(data.isEmpty ? event : '$event $data', name: 'jgr');

  static void error(String event, Object error, [StackTrace? stackTrace]) =>
      developer.log(
        event,
        name: 'jgr',
        error: error,
        stackTrace: stackTrace,
        level: 1000,
      );
}
