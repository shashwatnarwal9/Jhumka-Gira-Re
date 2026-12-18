import 'dart:async';
import 'dart:math' as math;

import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/logger.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/geo_math.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';
import 'package:meta/meta.dart';
import 'package:riverpod/riverpod.dart';

@immutable
class TrackingState {
  const TrackingState({
    this.tripId,
    this.tracking = false,
    this.path = const [],
    this.lastFix,
    this.pendingUploads = 0,
    this.access,
    this.notificationsAllowed,
    this.uploadError,
  });

  final String? tripId;
  final bool tracking;

  /// Accepted fixes of the current trip, drawn on the map as they arrive.
  final List<PathPoint> path;

  /// Last raw fix, including discarded ones (debug overlay).
  final PathPoint? lastFix;
  final int pendingUploads;

  /// Last known location permission state; drives the rationale UI.
  final LocationAccess? access;

  /// False when notifications are refused: the tracking notice is then hidden
  /// from the drawer, so the trip screen says so (NFR-6).
  final bool? notificationsAllowed;
  final AppError? uploadError;

  TrackingState copyWith({
    String? tripId,
    bool? tracking,
    List<PathPoint>? path,
    PathPoint? lastFix,
    int? pendingUploads,
    LocationAccess? access,
    bool? notificationsAllowed,
    AppError? Function()? uploadError,
  }) => TrackingState(
    tripId: tripId ?? this.tripId,
    tracking: tracking ?? this.tracking,
    path: path ?? this.path,
    lastFix: lastFix ?? this.lastFix,
    pendingUploads: pendingUploads ?? this.pendingUploads,
    access: access ?? this.access,
    notificationsAllowed: notificationsAllowed ?? this.notificationsAllowed,
    uploadError: uploadError == null ? this.uploadError : uploadError(),
  );
}

/// Live tracking pipeline (F3): permission → fixes → drop inaccurate (FR-3.3)
/// → draw (NFR-1) → buffer (NFR-5) → upload every 15 s or 20 points
/// (NFR-4), deleting from the pending set only after success, with
/// exponential backoff on failure (FR-3.4).
class TrackingController extends Notifier<TrackingState> {
  static const flushInterval = Duration(seconds: 15);
  static const flushAtPoints = 20;
  static const maxBackoff = Duration(minutes: 5);

  /// Called for every accepted fix (the departure detector hooks in, M4).
  final _fixListeners = <void Function(PathPoint)>[];
  StreamSubscription<PathPoint>? _subscription;
  Timer? _timer;
  DateTime? _retryAt;
  var _failures = 0;
  var _flushing = false;

  @override
  TrackingState build() {
    ref.onDispose(() {
      unawaited(_subscription?.cancel());
      _timer?.cancel();
    });
    return const TrackingState();
  }

  void addFixListener(void Function(PathPoint) listener) =>
      _fixListeners.add(listener);

  void removeFixListener(void Function(PathPoint) listener) =>
      _fixListeners.remove(listener);

  /// Starts tracking [trip] (BR-1: ACTIVE trips only). Without [prompt] a
  /// missing permission is only reported, so the UI can show its rationale
  /// first (FR-3.1); with [prompt] the system dialog is shown.
  Future<Result<void>> start(Trip trip, {bool prompt = false}) async {
    if (!trip.isActive) return Err.of(ErrorCode.tripNotActive);
    if (state.tracking && state.tripId == trip.id) return const Ok(null);
    final source = ref.read(locationSourceProvider);
    var access = await source.check();
    if (prompt && access == LocationAccess.denied) {
      access = await source.request();
    }
    if (access != LocationAccess.granted) {
      state = state.copyWith(tripId: trip.id, tracking: false, access: access);
      return Err.of(switch (access) {
        LocationAccess.permanentlyDenied =>
          ErrorCode.locationPermissionPermanentlyDenied,
        LocationAccess.servicesOff => ErrorCode.locationServicesOff,
        _ => ErrorCode.locationPermissionDenied,
      });
    }
    // Android's order: location first, then notifications, then the service,
    // so its notice can show (Android 13+ hides it without the permission).
    final notificationsAllowed = await ref
        .read(notifierProvider)
        .requestPermission();
    final buffer = ref.read(positionBufferProvider);
    state = TrackingState(
      tripId: trip.id,
      tracking: true,
      access: access,
      notificationsAllowed: notificationsAllowed,
      path: await buffer.path(trip.id),
      pendingUploads: await buffer.pendingCount(),
    );
    _subscription = source.positions().listen(
      (fix) => unawaited(_onFix(fix)),
      onError: (Object e) => Log.error('location.stream', e),
    );
    _timer = Timer.periodic(flushInterval, (_) => unawaited(flush()));
    return const Ok(null);
  }

  Future<void> _onFix(PathPoint fix) async {
    final tripId = state.tripId;
    if (!state.tracking || tripId == null) return;
    if (!isUsableFix(fix)) {
      state = state.copyWith(lastFix: fix);
      return;
    }
    state = state.copyWith(
      lastFix: fix,
      path: [...state.path, fix],
      pendingUploads: state.pendingUploads + 1,
    );
    for (final listener in _fixListeners) {
      listener(fix);
    }
    await ref.read(positionBufferProvider).append(tripId, fix);
    if (state.pendingUploads >= flushAtPoints) await flush();
  }

  /// Uploads pending points, oldest first. Skipped while backing off unless
  /// [force]d (trip end). Accepted and permanently rejected points leave the
  /// pending set; on failure everything stays for the next attempt.
  Future<Result<void>> flush({bool force = false}) async {
    final now = ref.read(clockProvider).now();
    if (!force && _retryAt != null && now.isBefore(_retryAt!)) {
      return Err.of(ErrorCode.networkOffline, 'backing off');
    }
    if (_flushing) return const Ok(null);
    _flushing = true;
    final buffer = ref.read(positionBufferProvider);
    try {
      while (true) {
        final pending = await buffer.pending();
        if (pending.isEmpty) break;
        final tripId = pending.first.tripId;
        final batch = [
          for (final p in pending)
            if (p.tripId == tripId) p,
        ];
        final result = await ref.read(pathStoreProvider).pushPositions(tripId, [
          for (final p in batch) p.point,
        ]);
        if (result case Err(
          :final error,
        ) when error.code == ErrorCode.validationError) {
          // The server refused the request itself (not a transient failure):
          // retrying would block every later upload. The points leave the
          // upload queue but stay in the local path.
          Log.info('push.dropped', {'count': batch.length});
          await buffer.markUploaded([for (final p in batch) p.seq]);
          continue;
        }
        if (result case Err(:final error)) {
          _failures++;
          _retryAt = now.add(_backoff(_failures));
          state = state.copyWith(
            uploadError: () => error,
            pendingUploads: await buffer.pendingCount(),
          );
          return Err(error);
        }
        final rejected = result.valueOrNull!.rejected;
        if (rejected.isNotEmpty) {
          Log.info('push.rejected', {'count': rejected.length});
        }
        await buffer.markUploaded([for (final p in batch) p.seq]);
      }
      _failures = 0;
      _retryAt = null;
      state = state.copyWith(pendingUploads: 0, uploadError: () => null);
      return const Ok(null);
    } finally {
      _flushing = false;
    }
  }

  /// Stops the stream and timer, then flushes what is left (FR-2.3).
  Future<Result<void>> stop() async {
    // No await: delivery stops synchronously, and some cancel() futures never
    // complete outside the root zone.
    unawaited(_subscription?.cancel());
    _subscription = null;
    _timer?.cancel();
    _timer = null;
    state = state.copyWith(tracking: false);
    return flush(force: true);
  }

  static Duration _backoff(int failures) {
    final seconds =
        flushInterval.inSeconds * math.pow(2, math.min(failures - 1, 10));
    return Duration(
      seconds: math.min(seconds.toInt(), maxBackoff.inSeconds),
    );
  }
}

final trackingControllerProvider =
    NotifierProvider<TrackingController, TrackingState>(TrackingController.new);
