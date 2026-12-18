import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  final trip = Trip.start(
    id: 'trip-1',
    at: t0,
    currentActive: null,
  ).valueOrNull!;
  late FakeClock clock;
  late FakeLocationSource source;
  late MemoryPositionBuffer buffer;
  late FakePathStore store;
  late FakeNotifier notifier;

  setUp(() {
    notifier = FakeNotifier();
    clock = FakeClock(t0);
    source = FakeLocationSource();
    buffer = MemoryPositionBuffer();
    store = FakePathStore();
  });

  TrackingController controller() => testContainer(
    clock: clock,
    location: source,
    buffer: buffer,
    pathStore: store,
    notifier: notifier,
  ).read(trackingControllerProvider.notifier);

  Future<void> emitWalk(int from, int to, {double accuracy = 8}) async {
    for (var i = from; i < to; i++) {
      source.emit(walkFix(t0, i, accuracy: accuracy));
      await pumpEventQueue();
    }
  }

  group('permissions (FR-3.1)', () {
    test(
      'TC-02 denied: no tracking, no prompt, state asks for rationale',
      () async {
        source.access = LocationAccess.denied;
        final c = controller();
        final result = await c.start(trip);
        expect(result.errorOrNull?.code, ErrorCode.locationPermissionDenied);
        expect(c.state.tracking, isFalse);
        expect(c.state.access, LocationAccess.denied);
        expect(source.listening, isFalse);
        expect(source.requests, 0);
      },
    );

    test('TC-02 prompting and still denied keeps tracking off', () async {
      source
        ..access = LocationAccess.denied
        ..afterRequest = LocationAccess.denied;
      final c = controller();
      final result = await c.start(trip, prompt: true);
      expect(result.errorOrNull?.code, ErrorCode.locationPermissionDenied);
      expect(source.requests, 1);
      expect(source.listening, isFalse);
    });

    test('permanently denied returns the settings error code', () async {
      source.access = LocationAccess.permanentlyDenied;
      final result = await controller().start(trip, prompt: true);
      expect(
        result.errorOrNull?.code,
        ErrorCode.locationPermissionPermanentlyDenied,
      );
      expect(source.requests, 0, reason: 'the system will not prompt again');
    });

    test('location services off is reported', () async {
      source.access = LocationAccess.servicesOff;
      final result = await controller().start(trip);
      expect(result.errorOrNull?.code, ErrorCode.locationServicesOff);
    });

    test('granted after the prompt starts the stream', () async {
      source.access = LocationAccess.denied;
      final c = controller();
      expect((await c.start(trip, prompt: true)).isOk, isTrue);
      expect(c.state.tracking, isTrue);
      expect(source.listening, isTrue);
    });

    test(
      'NFR-6 asks for notifications after location, before tracking',
      () async {
        final c = controller();
        await c.start(trip);
        expect(notifier.permissionRequests, 1);
        expect(c.state.notificationsAllowed, isTrue);
      },
    );

    test('does not ask for notifications while location is refused', () async {
      source.access = LocationAccess.denied;
      await controller().start(trip);
      expect(notifier.permissionRequests, 0);
    });

    test('notifications refused: tracking still starts and says so', () async {
      notifier.allowed = false;
      final c = controller();
      expect((await c.start(trip)).isOk, isTrue);
      expect(c.state.tracking, isTrue);
      expect(c.state.notificationsAllowed, isFalse);
    });

    test('BR-1 refuses to track an ENDED trip', () async {
      final result = await controller().start(trip.end(t0));
      expect(result.errorOrNull?.code, ErrorCode.tripNotActive);
      expect(source.listening, isFalse);
    });
  });

  group('fix pipeline', () {
    test('TC-03 an 80 m fix is discarded: not drawn, not buffered', () async {
      final c = controller();
      await c.start(trip);
      await emitWalk(0, 1, accuracy: 80);
      expect(c.state.path, isEmpty);
      expect(c.state.lastFix?.accuracy, 80);
      expect(await buffer.pendingCount(), 0);
    });

    test(
      'NFR-1 an accepted fix is drawn before any upload, even offline',
      () async {
        store.offline = true;
        final c = controller();
        await c.start(trip);
        await emitWalk(0, 1);
        expect(c.state.path, hasLength(1));
        expect(store.received, isEmpty);
        expect(await buffer.pendingCount(), 1);
      },
    );

    test(
      'accepted fixes reach registered fix listeners (departure hook)',
      () async {
        final c = controller();
        final seen = <DateTime>[];
        c.addFixListener((f) => seen.add(f.t));
        await c.start(trip);
        await emitWalk(0, 2);
        await emitWalk(2, 3, accuracy: 80);
        expect(seen, hasLength(2));
      },
    );

    test('resumes with the points already recorded for the trip', () async {
      await buffer.append('trip-1', walkFix(t0, 0));
      await buffer.append('trip-1', walkFix(t0, 1));
      final c = controller();
      await c.start(trip);
      expect(c.state.path, hasLength(2));
    });
  });

  group('batching and offline (FR-3.4, NFR-4, NFR-5)', () {
    test('uploads in one batch when 20 points are pending', () async {
      final c = controller();
      await c.start(trip);
      await emitWalk(0, 19);
      expect(store.calls, 0);
      await emitWalk(19, 20);
      expect(store.calls, 1);
      expect(store.received, hasLength(20));
      expect(c.state.pendingUploads, 0);
    });

    test('TC-04 offline for 40 points, reconnect: all uploaded once', () async {
      store.offline = true;
      final c = controller();
      await c.start(trip);
      await emitWalk(0, 40);
      expect(store.calls, 1, reason: 'no retries while backing off');
      expect(await buffer.pendingCount(), 40);

      store.offline = false;
      clock.advance(const Duration(seconds: 16));
      expect((await c.flush()).isOk, isTrue);
      expect(store.received, hasLength(40));
      expect(store.received.map((p) => p.t).toSet(), hasLength(40));
      expect(await buffer.pendingCount(), 0);
      expect(c.state.uploadError, isNull);
    });

    test('backs off exponentially after failures (15 s, then 30 s)', () async {
      store.offline = true;
      final c = controller();
      await c.start(trip);
      await emitWalk(0, 20); // attempt 1 fails at t0
      clock.advance(const Duration(seconds: 10));
      await c.flush();
      expect(store.calls, 1);
      clock.advance(const Duration(seconds: 6)); // t0 + 16 s
      await c.flush();
      expect(store.calls, 2);
      clock.advance(const Duration(seconds: 20)); // < 30 s after attempt 2
      await c.flush();
      expect(store.calls, 2);
      clock.advance(const Duration(seconds: 11));
      await c.flush();
      expect(store.calls, 3);
    });

    test(
      'permanently rejected points leave the queue (no endless retry)',
      () async {
        store.rejectNext = const [(index: 0, code: 'VALIDATION_ERROR')];
        final c = controller();
        await c.start(trip);
        await emitWalk(0, 20);
        expect(await buffer.pendingCount(), 0);
        await c.flush();
        expect(store.calls, 1);
      },
    );

    test('stop cancels the stream and force-flushes despite backoff', () async {
      store.offline = true;
      final c = controller();
      await c.start(trip);
      await emitWalk(0, 20);
      store.offline = false;
      final result = await c.stop();
      expect(result.isOk, isTrue);
      expect(c.state.tracking, isFalse);
      expect(source.listening, isFalse);
      expect(store.received, hasLength(20));
    });

    test(
      'TC-32 a whole-call VALIDATION_ERROR drops the batch, not blocking',
      () async {
        store.failNext = ErrorCode.validationError;
        final c = controller();
        await c.start(trip);
        await emitWalk(0, 20);
        expect(await buffer.pendingCount(), 0, reason: 'not retried forever');
        expect(
          await buffer.path('trip-1'),
          hasLength(20),
          reason: 'kept locally',
        );
        await emitWalk(20, 40);
        expect(store.received, hasLength(20), reason: 'later uploads continue');
      },
    );
  });
}
