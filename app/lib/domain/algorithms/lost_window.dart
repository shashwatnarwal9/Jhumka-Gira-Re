import 'dart:math' as math;

import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:meta/meta.dart';

/// A2: when an item was lost.
@immutable
class LostWindow with ValueEquality {
  const LostWindow({
    required this.start,
    required this.end,
    required this.lastPresent,
    this.firstMissing,
    this.endsNow = false,
    this.pendingInside = const [],
  });

  final DateTime start;
  final DateTime end;

  /// The last evidence with the item present (the start fitcheck or an
  /// answered departure check).
  final Check lastPresent;

  /// The first later evidence with the item missing, if any.
  final Check? firstMissing;

  /// No missing mark and the trip is still ACTIVE: the window ends now.
  final bool endsNow;

  /// Unanswered departure checks inside the window: answering them could
  /// narrow it (UC-06 2b).
  final List<Check> pendingInside;

  Duration get duration => end.difference(start);

  @override
  List<Object?> get props => [
    start,
    end,
    lastPresent,
    firstMissing,
    endsNow,
    pendingInside,
  ];
}

/// A2 (BR-6): evidence = the start fitcheck plus every ANSWERED departure
/// check, by evidence time. L = the last evidence with the item present;
/// M = the first later one with it missing. Window = [L, M], or [L, trip end
/// or now]. PENDING checks are not evidence. Null when the item was never
/// confirmed present.
LostWindow? lostWindow({
  required String itemId,
  required Trip trip,
  required List<Check> checks,
  required DateTime now,
}) {
  final evidence = [
    for (final c in checks)
      if (c.type == CheckType.startFitcheck ||
          (c.type == CheckType.departure &&
              c.status == CheckStatus.answered &&
              c.departedAt != null))
        c,
  ]..sort((a, b) => a.evidenceTime.compareTo(b.evidenceTime));
  final last = evidence.lastIndexWhere(
    (c) => c.presentItemIds.contains(itemId),
  );
  if (last < 0) return null;
  final lastPresent = evidence[last];
  final firstMissing = evidence
      .skip(last + 1)
      .where((c) => c.missingItemIds.contains(itemId))
      .firstOrNull;
  final start = lastPresent.evidenceTime;
  final end = firstMissing?.evidenceTime ?? trip.endedAt ?? now;
  return LostWindow(
    start: start,
    end: end,
    lastPresent: lastPresent,
    firstMissing: firstMissing,
    endsNow: firstMissing == null && trip.endedAt == null,
    pendingInside: [
      for (final c in checks)
        if (c.type == CheckType.departure &&
            c.isPending &&
            c.departedAt != null &&
            c.departedAt!.isAfter(start) &&
            c.departedAt!.isBefore(end))
          c,
    ]..sort((a, b) => a.departedAt!.compareTo(b.departedAt!)),
  );
}

/// The window's part of a time-ordered [path], with one point on each side
/// so the highlighted segment joins the rest of the path.
List<PathPoint> pathInWindow(List<PathPoint> path, LostWindow window) {
  if (path.isEmpty) return const [];
  final first = path.indexWhere((p) => !p.t.isBefore(window.start));
  final from = first < 0 ? path.length - 1 : math.max(first - 1, 0);
  final after = path.indexWhere((p) => p.t.isAfter(window.end));
  final to = after < 0 ? path.length - 1 : after;
  return path.sublist(from, math.max(from, to) + 1);
}
