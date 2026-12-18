import 'dart:convert';

import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:meta/meta.dart';

enum LostOutcome { found, notFound }

/// FR-6.3: a search for one lost item, with its window (A2) and, from M6,
/// a snapshot of the candidate places. Resolved once, FOUND or NOT_FOUND.
@immutable
class LostCase with ValueEquality {
  const LostCase({
    required this.id,
    required this.tripId,
    required this.itemId,
    required this.windowStart,
    required this.windowEnd,
    required this.lastPresentCheckId,
    required this.openedAt,
    this.firstMissingCheckId,
    this.candidates = const [],
    this.resolvedAt,
    this.outcome,
  });

  factory LostCase.open({
    required String id,
    required String tripId,
    required String itemId,
    required DateTime windowStart,
    required DateTime windowEnd,
    required String lastPresentCheckId,
    required DateTime at,
    String? firstMissingCheckId,
  }) => LostCase(
    id: id,
    tripId: tripId,
    itemId: itemId,
    windowStart: windowStart,
    windowEnd: windowEnd,
    lastPresentCheckId: lastPresentCheckId,
    firstMissingCheckId: firstMissingCheckId,
    openedAt: at,
  );

  factory LostCase.fromJson(Json json) {
    // AWSJSON may come back as a string.
    final raw = json['candidates'];
    final candidates = raw is String ? jsonDecode(raw) : raw;
    return LostCase(
      id: json.str('id'),
      tripId: json.str('tripId'),
      itemId: json.str('itemId'),
      windowStart: json.date('windowStart'),
      windowEnd: json.date('windowEnd'),
      lastPresentCheckId: json.str('lastPresentCheckId'),
      firstMissingCheckId: json.strOrNull('firstMissingCheckId'),
      candidates: [
        for (final c in candidates as List<Object?>? ?? const []) (c! as Json),
      ],
      openedAt: json.date('openedAt'),
      resolvedAt: json.dateOrNull('resolvedAt'),
      outcome: json['outcome'] == null
          ? null
          : enumFromWire(LostOutcome.values, json['outcome']),
    );
  }

  final String id;
  final String tripId;
  final String itemId;
  final DateTime windowStart;
  final DateTime windowEnd;
  final String lastPresentCheckId;
  final String? firstMissingCheckId;
  final List<Json> candidates;
  final DateTime openedAt;
  final DateTime? resolvedAt;
  final LostOutcome? outcome;

  bool get isOpen => outcome == null;

  /// FR-6.3: FOUND or NOT_FOUND, once.
  LostCase resolve(LostOutcome result, DateTime at) {
    if (!isOpen) {
      throw AppError(
        ErrorCode.illegalStateTransition,
        'LostCase already ${outcome!.wire}',
      );
    }
    return _copy(resolvedAt: at, outcome: result);
  }

  /// The window recomputed (e.g. after a pending check was answered).
  LostCase withWindow({
    required DateTime windowStart,
    required DateTime windowEnd,
    required String lastPresentCheckId,
    required String? firstMissingCheckId,
  }) => LostCase(
    id: id,
    tripId: tripId,
    itemId: itemId,
    windowStart: windowStart,
    windowEnd: windowEnd,
    lastPresentCheckId: lastPresentCheckId,
    firstMissingCheckId: firstMissingCheckId,
    candidates: candidates,
    openedAt: openedAt,
    resolvedAt: resolvedAt,
    outcome: outcome,
  );

  LostCase withCandidates(List<Json> snapshot) => _copy(candidates: snapshot);

  LostCase _copy({
    List<Json>? candidates,
    DateTime? resolvedAt,
    LostOutcome? outcome,
  }) => LostCase(
    id: id,
    tripId: tripId,
    itemId: itemId,
    windowStart: windowStart,
    windowEnd: windowEnd,
    lastPresentCheckId: lastPresentCheckId,
    firstMissingCheckId: firstMissingCheckId,
    candidates: candidates ?? this.candidates,
    openedAt: openedAt,
    resolvedAt: resolvedAt ?? this.resolvedAt,
    outcome: outcome ?? this.outcome,
  );

  Json toJson() => {
    'id': id,
    'tripId': tripId,
    'itemId': itemId,
    'windowStart': isoUtc(windowStart),
    'windowEnd': isoUtc(windowEnd),
    'lastPresentCheckId': lastPresentCheckId,
    'firstMissingCheckId': firstMissingCheckId,
    'candidates': candidates,
    'openedAt': isoUtc(openedAt),
    'resolvedAt': resolvedAt == null ? null : isoUtc(resolvedAt!),
    'outcome': outcome?.wire,
  };

  @override
  List<Object?> get props => [
    id,
    tripId,
    itemId,
    windowStart,
    windowEnd,
    lastPresentCheckId,
    firstMissingCheckId,
    candidates,
    openedAt,
    resolvedAt,
    outcome,
  ];
}
