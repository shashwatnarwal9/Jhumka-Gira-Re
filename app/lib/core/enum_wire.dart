/// Wire names shared with GraphQL and the Lambdas: `tripAlreadyActive` ⇄
/// `TRIP_ALREADY_ACTIVE`.
extension EnumWire on Enum {
  String get wire =>
      name.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]}').toUpperCase();
}

/// Parses a wire name; throws [FormatException] for unknown values.
T enumFromWire<T extends Enum>(List<T> values, Object? wire) {
  for (final value in values) {
    if (value.wire == wire) return value;
  }
  throw FormatException('Unknown $T value', wire);
}
