import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  Trip active() => Trip.start(
    id: 't1',
    at: t0,
    currentActive: null,
    title: 'Bazaar',
  ).valueOrNull!;

  group('Trip.start', () {
    test('creates an ACTIVE trip with a trimmed title', () {
      final result = Trip.start(
        id: 't1',
        at: t0,
        currentActive: null,
        title: '  Bazaar  ',
      );
      final trip = result.valueOrNull!;
      expect(trip.status, TripStatus.active);
      expect(trip.title, 'Bazaar');
      expect(trip.startedAt, t0);
      expect(trip.endedAt, isNull);
      expect(trip.distanceM, 0);
    });

    test('blank title becomes null', () {
      final trip = Trip.start(
        id: 't1',
        at: t0,
        currentActive: null,
        title: '   ',
      ).valueOrNull!;
      expect(trip.title, isNull);
    });

    test('TC-01 refuses a second start while a trip is ACTIVE', () {
      final result = Trip.start(id: 't2', at: t0, currentActive: active());
      expect(result, isA<Err<Trip>>());
      expect(result.errorOrNull!.code, ErrorCode.tripAlreadyActive);
    });

    test('allows a new start when the previous trip has ENDED', () {
      final ended = active().end(t0.add(const Duration(hours: 1)));
      final result = Trip.start(id: 't2', at: t0, currentActive: ended);
      expect(result.isOk, isTrue);
    });
  });

  group('Trip state machine', () {
    test('end moves ACTIVE to ENDED and stamps endedAt', () {
      final at = t0.add(const Duration(hours: 2));
      final ended = active().end(at);
      expect(ended.status, TripStatus.ended);
      expect(ended.endedAt, at);
      expect(ended.canDelete, isTrue);
    });

    test('an ACTIVE trip cannot be deleted', () {
      expect(active().canDelete, isFalse);
    });

    test('TC-18 ENDED -> ACTIVE throws ILLEGAL_STATE_TRANSITION', () {
      final ended = active().end(t0);
      expect(
        () => ended.transitionTo(TripStatus.active, at: t0),
        throwsA(
          isA<AppError>().having(
            (e) => e.code,
            'code',
            ErrorCode.illegalStateTransition,
          ),
        ),
      );
    });

    test('ending twice throws (ENDED -> ENDED is not a transition)', () {
      final ended = active().end(t0);
      expect(() => ended.end(t0), throwsA(isA<AppError>()));
    });
  });

  group('Trip JSON', () {
    test('round-trips through the wire format', () {
      final trip = active()
          .copyWith(
            distanceM: 1234.5,
            fitcheckPhotoKey: 'fitchecks/id/t1/fitcheck.jpg',
            itemPhotoKeys: ['fitchecks/id/t1/item-1.jpg'],
          )
          .end(t0.add(const Duration(minutes: 90)));
      final json = trip.toJson();
      expect(json['status'], 'ENDED');
      expect(json['startedAt'], '2026-12-18T10:00:00.000Z');
      expect(Trip.fromJson(json), trip);
    });

    test('accepts an integer distance and missing optional fields', () {
      final trip = Trip.fromJson(const {
        'id': 't9',
        'status': 'ACTIVE',
        'startedAt': '2026-12-18T10:00:00.000Z',
        'distanceM': 12,
      });
      expect(trip.distanceM, 12.0);
      expect(trip.itemPhotoKeys, isEmpty);
      expect(trip.title, isNull);
    });

    test('rejects an unknown status', () {
      expect(
        () => Trip.fromJson(const {
          'id': 't9',
          'status': 'PAUSED',
          'startedAt': '2026-12-18T10:00:00.000Z',
        }),
        throwsFormatException,
      );
    });
  });
}
