import 'dart:async';

import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/logger.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/departure_detector.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/path_point.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:meta/meta.dart';
import 'package:riverpod/riverpod.dart';

@immutable
class DepartureState {
  const DepartureState({this.tripId, this.checks = const [], this.stay});

  final String? tripId;

  /// The trip's checks, oldest evidence first (the start fitcheck first).
  final List<Check> checks;

  /// Where the user is staying now (A6), for "here for N min".
  final StayStatus? stay;

  List<Check> get departures => [
    for (final c in checks)
      if (c.type == CheckType.departure) c,
  ];

  /// FR-5.5: unanswered checks, answerable from the trip screen.
  List<Check> get pending => [
    for (final c in checks)
      if (c.isPending) c,
  ];

  DepartureState copyWith({
    List<Check>? checks,
    StayStatus? Function()? stay,
  }) => DepartureState(
    tripId: tripId,
    checks: checks ?? this.checks,
    stay: stay == null ? this.stay : stay(),
  );
}

/// F5 departure checks: A6 on every accepted fix, a PENDING check per stay
/// the user left (BR-9), one notification (FR-5.2), answers from the app
/// (FR-5.4) or the "All good" action (FR-5.3).
class DepartureCheckController extends Notifier<DepartureState> {
  static const inboxInterval = Duration(seconds: 10);
  static const namingRadiusM = 50;

  /// FR-5.2 allows 60 s from leaving to the notification: naming the place
  /// must not hold it back on a slow network.
  @visibleForTesting
  static Duration namingTimeout = const Duration(seconds: 8);

  DepartureDetector? _detector;
  String? _tripId;
  final _queue = <PathPoint>[];
  var _replaying = false;
  TrackingController? _registeredWith;
  Timer? _inboxTimer;
  Future<void> _work = Future.value();

  @override
  DepartureState build() {
    // Riverpod 3 re-runs build() on the same object after invalidation (sign
    // out), so everything is reset here, including the registration.
    ref.onDispose(() {
      _registeredWith?.removeFixListener(_onFix);
      _registeredWith = null;
      _inboxTimer?.cancel();
      _inboxTimer = null;
      _tripId = null;
      _detector = null;
    });
    return const DepartureState();
  }

  /// Starts detection for [trip] (idempotent). The detector is rebuilt from
  /// the trip's recorded path, so an app restart mid-stay loses nothing;
  /// stays that already have a check are not raised again.
  Future<void> attach(Trip trip) async {
    if (_tripId == trip.id) return;
    _tripId = trip.id;
    _replaying = true;
    // The tracking controller is recreated on sign-out: listen to the live one.
    final tracking = ref.read(trackingControllerProvider.notifier);
    if (!identical(tracking, _registeredWith)) {
      _registeredWith?.removeFixListener(_onFix);
      tracking.addFixListener(_onFix);
      _registeredWith = tracking;
    }
    _inboxTimer ??= Timer.periodic(
      inboxInterval,
      (_) => unawaited(applyQuickAnswers()),
    );
    state = DepartureState(tripId: trip.id);
    try {
      await _serial(() => _restore(trip));
    } on Object catch (e, s) {
      // Never leave detection wedged (fixes queued forever): a later attach
      // retries from the recorded path.
      Log.error('departure.attach', e, s);
      _tripId = null;
      _replaying = false;
      _queue.clear();
      state = const DepartureState();
      return;
    }
    await applyQuickAnswers();
  }

  Future<void> _restore(Trip trip) async {
    final settings = await ref.read(settingsStoreProvider).load();
    final detector = DepartureDetector(
      dwell: settings.dwell,
      leaveDistanceM: settings.leaveDistanceM.toDouble(),
    );
    final repo = ref.read(tripRepositoryProvider);
    final recorded = {
      for (final c in await repo.checks(trip.id))
        if (c.type == CheckType.departure) c.departedAt,
    };
    final path = await ref.read(positionBufferProvider).path(trip.id);
    for (final fix in path) {
      final event = detector.onFix(fix);
      if (event != null && !recorded.contains(event.departedAt)) {
        await _raise(trip.id, event, notify: false);
      }
    }
    _detector = detector;
    final last = path.isEmpty ? null : path.last.t;
    final queued = [
      for (final f in _queue)
        if (last == null || f.t.isAfter(last)) f,
    ];
    _queue.clear();
    _replaying = false;
    for (final fix in queued) {
      await _handle(fix);
    }
    await _refresh();
  }

  /// Stops detection (trip ended).
  void detach() {
    _tripId = null;
    _detector = null;
    _queue.clear();
    _inboxTimer?.cancel();
    _inboxTimer = null;
    state = const DepartureState();
  }

  void _onFix(PathPoint fix) {
    if (_tripId == null) return;
    if (_replaying) {
      _queue.add(fix);
      return;
    }
    unawaited(_serial(() => _handle(fix)));
  }

  Future<void> _handle(PathPoint fix) async {
    final detector = _detector;
    final tripId = _tripId;
    if (detector == null || tripId == null) return;
    final event = detector.onFix(fix);
    if (event != null) {
      await _raise(tripId, event, notify: true);
      await _refresh();
    }
    state = state.copyWith(stay: () => detector.currentStay);
  }

  /// A6 step 4 and 6: saves the PENDING check first (it exists even if
  /// naming or notifying fails), names it, then notifies if allowed.
  Future<void> _raise(
    String tripId,
    DepartureEvent event, {
    required bool notify,
  }) async {
    final repo = ref.read(tripRepositoryProvider);
    var check = Check.departure(
      id: ref.read(idGeneratorProvider)(),
      tripId: tripId,
      lat: event.centre.lat,
      lng: event.centre.lng,
      arrivedAt: event.arrivedAt,
      departedAt: event.departedAt,
    );
    await repo.saveCheck(check);
    final places = await ref
        .read(placeSearchProvider)
        .findPlacesAlong(
          tripId: tripId,
          samplePoints: [event.centre],
          radiusM: namingRadiusM,
        )
        .timeout(
          namingTimeout,
          onTimeout: () => Err.of(ErrorCode.placesUnavailable, 'timeout'),
        );
    final place = nearestPlace(places.valueOrNull ?? const [], event.centre);
    check = check.copyWith(
      placeName: stayPlaceName(
        [?place],
        event.centre,
        event.stayMinutes,
      ),
    );
    await repo.saveCheck(check);
    final allowed =
        ref.read(trackingControllerProvider).notificationsAllowed ?? false;
    Log.info('departure.raised', {
      'minutes': event.stayMinutes,
      'named': place != null,
      'notified': notify && allowed,
    });
    if (notify && allowed) {
      await ref
          .read(notifierProvider)
          .showDepartureCheck(
            tripId: tripId,
            checkId: check.id,
            body: departureMessage(place?.title, event.stayMinutes),
          );
    }
  }

  /// FR-5.4: answers a check from the checklist. Items are WITH_ME unless
  /// listed in [missingItemIds]; returns the items that just became MISSING
  /// (FR-5.6 offers Lost Mode for them). Answering again corrects the answer.
  /// [includeItemIds] adds LOST items to the answer (UC-06 2b: answering an
  /// older check from Lost Mode narrows their window); their status stays.
  Future<Result<List<Item>>> answer({
    required String tripId,
    required String checkId,
    required Set<String> missingItemIds,
    Set<String> includeItemIds = const {},
    AnsweredVia via = AnsweredVia.app,
    DateTime? at,
  }) => _serial(
    () => _answer(tripId, checkId, missingItemIds, includeItemIds, via, at),
  );

  Future<Result<List<Item>>> _answer(
    String tripId,
    String checkId,
    Set<String> missingItemIds,
    Set<String> includeItemIds,
    AnsweredVia via,
    DateTime? at,
  ) async {
    final repo = ref.read(tripRepositoryProvider);
    final check = (await repo.checks(
      tripId,
    )).where((c) => c.id == checkId).firstOrNull;
    if (check == null) return Err.of(ErrorCode.validationError, 'no check');
    if (check.type == CheckType.startFitcheck) {
      return Err.of(ErrorCode.illegalStateTransition, 'start fitcheck');
    }
    final tracked = [
      for (final i in await repo.items(tripId))
        if (i.isTracked || includeItemIds.contains(i.id)) i,
    ];
    final answered = check.answer(
      presentItemIds: [
        for (final i in tracked)
          if (!missingItemIds.contains(i.id)) i.id,
      ],
      missingItemIds: [
        for (final i in tracked)
          if (missingItemIds.contains(i.id)) i.id,
      ],
      at: at ?? ref.read(clockProvider).now(),
      via: via,
    );
    await repo.saveCheck(answered);
    final changed = <Item>[];
    final newlyMissing = <Item>[];
    for (final item in tracked) {
      final missing = missingItemIds.contains(item.id);
      if (missing && item.status == ItemStatus.withMe) {
        final updated = item.transitionTo(ItemStatus.missing);
        changed.add(updated);
        newlyMissing.add(updated);
      } else if (!missing && item.status == ItemStatus.missing) {
        changed.add(item.transitionTo(ItemStatus.withMe)); // corrected
      }
    }
    if (changed.isNotEmpty) await repo.saveItems(changed);
    await ref.read(notifierProvider).cancelDepartureCheck(checkId);
    if (tripId == _tripId) await _refresh();
    return Ok(newlyMissing);
  }

  /// FR-5.3: applies "All good" taps recorded by the background isolate:
  /// every WITH_ME item present; items already MISSING stay missing (only
  /// the checklist corrects them). Answered checks are left alone.
  Future<void> applyQuickAnswers() => _serial(() async {
    final notifier = ref.read(notifierProvider);
    final answers = await notifier.pendingQuickAnswers();
    if (answers.isEmpty) return;
    final repo = ref.read(tripRepositoryProvider);
    for (final a in answers) {
      final check = (await repo.checks(
        a.tripId,
      )).where((c) => c.id == a.checkId).firstOrNull;
      if (check == null || !check.isPending) continue;
      final stillMissing = {
        for (final i in await repo.items(a.tripId))
          if (i.status == ItemStatus.missing) i.id,
      };
      await _answer(
        a.tripId,
        a.checkId,
        stillMissing,
        const {},
        AnsweredVia.notificationAction,
        a.at,
      );
    }
    await notifier.removeQuickAnswers([for (final a in answers) a.id]);
    await _refresh();
  });

  Future<void> _refresh() async {
    final tripId = _tripId;
    if (tripId == null) return;
    final checks = await ref.read(tripRepositoryProvider).checks(tripId);
    if (ref.mounted && _tripId == tripId) {
      state = state.copyWith(checks: checks);
    }
  }

  /// Completes when queued work (fixes, answers) is done.
  @visibleForTesting
  Future<void> get settled => _work;

  /// Runs DB work one task at a time (fixes, answers, quick answers).
  Future<T> _serial<T>(Future<T> Function() task) {
    final next = _work.then((_) => task());
    _work = next.then<void>(
      (_) {},
      onError: (Object e, StackTrace s) {
        Log.error('departure.task', e, s);
      },
    );
    return next;
  }
}

final departureCheckControllerProvider =
    NotifierProvider<DepartureCheckController, DepartureState>(
      DepartureCheckController.new,
    );
