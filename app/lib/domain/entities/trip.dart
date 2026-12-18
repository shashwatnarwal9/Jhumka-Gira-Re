import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:meta/meta.dart';

enum TripStatus { active, ended }

/// A recorded outing. State machine: (none) → ACTIVE → ENDED; deletable
/// only when ENDED (docs/diagrams/state-trip.mmd).
@immutable
class Trip with ValueEquality {
  const Trip({
    required this.id,
    required this.status,
    required this.startedAt,
    this.title,
    this.endedAt,
    this.distanceM = 0,
    this.fitcheckPhotoKey,
    this.itemPhotoKeys = const [],
  });

  factory Trip.fromJson(Json json) => Trip(
    id: json.str('id'),
    title: json.strOrNull('title'),
    status: enumFromWire(TripStatus.values, json['status']),
    startedAt: json.date('startedAt'),
    endedAt: json.dateOrNull('endedAt'),
    distanceM: json.numberOrNull('distanceM') ?? 0,
    fitcheckPhotoKey: json.strOrNull('fitcheckPhotoKey'),
    itemPhotoKeys: json.strList('itemPhotoKeys'),
  );

  final String id;
  final String? title;
  final TripStatus status;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double distanceM;
  final String? fitcheckPhotoKey;
  final List<String> itemPhotoKeys;

  /// Starts a new ACTIVE trip. BR-2: refused while another trip is ACTIVE.
  static Result<Trip> start({
    required String id,
    required DateTime at,
    required Trip? currentActive,
    String? title,
    String? fitcheckPhotoKey,
    List<String> itemPhotoKeys = const [],
  }) {
    if (currentActive?.status == TripStatus.active) {
      return Err.of(ErrorCode.tripAlreadyActive, currentActive!.id);
    }
    final trimmed = title?.trim();
    return Ok(
      Trip(
        id: id,
        status: TripStatus.active,
        startedAt: at,
        title: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
        fitcheckPhotoKey: fitcheckPhotoKey,
        itemPhotoKeys: itemPhotoKeys,
      ),
    );
  }

  bool get isActive => status == TripStatus.active;
  bool get canDelete => status == TripStatus.ended;

  /// The only legal transition is ACTIVE → ENDED; anything else throws.
  Trip transitionTo(TripStatus next, {required DateTime at}) {
    if (status == TripStatus.active && next == TripStatus.ended) {
      return copyWith(status: next, endedAt: at);
    }
    throw AppError(
      ErrorCode.illegalStateTransition,
      'Trip ${status.wire} -> ${next.wire}',
    );
  }

  Trip end(DateTime at) => transitionTo(TripStatus.ended, at: at);

  Trip copyWith({
    TripStatus? status,
    DateTime? endedAt,
    double? distanceM,
    String? fitcheckPhotoKey,
    List<String>? itemPhotoKeys,
  }) => Trip(
    id: id,
    title: title,
    status: status ?? this.status,
    startedAt: startedAt,
    endedAt: endedAt ?? this.endedAt,
    distanceM: distanceM ?? this.distanceM,
    fitcheckPhotoKey: fitcheckPhotoKey ?? this.fitcheckPhotoKey,
    itemPhotoKeys: itemPhotoKeys ?? this.itemPhotoKeys,
  );

  Json toJson() => {
    'id': id,
    'title': title,
    'status': status.wire,
    'startedAt': isoUtc(startedAt),
    'endedAt': endedAt == null ? null : isoUtc(endedAt!),
    'distanceM': distanceM,
    'fitcheckPhotoKey': fitcheckPhotoKey,
    'itemPhotoKeys': itemPhotoKeys,
  };

  @override
  List<Object?> get props => [
    id,
    title,
    status,
    startedAt,
    endedAt,
    distanceM,
    fitcheckPhotoKey,
    itemPhotoKeys,
  ];
}
