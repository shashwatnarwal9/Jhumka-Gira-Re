import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 16);
  LostCase open() => LostCase.open(
    id: 'lc1',
    tripId: 't1',
    itemId: 'jhumka',
    windowStart: t0,
    windowEnd: t0.add(const Duration(minutes: 52)),
    lastPresentCheckId: 'cafe',
    firstMissingCheckId: 'shop',
    at: t0.add(const Duration(hours: 1)),
  );

  test('FR-6.3 a new lost case is open', () {
    final c = open();
    expect(c.isOpen, isTrue);
    expect(c.outcome, isNull);
    expect(c.candidates, isEmpty);
  });

  test('FR-6.3 it can be resolved FOUND or NOT_FOUND, once', () {
    final at = t0.add(const Duration(hours: 2));
    final found = open().resolve(LostOutcome.found, at);
    expect(found.isOpen, isFalse);
    expect(found.outcome, LostOutcome.found);
    expect(found.resolvedAt, at);
    expect(
      () => found.resolve(LostOutcome.notFound, at),
      throwsA(
        isA<AppError>().having(
          (e) => e.code,
          'code',
          ErrorCode.illegalStateTransition,
        ),
      ),
    );
  });

  test('round-trips through the wire format, with a candidates snapshot', () {
    final c = open()
        .withCandidates(const [
          {'placeId': 'p1', 'title': 'Shop Y', 'probability': 0.71},
        ])
        .resolve(LostOutcome.notFound, t0.add(const Duration(hours: 3)));
    final json = c.toJson();
    expect(json['outcome'], 'NOT_FOUND');
    expect(LostCase.fromJson(json), c);
  });

  test('an open case without a missing mark decodes', () {
    final json = open().toJson()..['firstMissingCheckId'] = null;
    expect(LostCase.fromJson(json).firstMissingCheckId, isNull);
  });
}
