import 'package:flutter_test/flutter_test.dart';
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
}
