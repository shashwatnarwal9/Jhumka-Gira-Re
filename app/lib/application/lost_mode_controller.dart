import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:jhumka_gira_re/domain/algorithms/lost_window.dart';
import 'package:jhumka_gira_re/domain/algorithms/place_candidates.dart';
import 'package:jhumka_gira_re/domain/algorithms/place_sampler.dart';
import 'package:jhumka_gira_re/domain/algorithms/stop_detector.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:meta/meta.dart';
import 'package:riverpod/misc.dart';
import 'package:riverpod/riverpod.dart';

typedef LostModeArgs = ({String tripId, String itemId});

@immutable
class LostModeState with ValueEquality {
  const LostModeState({
    required this.trip,
    required this.item,
    required this.lostCase,
    required this.window,
    required this.path,
    required this.segment,
    required this.windowPoints,
    required this.stops,
  });

  final Trip trip;
  final Item item;
  final LostCase lostCase;
  final LostWindow window;

  /// The whole trip path (grey on the map).
  final List<PathPoint> path;

  /// The window's part of [path] (highlighted, FR-6.2).
  final List<PathPoint> segment;

  /// The points recorded inside the window (A3, A5, place candidates).
  final List<PathPoint> windowPoints;

  /// A3 stops inside the window.
  final List<Stop> stops;

  /// NO_PATH_IN_WINDOW: neither this phone nor the server has the path; the
  /// window times still apply (UC-06 2a).
  bool get noPath => path.isEmpty;

  LostModeState _with({Item? item, LostCase? lostCase}) => LostModeState(
    trip: trip,
    item: item ?? this.item,
    lostCase: lostCase ?? this.lostCase,
    window: window,
    path: path,
    segment: segment,
    windowPoints: windowPoints,
    stops: stops,
  );

  @override
  List<Object?> get props => [trip, item, lostCase, window, path, stops];
}

/// UC-06 / UC-09: Lost Mode for one item. Opening computes the window (A2),
/// saves the item's one open LostCase and sets the item LOST; reopening
/// (e.g. after a pending check was answered) recomputes the window.
final AsyncNotifierProviderFamily<
  LostModeController,
  LostModeState,
  LostModeArgs
>
lostModeControllerProvider = AsyncNotifierProvider.autoDispose
    .family<LostModeController, LostModeState, LostModeArgs>(
      LostModeController.new,
      retry: _noRetry, // refusals are final; a retry would only repeat them
    );

Duration? _noRetry(int _, Object _) => null;

/// UC-06 step 6, UC-07: places along the lost window (A5 samples, then
/// `findPlacesAlong`), ordered by time spent nearby until A4 (FR-8.1), saved
/// as the LostCase's candidate snapshot. Runs again when the window changes,
/// not when the case is resolved; a resolved case shows its snapshot without
/// searching. Errors (PLACES_UNAVAILABLE, NETWORK_OFFLINE, RATE_LIMITED) are
/// not retried automatically (each try is up to 10 searches): Retry
/// invalidates the provider (UC-06 6a).
final FutureProviderFamily<List<PlaceCandidate>, LostModeArgs>
lostPlacesProvider = FutureProvider.autoDispose
    .family<List<PlaceCandidate>, LostModeArgs>((ref, args) async {
      await ref.watch(
        lostModeControllerProvider(args).selectAsync((s) => s.window),
      );
      final lost = await ref.read(lostModeControllerProvider(args).future);
      if (!lost.lostCase.isOpen) {
        return [
          for (final json in lost.lostCase.candidates)
            PlaceCandidate.fromJson(json),
        ];
      }
      final found = await ref
          .read(placeSearchProvider)
          .findPlacesAlong(
            tripId: args.tripId,
            samplePoints: placeSamples(
              lost.windowPoints,
              stops: [for (final s in lost.stops) s.centre],
            ),
          );
      final places = switch (found) {
        Ok(:final value) => value,
        Err(:final error) => throw error,
      };
      final candidates = candidatesAlong(
        places,
        lost.windowPoints,
        stops: lost.stops,
        end: lost.window.end,
      );
      final repo = ref.read(tripRepositoryProvider);
      final latest = (await repo.lostCases(
        args.tripId,
      )).where((c) => c.id == lost.lostCase.id).firstOrNull;
      if (latest != null) {
        await repo.saveLostCase(
          latest.withCandidates([for (final c in candidates) c.toJson()]),
        );
      }
      return candidates;
    }, retry: _noRetry);

class LostModeController extends AsyncNotifier<LostModeState> {
  LostModeController(this.args);

  final LostModeArgs args;

  @override
  Future<LostModeState> build() async {
    final repo = ref.read(tripRepositoryProvider);
    final trip = (await repo.trips())
        .where((t) => t.id == args.tripId)
        .firstOrNull;
    var item = (await repo.items(
      args.tripId,
    )).where((i) => i.id == args.itemId).firstOrNull;
    if (trip == null || item == null) {
      throw const AppError(ErrorCode.validationError, 'Not in this trip.');
    }
    final now = ref.read(clockProvider).now();
    final window = lostWindow(
      itemId: item.id,
      trip: trip,
      checks: await repo.checks(trip.id),
      now: now,
    );
    if (window == null) {
      throw const AppError(
        ErrorCode.validationError,
        'This item was never confirmed with you on this trip.',
      );
    }
    var lostCase = (await repo.lostCases(
      trip.id,
    )).where((c) => c.itemId == item!.id).lastOrNull;
    if (lostCase == null) {
      lostCase = LostCase.open(
        id: ref.read(idGeneratorProvider)(),
        tripId: trip.id,
        itemId: item.id,
        windowStart: window.start,
        windowEnd: window.end,
        lastPresentCheckId: window.lastPresent.id,
        firstMissingCheckId: window.firstMissing?.id,
        at: now,
      );
      await repo.saveLostCase(lostCase);
      if (item.isTracked) {
        item = item.transitionTo(ItemStatus.lost);
        await repo.saveItems([item]);
        ref.invalidate(tripItemsProvider(trip.id));
      }
    } else if (lostCase.isOpen &&
        (lostCase.lastPresentCheckId != window.lastPresent.id ||
            lostCase.firstMissingCheckId != window.firstMissing?.id)) {
      lostCase = lostCase.withWindow(
        windowStart: window.start,
        windowEnd: window.end,
        lastPresentCheckId: window.lastPresent.id,
        firstMissingCheckId: window.firstMissing?.id,
      );
      await repo.saveLostCase(lostCase);
    }

    // The local path has the points not uploaded yet; the server copy
    // covers a reinstall.
    var path = await ref.read(positionBufferProvider).path(trip.id);
    if (path.isEmpty) {
      path =
          (await ref.read(pathStoreProvider).tripPath(trip.id)).valueOrNull ??
          const [];
    }
    final windowPoints = [
      for (final p in path)
        if (!p.t.isBefore(window.start) && !p.t.isAfter(window.end)) p,
    ];
    return LostModeState(
      trip: trip,
      item: item,
      lostCase: lostCase,
      window: window,
      path: path,
      segment: pathInWindow(path, window),
      windowPoints: windowPoints,
      stops: detectStops(windowPoints, end: window.end),
    );
  }

  /// UC-09 / FR-6.3: FOUND (the item becomes FOUND) or NOT_FOUND (it stays
  /// LOST), once.
  Future<Result<void>> resolve(LostOutcome outcome) async {
    final current = state.value;
    if (current == null) return Err.of(ErrorCode.illegalStateTransition);
    final repo = ref.read(tripRepositoryProvider);
    // Re-read: the places snapshot may have been saved since build.
    final latest =
        (await repo.lostCases(
          args.tripId,
        )).where((c) => c.id == current.lostCase.id).firstOrNull ??
        current.lostCase;
    final LostCase resolved;
    try {
      resolved = latest.resolve(outcome, ref.read(clockProvider).now());
    } on AppError catch (e) {
      return Err(e);
    }
    await repo.saveLostCase(resolved);
    var item = current.item;
    if (outcome == LostOutcome.found && item.status == ItemStatus.lost) {
      item = item.transitionTo(ItemStatus.found);
      await repo.saveItems([item]);
      ref.invalidate(tripItemsProvider(item.tripId));
    }
    state = AsyncData(current._with(item: item, lostCase: resolved));
    return const Ok(null);
  }
}
