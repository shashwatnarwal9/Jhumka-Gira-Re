import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:meta/meta.dart';

/// One GPS fix on a trip's path (WGS84 degrees, UTC time, accuracy in m).
@immutable
class PathPoint with ValueEquality {
  const PathPoint({
    required this.lat,
    required this.lng,
    required this.t,
    required this.accuracy,
  });

  /// Server points may lack accuracy; they decode with 0.
  factory PathPoint.fromJson(Json json) => PathPoint(
    lat: json.number('lat'),
    lng: json.number('lng'),
    t: json.date('t'),
    accuracy: json.numberOrNull('accuracy') ?? 0,
  );

  final double lat;
  final double lng;
  final DateTime t;
  final double accuracy;

  ({double lat, double lng}) get geo => (lat: lat, lng: lng);

  Json toJson() => {
    'lat': lat,
    'lng': lng,
    't': isoUtc(t),
    'accuracy': accuracy,
  };

  @override
  List<Object?> get props => [lat, lng, t, accuracy];
}
