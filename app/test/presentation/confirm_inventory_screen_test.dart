import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/fitcheck_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/fakes.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/position_buffer.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/presentation/screens/confirm_inventory_screen.dart';

import '../helpers/fakes.dart';

void main() {
  Future<ProviderContainer> pumpConfirm(
    WidgetTester tester,
    TaggingResult result,
  ) async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        clockProvider.overrideWithValue(FakeClock(DateTime.utc(2026, 12, 18))),
        idGeneratorProvider.overrideWithValue(sequentialIds()),
        tripRepositoryProvider.overrideWithValue(
          RecordTripRepository(MemoryLocalStore()),
        ),
        authGatewayProvider.overrideWithValue(const LocalOnlyAuthGateway()),
        locationSourceProvider.overrideWithValue(FakeLocationSource()),
        positionBufferProvider.overrideWithValue(MemoryPositionBuffer()),
        pathStoreProvider.overrideWithValue(FakePathStore()),
        notifierProvider.overrideWithValue(FakeNotifier()),
        taggingServiceProvider.overrideWithValue(
          ScriptedTaggingService(Ok(result)),
        ),
        photoStoreProvider.overrideWithValue(FakePhotoStore()),
      ],
    )..listen(fitcheckControllerProvider, (_, _) {});
    final notifier = container.read(fitcheckControllerProvider.notifier)
      ..setFitcheckPhoto('/p/fit.jpg');
    await notifier.tag();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ConfirmInventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  const story = TaggingResult(
    items: [
      DraftItem(name: 'silver jhumka', category: ItemCategory.earrings),
      DraftItem(name: 'house keys', category: ItemCategory.keys),
    ],
    skipped: [
      SkippedItem(name: 'white t-shirt', category: 'CLOTHING'),
      SkippedItem(name: 'sneakers', category: 'FOOTWEAR'),
    ],
    modelId: 'test',
  );

  testWidgets(
    'TC-33 FR-4.3 lists items; skipped stays collapsed until opened',
    (
      tester,
    ) async {
      await pumpConfirm(tester, story);
      expect(find.text('silver jhumka'), findsOneWidget);
      expect(find.text('house keys'), findsOneWidget);
      expect(find.text('Skipped (2)'), findsOneWidget);
      expect(find.text('white t-shirt'), findsNothing);

      await tester.tap(find.text('Skipped (2)'));
      await tester.pumpAndSettle();
      expect(find.text('white t-shirt'), findsOneWidget);
      expect(find.text('FOOTWEAR'), findsOneWidget);
    },
  );

  testWidgets('TC-33 FR-4.4 remove an item, then add one by hand', (
    tester,
  ) async {
    final c = await pumpConfirm(tester, story);
    await tester.tap(find.byTooltip('Remove').first);
    await tester.pumpAndSettle();
    expect(c.read(fitcheckControllerProvider).drafts, hasLength(1));

    await tester.tap(find.text('Add an item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'blue umbrella');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    final drafts = c.read(fitcheckControllerProvider).drafts;
    expect(drafts.last.name, 'blue umbrella');
    expect(drafts.last.addedManually, isTrue);
  });

  testWidgets('Start trip is disabled while the inventory is empty', (
    tester,
  ) async {
    await pumpConfirm(
      tester,
      const TaggingResult(items: [], skipped: [], modelId: 'test'),
    );
    final start = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Start trip'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
    );
    expect(start.onPressed, isNull);
    expect(
      find.text('No small items found. Add at least one item by hand.'),
      findsOneWidget,
    );
  });

  testWidgets('TC-33 a transient tagging failure offers Try again, which '
      'tags once more', (tester) async {
    final tagging = ScriptedTaggingService(Err.of(ErrorCode.networkOffline));
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        clockProvider.overrideWithValue(FakeClock(DateTime.utc(2026, 12, 18))),
        idGeneratorProvider.overrideWithValue(sequentialIds()),
        tripRepositoryProvider.overrideWithValue(
          RecordTripRepository(MemoryLocalStore()),
        ),
        taggingServiceProvider.overrideWithValue(tagging),
        photoStoreProvider.overrideWithValue(FakePhotoStore()),
      ],
    )..listen(fitcheckControllerProvider, (_, _) {});
    final notifier = container.read(fitcheckControllerProvider.notifier)
      ..setFitcheckPhoto('/p/fit.jpg');
    await notifier.tag();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ConfirmInventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(ErrorCode.networkOffline.userMessage), findsOneWidget);

    tagging.next = const Ok(story);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(tagging.calls, hasLength(2));
    expect(find.text('silver jhumka'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('a spent call (invalid AI output) offers no retry', (
    tester,
  ) async {
    final container = ProviderContainer.test(
      retry: (_, _) => null,
      overrides: [
        clockProvider.overrideWithValue(FakeClock(DateTime.utc(2026, 12, 18))),
        idGeneratorProvider.overrideWithValue(sequentialIds()),
        tripRepositoryProvider.overrideWithValue(
          RecordTripRepository(MemoryLocalStore()),
        ),
        taggingServiceProvider.overrideWithValue(
          ScriptedTaggingService(Err.of(ErrorCode.taggingInvalidOutput)),
        ),
        photoStoreProvider.overrideWithValue(FakePhotoStore()),
      ],
    )..listen(fitcheckControllerProvider, (_, _) {});
    final notifier = container.read(fitcheckControllerProvider.notifier)
      ..setFitcheckPhoto('/p/fit.jpg');
    await notifier.tag();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ConfirmInventoryScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(ErrorCode.taggingInvalidOutput.userMessage),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsNothing);
  });
}
