import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:meta/meta.dart';

/// FR-5.8: when a stay counts (dwell) and when the user has left it.
@immutable
class DepartureSettings with ValueEquality {
  const DepartureSettings({this.dwellMinutes = 10, this.leaveDistanceM = 75});

  /// Corrupt stored values fall back to the defaults rather than break
  /// tracking.
  factory DepartureSettings.fromJson(Json json) {
    try {
      return DepartureSettings(
        dwellMinutes: json.number('dwellMinutes').round(),
        leaveDistanceM: json.number('leaveDistanceM').round(),
      )..validate();
    } on Object {
      return const DepartureSettings();
    }
  }

  static const minDwellMinutes = 1;
  static const maxDwellMinutes = 60;

  /// Beyond the 40 m stay radius, with room for GPS jitter.
  static const minLeaveDistanceM = 50;
  static const maxLeaveDistanceM = 300;

  final int dwellMinutes;
  final int leaveDistanceM;

  Duration get dwell => Duration(minutes: dwellMinutes);

  void validate() {
    final ok =
        dwellMinutes >= minDwellMinutes &&
        dwellMinutes <= maxDwellMinutes &&
        leaveDistanceM >= minLeaveDistanceM &&
        leaveDistanceM <= maxLeaveDistanceM;
    if (!ok) {
      throw const AppError(ErrorCode.validationError, 'settings out of range');
    }
  }

  Json toJson() => {
    'dwellMinutes': dwellMinutes,
    'leaveDistanceM': leaveDistanceM,
  };

  @override
  List<Object?> get props => [dwellMinutes, leaveDistanceM];
}
