import 'package:jhumka_gira_re/core/errors.dart';

/// Outcome of an operation that can fail with a known [AppError].
///
/// Used across layers (ports, controllers) instead of throwing for expected
/// failures. Domain invariants (illegal state transitions) still throw.
sealed class Result<T> {
  const Result();

  T? get valueOrNull => switch (this) {
    Ok<T>(:final value) => value,
    Err<T>() => null,
  };

  AppError? get errorOrNull => switch (this) {
    Ok<T>() => null,
    Err<T>(:final error) => error,
  };

  bool get isOk => this is Ok<T>;
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

final class Err<T> extends Result<T> {
  const Err(this.error);
  Err.of(ErrorCode code, [String message = ''])
    : error = AppError(code, message);
  final AppError error;
}
