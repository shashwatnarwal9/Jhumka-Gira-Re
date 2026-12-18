import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:meta/meta.dart';

enum CheckType { startFitcheck, departure }

enum CheckStatus { pending, answered }

enum AnsweredVia { notificationAction, app }

/// A superseded answer of a check (the newer answer wins, history is kept).
@immutable
class CheckAnswer with ValueEquality {
  const CheckAnswer({
    required this.presentItemIds,
    required this.missingItemIds,
    required this.answeredAt,
    required this.answeredVia,
  });

  factory CheckAnswer.fromJson(Json json) => CheckAnswer(
    presentItemIds: json.strList('presentItemIds'),
    missingItemIds: json.strList('missingItemIds'),
    answeredAt: json.date('answeredAt'),
    answeredVia: enumFromWire(AnsweredVia.values, json['answeredVia']),
  );

  final List<String> presentItemIds;
  final List<String> missingItemIds;
  final DateTime answeredAt;
  final AnsweredVia answeredVia;

  Json toJson() => {
    'presentItemIds': presentItemIds,
    'missingItemIds': missingItemIds,
    'answeredAt': isoUtc(answeredAt),
    'answeredVia': answeredVia.wire,
  };

  @override
  List<Object?> get props => [
    presentItemIds,
    missingItemIds,
    answeredAt,
    answeredVia,
  ];
}

/// Evidence of which items were with the user at a point in time (BR-6):
/// the start fitcheck and departure checks (docs/diagrams/state-check.mmd).
@immutable
class Check with ValueEquality {
  const Check({
    required this.id,
    required this.tripId,
    required this.type,
    required this.status,
    this.lat,
    this.lng,
    this.placeName,
    this.arrivedAt,
    this.departedAt,
    this.stayMinutes,
    this.presentItemIds = const [],
    this.missingItemIds = const [],
    this.answeredAt,
    this.answeredVia,
    this.previousAnswers = const [],
  });

  /// The trip's first evidence: every confirmed item present (BR-3, BR-6).
  factory Check.startFitcheck({
    required String id,
    required String tripId,
    required List<String> itemIds,
    required DateTime at,
  }) => Check(
    id: id,
    tripId: tripId,
    type: CheckType.startFitcheck,
    status: CheckStatus.answered,
    presentItemIds: itemIds,
    answeredAt: at,
    answeredVia: AnsweredVia.app,
  );

  factory Check.fromJson(Json json) => Check(
    id: json.str('id'),
    tripId: json.str('tripId'),
    type: enumFromWire(CheckType.values, json['type']),
    status: enumFromWire(CheckStatus.values, json['status']),
    lat: json.numberOrNull('lat'),
    lng: json.numberOrNull('lng'),
    placeName: json.strOrNull('placeName'),
    arrivedAt: json.dateOrNull('arrivedAt'),
    departedAt: json.dateOrNull('departedAt'),
    stayMinutes: json.intOrNull('stayMinutes'),
    presentItemIds: json.strList('presentItemIds'),
    missingItemIds: json.strList('missingItemIds'),
    answeredAt: json.dateOrNull('answeredAt'),
    answeredVia: json['answeredVia'] == null
        ? null
        : enumFromWire(AnsweredVia.values, json['answeredVia']),
    previousAnswers: [
      for (final a in json['previousAnswers'] as List<Object?>? ?? const [])
        CheckAnswer.fromJson(a! as Json),
    ],
  );

  final String id;
  final String tripId;
  final CheckType type;
  final CheckStatus status;
  final double? lat;
  final double? lng;
  final String? placeName;
  final DateTime? arrivedAt;
  final DateTime? departedAt;
  final int? stayMinutes;
  final List<String> presentItemIds;
  final List<String> missingItemIds;
  final DateTime? answeredAt;
  final AnsweredVia? answeredVia;
  final List<CheckAnswer> previousAnswers;

  /// When this check witnessed the items: the fitcheck's time, or the
  /// departure from the stay (A2 sorts evidence by it).
  DateTime get evidenceTime => switch (type) {
    CheckType.startFitcheck => answeredAt!,
    CheckType.departure => departedAt!,
  };

  Json toJson() => {
    'id': id,
    'tripId': tripId,
    'type': type.wire,
    'status': status.wire,
    'lat': lat,
    'lng': lng,
    'placeName': placeName,
    'arrivedAt': arrivedAt == null ? null : isoUtc(arrivedAt!),
    'departedAt': departedAt == null ? null : isoUtc(departedAt!),
    'stayMinutes': stayMinutes,
    'presentItemIds': presentItemIds,
    'missingItemIds': missingItemIds,
    'answeredAt': answeredAt == null ? null : isoUtc(answeredAt!),
    'answeredVia': answeredVia?.wire,
    'previousAnswers': [for (final a in previousAnswers) a.toJson()],
  };

  @override
  List<Object?> get props => [
    id,
    tripId,
    type,
    status,
    lat,
    lng,
    placeName,
    arrivedAt,
    departedAt,
    stayMinutes,
    presentItemIds,
    missingItemIds,
    answeredAt,
    answeredVia,
    previousAnswers,
  ];
}
