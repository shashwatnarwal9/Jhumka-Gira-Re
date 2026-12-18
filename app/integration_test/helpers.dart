import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/presentation/widgets/photo_picker.dart';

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

/// The camera cannot be driven from a test: the picker returns a generated
/// 1x1 PNG instead.
final List<Override> devicePhotoOverrides = [
  photoPickerProvider.overrideWithValue((_) async {
    final file = File('${Directory.systemTemp.path}/jgr_test_photo.png');
    await file.writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
        'YPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
      ),
    );
    return file.path;
  }),
];

/// From the home screen, starts a trip through the real flow (fitcheck,
/// AI tagging with the fake backend, confirm) or resumes the active one,
/// and waits for the trip screen.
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
  await pumpFor(tester, const Duration(seconds: 1));
  if (resume.evaluate().isNotEmpty) {
    await tester.tap(resume);
  } else {
    await tester.tap(start, warnIfMissed: false);
    await pumpUntilFound(tester, find.text('Tag my items'));
    await pumpFor(tester, const Duration(seconds: 1));
    await tester.tap(find.text('Tag my items'));
    await pumpUntilFound(tester, find.text('Your items'));
    await pumpFor(tester, const Duration(seconds: 1));
    await tester.tap(find.text('Start trip'));
  }
  await pumpUntilFound(tester, find.text('Stop'));
}
