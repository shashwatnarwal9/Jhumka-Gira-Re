import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/presentation/widgets/motion.dart';
import 'package:jhumka_gira_re/presentation/widgets/tracking_pill.dart';

void main() {
  Widget host(Widget child, {bool reduced = false}) => MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child,
      ),
    ),
  );

  testWidgets('M10 the launch wipe covers the screen, lets taps through and '
      'is gone after 1.15 s', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        JhumkaWipe(
          child: Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('under'),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Jhumka Gira Re'), findsOneWidget);
    await tester.tap(find.text('under'), warnIfMissed: false);
    expect(taps, 1);

    await tester.pump(); // the wipe starts on the frame after the first
    await tester.pump(const Duration(milliseconds: 1000));
    expect(find.text('Jhumka Gira Re'), findsOneWidget, reason: 'mid-wipe');
    await tester.pump(const Duration(milliseconds: 160));
    await tester.pump();
    expect(find.text('Jhumka Gira Re'), findsNothing);
  });

  testWidgets('M10 reduced motion: no launch wipe at all', (tester) async {
    await tester.pumpWidget(
      host(const JhumkaWipe(child: Text('under')), reduced: true),
    );
    expect(find.text('Jhumka Gira Re'), findsNothing);
    expect(find.text('under'), findsOneWidget);
  });

  testWidgets('M10 sway, pop, pulse and slide are finite: the frame settles', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const Column(
          children: [
            Sway(child: Text('ring')),
            PopIn(delay: Duration(milliseconds: 200), child: Text('card')),
            TrackingPill(tracking: true),
            SlideUpIn(child: Text('check')),
          ],
        ),
      ),
    );
    // pumpAndSettle throws after 10 min of frames if anything repeats.
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(find.text('Tracking on'), findsOneWidget);
  });

  testWidgets('M10 the shimmer runs only while active and stops after', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const Shimmer(active: true, child: SizedBox(width: 100, height: 100)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.binding.hasScheduledFrame, isTrue);

    await tester.pumpWidget(
      host(
        const Shimmer(active: false, child: SizedBox(width: 100, height: 100)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('M10 the Found it sparkles remove themselves; none with reduced '
      'motion', (tester) async {
    late BuildContext ctx;
    Widget capture() => Builder(
      builder: (context) {
        ctx = context;
        return const SizedBox.expand();
      },
    );

    await tester.pumpWidget(host(capture()));
    final paintsBefore = find.byType(CustomPaint).evaluate().length;
    sparkleBurst(ctx);
    await tester.pump();
    expect(find.byType(CustomPaint).evaluate().length, paintsBefore + 1);
    await tester.pumpAndSettle();
    expect(find.byType(CustomPaint).evaluate().length, paintsBefore);

    await tester.pumpWidget(host(capture(), reduced: true));
    sparkleBurst(ctx);
    await tester.pump();
    expect(find.byType(CustomPaint).evaluate().length, paintsBefore);
  });
}
