import 'package:flutter_test/flutter_test.dart';
import 'package:jhumka_gira_re/application/fitcheck_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/data/local_store.dart';
import 'package:jhumka_gira_re/data/record_trip_repository.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:riverpod/riverpod.dart';

import '../helpers/fakes.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 18, 10);
  late FakePhotoStore photos;
  late ScriptedTaggingService tagging;
  late RecordTripRepository repo;
  late ProviderContainer container;

  const watchA = DraftItem(
    name: 'steel analog watch',
    category: ItemCategory.watch,
    sourcePhotoIndexes: [0],
    confidence: 0.7,
  );
  const watchB = DraftItem(
    name: 'steel watch, analog',
    category: ItemCategory.watch,
    sourcePhotoIndexes: [1],
    confidence: 0.9,
  );
  const jhumka = DraftItem(
    name: 'silver jhumka, left ear',
    category: ItemCategory.earrings,
    sourcePhotoIndexes: [0],
  );

  setUp(() {
    photos = FakePhotoStore();
    tagging = ScriptedTaggingService(
      const Ok(
        TaggingResult(
          items: [watchA, jhumka, watchB],
          skipped: [SkippedItem(name: 'white t-shirt', category: 'CLOTHING')],
          modelId: 'test',
        ),
      ),
    );
    repo = RecordTripRepository(MemoryLocalStore());
    container =
        testContainer(
            clock: FakeClock(t0),
            repository: repo,
            tagging: tagging,
            photos: photos,
          )
          // Keep the auto-dispose controller alive for the whole test.
          ..listen(fitcheckControllerProvider, (_, _) {});
  });

  FitcheckController controller() =>
      container.read(fitcheckControllerProvider.notifier);
  FitcheckState state() => container.read(fitcheckControllerProvider);

  group('photos (FR-4.1)', () {
    test('TC-09 a 6th item photo is refused with TOO_MANY_PHOTOS', () {
      for (var i = 0; i < 5; i++) {
        expect(controller().addItemPhoto('/p/item$i.jpg').isOk, isTrue);
      }
      final sixth = controller().addItemPhoto('/p/item5.jpg');
      expect(sixth.errorOrNull?.code, ErrorCode.tooManyPhotos);
      expect(state().itemPhotos, hasLength(5));
    });

    test('tagging without the fitcheck photo is refused', () async {
      final result = await controller().tag();
      expect(result.errorOrNull?.code, ErrorCode.validationError);
      expect(tagging.calls, isEmpty);
    });
  });

  group('tagging (FR-4.2, BR-3)', () {
    test(
      'uploads every photo, makes one call, merges duplicates (TC-23)',
      () async {
        controller()
          ..setFitcheckPhoto('/p/fit.jpg')
          ..addItemPhoto('/p/watch.jpg');
        expect((await controller().tag()).isOk, isTrue);

        expect(photos.uploads, ['fitcheck.jpg', 'item-1.jpg']);
        expect(tagging.calls, hasLength(1));
        expect(tagging.calls.single.items, hasLength(1));
        final s = state();
        expect(s.phase, FitcheckPhase.review);
        expect(s.drafts, hasLength(2), reason: 'two watch suggestions merged');
        expect(s.drafts.first.sourcePhotoIndexes, [0, 1]);
        expect(s.skipped.single.category, 'CLOTHING');
        expect(s.manualEntry, isFalse);
      },
    );

    test(
      'TC-09 a second fitcheck on the same trip: FITCHECK_ALREADY_TAKEN',
      () async {
        controller().setFitcheckPhoto('/p/fit.jpg');
        await controller().tag();
        final again = await controller().tag();
        expect(again.errorOrNull?.code, ErrorCode.fitcheckAlreadyTaken);
        expect(tagging.calls, hasLength(1), reason: 'one AI call per trip');
      },
    );

    test('TC-08 invalid AI output falls back to manual entry', () async {
      tagging.next = Err.of(ErrorCode.taggingInvalidOutput);
      controller().setFitcheckPhoto('/p/fit.jpg');
      final result = await controller().tag();
      expect(result.errorOrNull?.code, ErrorCode.taggingInvalidOutput);
      final s = state();
      expect(s.phase, FitcheckPhase.review);
      expect(s.manualEntry, isTrue);
      expect(s.tagged, isTrue, reason: 'the single call is spent');
      controller().addManualItem('blue umbrella', ItemCategory.umbrella);
      expect((await controller().confirm()).isOk, isTrue);
    });

    test(
      'a transient failure leaves the call unspent so it can be retried',
      () async {
        tagging.next = Err.of(ErrorCode.networkOffline);
        controller().setFitcheckPhoto('/p/fit.jpg');
        await controller().tag();
        expect(state().tagged, isFalse);
        expect(state().manualEntry, isTrue);
        tagging.next = const Ok(
          TaggingResult(items: [jhumka], skipped: [], modelId: 'test'),
        );
        expect((await controller().tag()).isOk, isTrue);
        expect(tagging.calls, hasLength(2));
      },
    );

    test(
      'an upload failure stays on the capture step without tagging',
      () async {
        photos.failOn = 'item-1.jpg';
        controller()
          ..setFitcheckPhoto('/p/fit.jpg')
          ..addItemPhoto('/p/item.jpg');
        final result = await controller().tag();
        expect(result.errorOrNull?.code, ErrorCode.uploadFailed);
        expect(state().phase, FitcheckPhase.capture);
        expect(state().tagged, isFalse);
        expect(tagging.calls, isEmpty);
      },
    );

    test(
      'nothing trackable found: manual entry with NO_TRACKABLE_ITEMS',
      () async {
        tagging.next = const Ok(
          TaggingResult(items: [], skipped: [], modelId: 'test'),
        );
        controller().setFitcheckPhoto('/p/fit.jpg');
        await controller().tag();
        expect(state().manualEntry, isTrue);
        expect(state().error?.code, ErrorCode.noTrackableItems);
      },
    );
  });

  group('confirm (BR-4, FR-2.1)', () {
    test(
      'starts an ACTIVE trip with the items and a START_FITCHECK check',
      () async {
        await container.read(tripControllerProvider.future);
        controller().setFitcheckPhoto('/p/fit.jpg');
        await controller().tag();
        controller().renameDraft(1, 'silver jhumka (left)');
        final trip = (await controller().confirm()).valueOrNull!;

        expect(trip.id, state().tripId);
        expect(trip.status, TripStatus.active);
        expect(trip.fitcheckPhotoKey, 'fitchecks/me/${trip.id}/fitcheck.jpg');
        final items = await repo.items(trip.id);
        expect(items.map((i) => i.name), [
          'steel watch, analog',
          'silver jhumka (left)',
        ]);
        final checks = await repo.checks(trip.id);
        expect(checks.single.type, CheckType.startFitcheck);
        expect(checks.single.presentItemIds, [for (final i in items) i.id]);
      },
    );

    test('nothing is saved before confirm (BR-4)', () async {
      controller().setFitcheckPhoto('/p/fit.jpg');
      await controller().tag();
      expect(await repo.trips(), isEmpty);
    });

    test('an empty inventory cannot start a trip', () async {
      tagging.next = const Ok(
        TaggingResult(items: [], skipped: [], modelId: 'test'),
      );
      controller().setFitcheckPhoto('/p/fit.jpg');
      await controller().tag();
      final result = await controller().confirm();
      expect(result.errorOrNull?.code, ErrorCode.noTrackableItems);
      expect(await repo.trips(), isEmpty);
    });

    test('TC-01 confirm while another trip is ACTIVE is refused', () async {
      await container.read(tripControllerProvider.future);
      await container.read(tripControllerProvider.notifier).startTrip();
      controller().setFitcheckPhoto('/p/fit.jpg');
      await controller().tag();
      final result = await controller().confirm();
      expect(result.errorOrNull?.code, ErrorCode.tripAlreadyActive);
      expect(state().phase, FitcheckPhase.review);
    });
  });

  test('a new session gets a fresh trip id', () {
    final first = state().tripId;
    container.invalidate(fitcheckControllerProvider);
    expect(container.read(fitcheckControllerProvider).tripId, isNot(first));
    expect(container.read(idGeneratorProvider), isNotNull);
  });
}
