import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/json.dart';
import 'package:jhumka_gira_re/core/value_equality.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:meta/meta.dart';

enum ItemStatus { withMe, missing, lost, found }

/// One inventory item of a trip (confirmed by the user, BR-4).
@immutable
class Item with ValueEquality {
  const Item({
    required this.id,
    required this.tripId,
    required this.name,
    required this.category,
    this.description = '',
    this.wornOn = '',
    this.sourcePhotoKeys = const [],
    this.addedManually = false,
    this.status = ItemStatus.withMe,
  });

  factory Item.fromJson(Json json) => Item(
    id: json.str('id'),
    tripId: json.str('tripId'),
    name: json.str('name'),
    category:
        ItemCategory.tryParse(json['category']) ??
        (throw FormatException('Not a trackable category', json['category'])),
    description: json.strOrNull('description') ?? '',
    wornOn: json.strOrNull('wornOn') ?? '',
    sourcePhotoKeys: json.strList('sourcePhotoKeys'),
    addedManually: json.boolOr('addedManually', fallback: false),
    status: enumFromWire(ItemStatus.values, json['status']),
  );

  final String id;
  final String tripId;
  final String name;
  final ItemCategory category;
  final String description;
  final String wornOn;
  final List<String> sourcePhotoKeys;
  final bool addedManually;
  final ItemStatus status;

  /// Item state machine (5.6, docs/diagrams/state-item.mmd): WITH_ME ⇄
  /// MISSING, MISSING or WITH_ME → LOST (Lost Mode), LOST → FOUND. Anything
  /// else throws ILLEGAL_STATE_TRANSITION.
  Item transitionTo(ItemStatus next) {
    if (!(_transitions[status]?.contains(next) ?? false)) {
      throw AppError(
        ErrorCode.illegalStateTransition,
        'Item ${status.wire} -> ${next.wire}',
      );
    }
    return Item(
      id: id,
      tripId: tripId,
      name: name,
      category: category,
      description: description,
      wornOn: wornOn,
      sourcePhotoKeys: sourcePhotoKeys,
      addedManually: addedManually,
      status: next,
    );
  }

  /// Still on the checklist of departure checks.
  bool get isTracked =>
      status == ItemStatus.withMe || status == ItemStatus.missing;

  static const Map<ItemStatus, Set<ItemStatus>> _transitions = {
    ItemStatus.withMe: {ItemStatus.missing, ItemStatus.lost},
    ItemStatus.missing: {ItemStatus.withMe, ItemStatus.lost},
    ItemStatus.lost: {ItemStatus.found},
  };

  Json toJson() => {
    'id': id,
    'tripId': tripId,
    'name': name,
    'category': category.wire,
    'description': description,
    'wornOn': wornOn,
    'sourcePhotoKeys': sourcePhotoKeys,
    'addedManually': addedManually,
    'status': status.wire,
  };

  @override
  List<Object?> get props => [
    id,
    tripId,
    name,
    category,
    description,
    wornOn,
    sourcePhotoKeys,
    addedManually,
    status,
  ];
}
