import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);

  test('the START_FITCHECK check is ANSWERED with every item present', () {
    final check = Check.startFitcheck(
      id: 'c0',
      tripId: 't1',
      itemIds: const ['i1', 'i2'],
      at: t0,
    );
    expect(check.type, CheckType.startFitcheck);
    expect(check.status, CheckStatus.answered);
    expect(check.presentItemIds, ['i1', 'i2']);
    expect(check.missingItemIds, isEmpty);
    expect(check.answeredAt, t0);
    expect(check.answeredVia, AnsweredVia.app);
    expect(check.evidenceTime, t0);
  });

  test('round-trips through the GraphQL wire format', () {
    final check = Check.startFitcheck(
      id: 'c0',
      tripId: 't1',
      itemIds: const ['i1'],
      at: t0,
    );
    final json = check.toJson();
    expect(json['type'], 'START_FITCHECK');
    expect(json['status'], 'ANSWERED');
    expect(json['answeredVia'], 'APP');
    expect(Check.fromJson(json), check);
  });

  test('rejects an unknown check type', () {
    expect(
      () => Check.fromJson(const {
        'id': 'c9',
        'tripId': 't1',
        'type': 'SELFIE',
        'status': 'PENDING',
      }),
      throwsFormatException,
    );
  });

  test('a departure check with answer history round-trips; evidence is the '
      'departure time', () {
    final departed = t0.add(const Duration(minutes: 40));
    final check = Check(
      id: 'c1',
      tripId: 't1',
      type: CheckType.departure,
      status: CheckStatus.answered,
      lat: 28.63,
      lng: 77.21,
      placeName: 'Cafe X',
      arrivedAt: t0,
      departedAt: departed,
      stayMinutes: 40,
      presentItemIds: const ['i1'],
      missingItemIds: const ['i2'],
      answeredAt: departed.add(const Duration(minutes: 1)),
      answeredVia: AnsweredVia.notificationAction,
      previousAnswers: [
        CheckAnswer(
          presentItemIds: const ['i1', 'i2'],
          missingItemIds: const [],
          answeredAt: departed,
          answeredVia: AnsweredVia.app,
        ),
      ],
    );
    expect(check.evidenceTime, departed);
    final json = check.toJson();
    expect(json['answeredVia'], 'NOTIFICATION_ACTION');
    expect(
      (json['previousAnswers']! as List).single,
      isA<Map<String, Object?>>(),
    );
    expect(Check.fromJson(json), check);
  });

  group('departure checks (state machine)', () {
    final arrived = t0;
    final departed = t0.add(const Duration(minutes: 14));
    Check pending() => Check.departure(
      id: 'c1',
      tripId: 't1',
      lat: 28.63,
      lng: 77.21,
      arrivedAt: arrived,
      departedAt: departed,
    );

    test('a departure check starts PENDING with its stay', () {
      final check = pending();
      expect(check.type, CheckType.departure);
      expect(check.status, CheckStatus.pending);
      expect(check.stayMinutes, 14);
      expect(check.evidenceTime, departed);
      expect(check.presentItemIds, isEmpty);
      expect(check.answeredAt, isNull);
    });

    test('answering makes it ANSWERED with present and missing items', () {
      final at = departed.add(const Duration(minutes: 2));
      final answered = pending().answer(
        presentItemIds: const ['i1'],
        missingItemIds: const ['i2'],
        at: at,
        via: AnsweredVia.app,
      );
      expect(answered.status, CheckStatus.answered);
      expect(answered.presentItemIds, ['i1']);
      expect(answered.missingItemIds, ['i2']);
      expect(answered.answeredAt, at);
      expect(answered.previousAnswers, isEmpty);
    });

    test('answering again: the newer answer wins, the older is kept', () {
      final first = pending().answer(
        presentItemIds: const ['i1', 'i2'],
        missingItemIds: const [],
        at: departed,
        via: AnsweredVia.notificationAction,
      );
      final corrected = first.answer(
        presentItemIds: const ['i1'],
        missingItemIds: const ['i2'],
        at: departed.add(const Duration(minutes: 5)),
        via: AnsweredVia.app,
      );
      expect(corrected.missingItemIds, ['i2']);
      expect(corrected.answeredVia, AnsweredVia.app);
      expect(
        corrected.previousAnswers.single.answeredVia,
        AnsweredVia.notificationAction,
      );
      expect(Check.fromJson(corrected.toJson()), corrected);
    });

    test('an item cannot be both present and missing', () {
      expect(
        () => pending().answer(
          presentItemIds: const ['i1'],
          missingItemIds: const ['i1'],
          at: departed,
          via: AnsweredVia.app,
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.code,
            'code',
            ErrorCode.validationError,
          ),
        ),
      );
    });

    test('TC-18 the start fitcheck cannot be answered again', () {
      final start = Check.startFitcheck(
        id: 'c0',
        tripId: 't1',
        itemIds: const ['i1'],
        at: t0,
      );
      expect(
        () => start.answer(
          presentItemIds: const [],
          missingItemIds: const ['i1'],
          at: t0,
          via: AnsweredVia.app,
        ),
        throwsA(
          isA<AppError>().having(
            (e) => e.code,
            'code',
            ErrorCode.illegalStateTransition,
          ),
        ),
      );
    });

    test('copyWith names the place', () {
      expect(pending().copyWith(placeName: 'Cafe X').placeName, 'Cafe X');
    });
  });
}
