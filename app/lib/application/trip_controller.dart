import 'dart:async';

import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:meta/meta.dart';
import 'package:riverpod/misc.dart' show FutureProviderFamily;
import 'package:riverpod/riverpod.dart';

@immutable
class TripState {
  const TripState({required this.active, required this.history});

  final Trip? active;

  /// Ended trips, newest first.
  final List<Trip> history;
}

/// Trip lifecycle (FR-2.1 to FR-2.3): start, end, list.
class TripController extends AsyncNotifier<TripState> {
  @override
  Future<TripState> build() async {
    final repo = ref.watch(tripRepositoryProvider);
    // Points left from a trip that ended offline go out now, not on the next
    // trip's first flush.
    unawaited(ref.read(trackingControllerProvider.notifier).flush());
    // Local state first; the server copy is merged in when it arrives.
    unawaited(
      repo.refresh().then((result) async {
        if (result.isOk && ref.mounted) state = AsyncData(await _load());
      }),
    );
    return _load();
  }

  Future<TripState> _load() async {
    final trips = await ref.read(tripRepositoryProvider).trips();
    return TripState(
      active: trips.where((t) => t.isActive).firstOrNull,
      history: [
        for (final t in trips)
          if (!t.isActive) t,
      ],
    );
  }

  /// FR-2.1: starts an ACTIVE trip with its confirmed inventory and the
  /// START_FITCHECK check (every item present). BR-2: refused with
  /// TRIP_ALREADY_ACTIVE while another trip is ACTIVE. [id] is the trip id
  /// the fitcheck photos were uploaded under.
  Future<Result<Trip>> startTrip({
    String? id,
    String? title,
    String? fitcheckPhotoKey,
    List<String> itemPhotoKeys = const [],
    List<Item> items = const [],
  }) async {
    final repo = ref.read(tripRepositoryProvider);
    final now = ref.read(clockProvider).now();
    final result = Trip.start(
      id: id ?? ref.read(idGeneratorProvider)(),
      at: now,
      currentActive: await repo.activeTrip(),
      title: title,
      fitcheckPhotoKey: fitcheckPhotoKey,
      itemPhotoKeys: itemPhotoKeys,
    );
    if (result case Ok(:final value)) {
      await repo.saveTrip(value);
      if (items.isNotEmpty) {
        await repo.saveItems(items);
        await repo.saveCheck(
          Check.startFitcheck(
            id: ref.read(idGeneratorProvider)(),
            tripId: value.id,
            itemIds: [for (final item in items) item.id],
            at: now,
          ),
        );
      }
      state = AsyncData(await _load());
    }
    return result;
  }

  /// FR-2.3: stops tracking, flushes the buffer (best effort; points stay
  /// queued if offline), stores the distance and sets ENDED.
  Future<Result<Trip>> endTrip() async {
    final repo = ref.read(tripRepositoryProvider);
    final active = await repo.activeTrip();
    if (active == null) return Err.of(ErrorCode.tripNotActive);
    await ref.read(trackingControllerProvider.notifier).stop();
    ref.read(departureCheckControllerProvider.notifier).detach();
    final path = await ref.read(positionBufferProvider).path(active.id);
    final ended = active
        .end(ref.read(clockProvider).now())
        .copyWith(distanceM: pathLengthM(path));
    await repo.saveTrip(ended);
    state = AsyncData(await _load());
    return Ok(ended);
  }

  /// FR-2.5 (BR-8): deletes an ENDED trip from the phone and the server.
  /// Its local points go first, so no later upload can bring the path back;
  /// then the server path history, the searches shared with friends (F9),
  /// the photos and the records. A failure
  /// stops there and leaves the trip listed for a retry. Last, notifications
  /// of its unanswered checks are taken down (they name the places).
  Future<Result<void>> deleteTrip(String tripId) async {
    final repo = ref.read(tripRepositoryProvider);
    final trip = (await repo.trips()).where((t) => t.id == tripId).firstOrNull;
    if (trip == null) return const Ok(null);
    if (!trip.canDelete) {
      return Err.of(
        ErrorCode.illegalStateTransition,
        'End the trip before deleting it.',
      );
    }
    final pending = [
      for (final c in await repo.checks(tripId))
        if (c.isPending) c.id,
    ];
    await ref.read(positionBufferProvider).deleteTrip(tripId);
    final history = await ref.read(pathStoreProvider).deleteTripData(tripId);
    if (history case Err()) return history;
    final shares = await ref
        .read(socialServiceProvider)
        .deleteTripShares(tripId);
    if (shares case Err()) return shares;
    final photos = ref.read(photoStoreProvider);
    for (final key in [?trip.fitcheckPhotoKey, ...trip.itemPhotoKeys]) {
      final photo = await photos.delete(key);
      if (photo case Err()) return photo;
    }
    final records = await repo.deleteTrip(tripId);
    if (records case Err()) return records;
    for (final checkId in pending) {
      await ref.read(notifierProvider).cancelDepartureCheck(checkId);
    }
    state = AsyncData(await _load());
    return const Ok(null);
  }
}

/// Items of a trip (inventory strip, checklist, Lost Mode).
final FutureProviderFamily<List<Item>, String> tripItemsProvider =
    FutureProvider.autoDispose.family<List<Item>, String>(
      (ref, tripId) => ref.watch(tripRepositoryProvider).items(tripId),
    );

/// Checks of a trip, oldest evidence first (checklist, history).
final FutureProviderFamily<List<Check>, String> tripChecksProvider =
    FutureProvider.autoDispose.family<List<Check>, String>(
      (ref, tripId) => ref.watch(tripRepositoryProvider).checks(tripId),
    );

final tripControllerProvider = AsyncNotifierProvider<TripController, TripState>(
  TripController.new,
);
