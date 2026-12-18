import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:meta/meta.dart';

const maxItemNameLength = 80;

/// An AI suggestion or a manual entry, editable until the user confirms.
@immutable
class DraftItem with ValueEquality {
  const DraftItem({
    required this.name,
    required this.category,
    this.description = '',
    this.wornOn = '',
    this.sourcePhotoIndexes = const [],
    this.confidence = 0.5,
    this.addedManually = false,
  });

  final String name;
  final ItemCategory category;
  final String description;
  final String wornOn;

  /// Photo indexes: 0 is the fitcheck photo, 1.. the item photos.
  final List<int> sourcePhotoIndexes;
  final double confidence;
  final bool addedManually;

  DraftItem copyWith({
    String? name,
    ItemCategory? category,
    List<int>? sourcePhotoIndexes,
    double? confidence,
  }) => DraftItem(
    name: name ?? this.name,
    category: category ?? this.category,
    description: description,
    wornOn: wornOn,
    sourcePhotoIndexes: sourcePhotoIndexes ?? this.sourcePhotoIndexes,
    confidence: confidence ?? this.confidence,
    addedManually: addedManually,
  );

  @override
  List<Object?> get props => [
    name,
    category,
    description,
    wornOn,
    sourcePhotoIndexes,
    confidence,
    addedManually,
  ];
}

/// Something the AI saw but does not track (BR-10), shown collapsed.
@immutable
class SkippedItem with ValueEquality {
  const SkippedItem({required this.name, required this.category});

  final String name;
  final String category;

  @override
  List<Object?> get props => [name, category];
}

@immutable
class TaggingResult with ValueEquality {
  const TaggingResult({
    required this.items,
    required this.skipped,
    required this.modelId,
  });

  final List<DraftItem> items;
  final List<SkippedItem> skipped;
  final String modelId;

  @override
  List<Object?> get props => [items, skipped, modelId];
}

/// A1 (app side): merges near-duplicates (same category, similar name) into
/// one item with the union of their photo indexes, keeping the more
/// confident name. Order of first appearance is kept.
List<DraftItem> mergeNearDuplicates(List<DraftItem> drafts) {
  final merged = <DraftItem>[];
  for (final draft in drafts) {
    final i = merged.indexWhere(
      (m) => m.category == draft.category && similarNames(m.name, draft.name),
    );
    if (i < 0) {
      merged.add(
        draft.copyWith(
          sourcePhotoIndexes: _sortedUnique(draft.sourcePhotoIndexes),
        ),
      );
      continue;
    }
    final kept = merged[i];
    final best = draft.confidence > kept.confidence ? draft : kept;
    merged[i] = best.copyWith(
      sourcePhotoIndexes: _sortedUnique([
        ...kept.sourcePhotoIndexes,
        ...draft.sourcePhotoIndexes,
      ]),
      confidence: math.max(kept.confidence, draft.confidence),
    );
  }
  return merged;
}

/// Token Jaccard similarity >= 0.6, but a pair's left and right pieces
/// (e.g. two earrings) are never the same item.
bool similarNames(String a, String b) {
  final ta = _tokens(a);
  final tb = _tokens(b);
  if (ta.isEmpty || tb.isEmpty) return false;
  final sidesA = ta.intersection(_sides);
  final sidesB = tb.intersection(_sides);
  if (sidesA.isNotEmpty &&
      sidesB.isNotEmpty &&
      !const SetEquality<String>().equals(sidesA, sidesB)) {
    return false;
  }
  return ta.intersection(tb).length / ta.union(tb).length >= 0.6;
}

/// BR-4: turns the confirmed drafts into the trip inventory.
Result<List<Item>> buildInventory({
  required String tripId,
  required List<DraftItem> drafts,
  required List<String> photoKeys,
  required String Function() newId,
}) {
  if (drafts.isEmpty) return Err.of(ErrorCode.noTrackableItems);
  final items = <Item>[];
  for (final draft in drafts) {
    final name = draft.name.trim();
    if (name.isEmpty || name.length > maxItemNameLength) {
      return Err.of(ErrorCode.validationError, 'item name');
    }
    items.add(
      Item(
        id: newId(),
        tripId: tripId,
        name: name,
        category: draft.category,
        description: draft.description.trim(),
        wornOn: draft.wornOn.trim(),
        sourcePhotoKeys: [
          for (final i in _sortedUnique(draft.sourcePhotoIndexes))
            if (i >= 0 && i < photoKeys.length) photoKeys[i],
        ],
        addedManually: draft.addedManually,
      ),
    );
  }
  return Ok(items);
}

const _sides = {'left', 'right'};
const _stopWords = {'a', 'an', 'the', 'with', 'on', 'of', 'and', 'in'};

Set<String> _tokens(String s) => s
    .toLowerCase()
    .split(RegExp('[^a-z0-9]+'))
    .where((t) => t.isNotEmpty && !_stopWords.contains(t))
    .toSet();

List<int> _sortedUnique(List<int> xs) => xs.toSet().toList()..sort();
