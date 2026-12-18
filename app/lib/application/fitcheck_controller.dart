import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/inventory_builder.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:meta/meta.dart';
import 'package:riverpod/riverpod.dart';

enum FitcheckPhase { capture, tagging, review, starting }

@immutable
class FitcheckState {
  const FitcheckState({
    required this.tripId,
    this.fitcheckPhoto,
    this.itemPhotos = const [],
    this.photoKeys = const [],
    this.phase = FitcheckPhase.capture,
    this.drafts = const [],
    this.skipped = const [],
    this.tagged = false,
    this.manualEntry = false,
    this.error,
  });

  /// Generated up front: photos are uploaded under it before the trip exists.
  final String tripId;
  final String? fitcheckPhoto;
  final List<String> itemPhotos;

  /// Uploaded keys; index 0 is the fitcheck photo.
  final List<String> photoKeys;
  final FitcheckPhase phase;
  final List<DraftItem> drafts;
  final List<SkippedItem> skipped;

  /// BR-3: the trip's single tagging call has been made.
  final bool tagged;

  /// The AI failed or found nothing: the user adds items by hand (FR-4.4).
  final bool manualEntry;
  final AppError? error;

  FitcheckState copyWith({
    String? fitcheckPhoto,
    List<String>? itemPhotos,
    List<String>? photoKeys,
    FitcheckPhase? phase,
    List<DraftItem>? drafts,
    List<SkippedItem>? skipped,
    bool? tagged,
    bool? manualEntry,
    AppError? Function()? error,
  }) => FitcheckState(
    tripId: tripId,
    fitcheckPhoto: fitcheckPhoto ?? this.fitcheckPhoto,
    itemPhotos: itemPhotos ?? this.itemPhotos,
    photoKeys: photoKeys ?? this.photoKeys,
    phase: phase ?? this.phase,
    drafts: drafts ?? this.drafts,
    skipped: skipped ?? this.skipped,
    tagged: tagged ?? this.tagged,
    manualEntry: manualEntry ?? this.manualEntry,
    error: error == null ? this.error : error(),
  );
}

/// F4: one fitcheck session per trip (BR-3), AI suggestions the user
/// confirms (BR-4), then the trip starts (FR-2.1).
class FitcheckController extends Notifier<FitcheckState> {
  static const Set<ErrorCode> _transient = {
    ErrorCode.networkOffline,
    ErrorCode.rateLimited,
  };

  @override
  FitcheckState build() =>
      FitcheckState(tripId: ref.read(idGeneratorProvider)());

  /// FR-4.1: the one required fitcheck photo (taken with the camera).
  void setFitcheckPhoto(String path) =>
      state = state.copyWith(fitcheckPhoto: path, error: () => null);

  /// FR-4.1: up to MAX_ITEM_PHOTOS item photos (TOO_MANY_PHOTOS beyond).
  Result<void> addItemPhoto(String path) {
    if (state.itemPhotos.length >= AppConfig.maxItemPhotos) {
      return Err.of(ErrorCode.tooManyPhotos);
    }
    state = state.copyWith(itemPhotos: [...state.itemPhotos, path]);
    return const Ok(null);
  }

  void removeItemPhoto(int index) => state = state.copyWith(
    itemPhotos: [...state.itemPhotos]..removeAt(index),
  );

  /// Uploads the photos and makes the trip's single tagging call. Any
  /// tagging failure falls back to manual entry; only a transient failure
  /// (offline, throttled) leaves the call unspent so it can be retried.
  Future<Result<void>> tag() async {
    if (state.tagged) return Err.of(ErrorCode.fitcheckAlreadyTaken);
    final fitcheck = state.fitcheckPhoto;
    if (fitcheck == null) {
      return Err.of(ErrorCode.validationError, 'fitcheck photo required');
    }
    state = state.copyWith(phase: FitcheckPhase.tagging, error: () => null);

    final store = ref.read(photoStoreProvider);
    final paths = [fitcheck, ...state.itemPhotos];
    final keys = <String>[];
    for (var i = 0; i < paths.length; i++) {
      final uploaded = await store.upload(
        localPath: paths[i],
        tripId: state.tripId,
        fileName: i == 0 ? 'fitcheck.jpg' : 'item-$i.jpg',
      );
      if (uploaded case Err(:final error)) {
        state = state.copyWith(
          phase: FitcheckPhase.capture,
          error: () => error,
        );
        return Err(error);
      }
      keys.add(uploaded.valueOrNull!);
    }

    final result = await ref
        .read(taggingServiceProvider)
        .tagFitcheck(
          tripId: state.tripId,
          fitcheckPhotoKey: keys.first,
          itemPhotoKeys: keys.sublist(1),
        );
    switch (result) {
      case Ok(:final value):
        final drafts = mergeNearDuplicates(value.items);
        state = state.copyWith(
          phase: FitcheckPhase.review,
          tagged: true,
          photoKeys: keys,
          drafts: drafts,
          skipped: value.skipped,
          manualEntry: drafts.isEmpty,
          error: () => drafts.isEmpty
              ? const AppError(ErrorCode.noTrackableItems)
              : null,
        );
        return const Ok(null);
      case Err(:final error):
        state = state.copyWith(
          phase: FitcheckPhase.review,
          tagged: !_transient.contains(error.code),
          photoKeys: keys,
          manualEntry: true,
          error: () => error,
        );
        return Err(error);
    }
  }

  void renameDraft(int index, String name) =>
      _replace(index, state.drafts[index].copyWith(name: name));

  void setCategory(int index, ItemCategory category) =>
      _replace(index, state.drafts[index].copyWith(category: category));

  void removeDraft(int index) =>
      state = state.copyWith(drafts: [...state.drafts]..removeAt(index));

  /// FR-4.4: any item can be added by hand, whatever the AI said.
  void addManualItem(String name, ItemCategory category) =>
      state = state.copyWith(
        drafts: [
          ...state.drafts,
          DraftItem(name: name, category: category, addedManually: true),
        ],
        error: () => null,
      );

  /// BR-4: nothing is saved until here. Builds the inventory and starts the
  /// trip with its START_FITCHECK check.
  Future<Result<Trip>> confirm({String? title}) async {
    final inventory = buildInventory(
      tripId: state.tripId,
      drafts: state.drafts,
      photoKeys: state.photoKeys,
      newId: ref.read(idGeneratorProvider),
    );
    if (inventory case Err(:final error)) {
      state = state.copyWith(error: () => error);
      return Err(error);
    }
    state = state.copyWith(phase: FitcheckPhase.starting);
    final started = await ref
        .read(tripControllerProvider.notifier)
        .startTrip(
          id: state.tripId,
          title: title,
          fitcheckPhotoKey: state.photoKeys.firstOrNull,
          itemPhotoKeys: state.photoKeys.skip(1).toList(),
          items: inventory.valueOrNull!,
        );
    if (started case Err(:final error)) {
      state = state.copyWith(phase: FitcheckPhase.review, error: () => error);
    }
    return started;
  }

  void _replace(int index, DraftItem draft) =>
      state = state.copyWith(drafts: [...state.drafts]..[index] = draft);
}

final NotifierProvider<FitcheckController, FitcheckState>
fitcheckControllerProvider =
    NotifierProvider.autoDispose<FitcheckController, FitcheckState>(
      FitcheckController.new,
    );
