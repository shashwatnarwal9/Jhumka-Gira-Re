import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/domain/entities/departure_settings.dart';

void main() {
  test('defaults: 10 min stay, 75 m leave distance (FR-5.8)', () {
    const s = DepartureSettings();
    expect(s.dwellMinutes, 10);
    expect(s.leaveDistanceM, 75);
    expect(s.dwell, const Duration(minutes: 10));
  });

  test('round-trips through its stored form', () {
    const s = DepartureSettings(dwellMinutes: 15, leaveDistanceM: 120);
    expect(DepartureSettings.fromJson(s.toJson()), s);
  });

  test('out-of-range values are refused with VALIDATION_ERROR', () {
    for (final (dwell, leave) in [(0, 75), (61, 75), (10, 49), (10, 301)]) {
      expect(
        () => DepartureSettings(
          dwellMinutes: dwell,
          leaveDistanceM: leave,
        ).validate(),
        throwsA(
          isA<AppError>().having(
            (e) => e.code,
            'code',
            ErrorCode.validationError,
          ),
        ),
        reason: '$dwell min / $leave m',
      );
    }
  });

  test('stored values that are corrupt fall back to the defaults', () {
    expect(
      DepartureSettings.fromJson(const {
        'dwellMinutes': -3,
        'leaveDistanceM': 'x',
      }),
      const DepartureSettings(),
    );
  });
}
