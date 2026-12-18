import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps in real time until [finder] matches (integration tests run against
/// real plugins: sqflite, platform channels), or fails after [timeout].
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    if (finder.evaluate().isNotEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 200));
  }
  throw TestFailure('Timed out waiting for $finder');
}

/// Pumps in real time for [duration].
Future<void> pumpFor(WidgetTester tester, Duration duration) async {
  final end = DateTime.now().add(duration);
  while (DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 200));
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
}

/// From the home screen, starts a trip (or resumes the active one) and waits
/// for the trip screen.
Future<void> openTripScreen(WidgetTester tester) async {
  final start = find.text('Start trip');
  final resume = find.byIcon(Icons.directions_walk);
  await pumpUntilFound(
    tester,
    find.byWidgetPredicate(
      (w) =>
          (w is Text && w.data == 'Start trip') ||
          (w is Icon && w.icon == Icons.directions_walk),
    ),
  );
  // Let entrance animations (the FAB scales in) finish so the tap hits; retry
  // in case a tap still lands mid-animation.
  for (var attempt = 0; attempt < 3; attempt++) {
    await pumpFor(tester, const Duration(seconds: 1));
    final target = start.evaluate().isNotEmpty ? start : resume;
    if (target.evaluate().isEmpty) break;
    await tester.tap(target, warnIfMissed: false);
    try {
      await pumpUntilFound(
        tester,
        find.text('Stop'),
        timeout: const Duration(seconds: 8),
      );
      return;
    } on TestFailure {
      continue;
    }
  }
  await pumpUntilFound(tester, find.text('Stop'));
}
