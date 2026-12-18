import 'dart:async';

import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:meta/meta.dart';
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

  /// BR-2: refused with TRIP_ALREADY_ACTIVE while another trip is ACTIVE.
  Future<Result<Trip>> startTrip({
    String? title,
    String? fitcheckPhotoKey,
    List<String> itemPhotoKeys = const [],
  }) async {
    final repo = ref.read(tripRepositoryProvider);
    final result = Trip.start(
      id: ref.read(idGeneratorProvider)(),
      at: ref.read(clockProvider).now(),
      currentActive: await repo.activeTrip(),
      title: title,
      fitcheckPhotoKey: fitcheckPhotoKey,
      itemPhotoKeys: itemPhotoKeys,
    );
    if (result case Ok(:final value)) {
      await repo.saveTrip(value);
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
    final path = await ref.read(positionBufferProvider).path(active.id);
    final ended = active
        .end(ref.read(clockProvider).now())
        .copyWith(distanceM: pathLengthM(path));
    await repo.saveTrip(ended);
    state = AsyncData(await _load());
    return Ok(ended);
  }
}

final tripControllerProvider = AsyncNotifierProvider<TripController, TripState>(
  TripController.new,
);
