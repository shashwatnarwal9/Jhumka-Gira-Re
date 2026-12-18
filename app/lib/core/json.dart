/// JSON object as decoded by `dart:convert`.
typedef Json = Map<String, Object?>;

/// Defensive, typed reads. Required fields throw [FormatException] when
/// missing or of the wrong type; optional ones return null when absent.
extension JsonRead on Json {
  String str(String key) => switch (this[key]) {
    final String v => v,
    final v => throw FormatException('Expected a string at "$key"', v),
  };

  String? strOrNull(String key) => switch (this[key]) {
    null => null,
    final String v => v,
    final v => throw FormatException('Expected a string at "$key"', v),
  };

  double number(String key) => switch (this[key]) {
    final num v => v.toDouble(),
    final v => throw FormatException('Expected a number at "$key"', v),
  };

  double? numberOrNull(String key) => this[key] == null ? null : number(key);

  int? intOrNull(String key) => numberOrNull(key)?.round();

  bool boolOr(String key, {required bool fallback}) => switch (this[key]) {
    null => fallback,
    final bool v => v,
    final v => throw FormatException('Expected a bool at "$key"', v),
  };

  DateTime date(String key) => DateTime.parse(str(key)).toUtc();

  DateTime? dateOrNull(String key) =>
      this[key] == null ? null : DateTime.parse(str(key)).toUtc();

  List<String> strList(String key) => switch (this[key]) {
    null => const [],
    final List<Object?> v => [for (final e in v) e! as String],
    final v => throw FormatException('Expected a list at "$key"', v),
  };
}

/// ISO-8601 UTC with milliseconds, the AWSDateTime form used on the wire.
String isoUtc(DateTime time) => time.toUtc().toIso8601String();
