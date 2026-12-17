import 'package:collection/collection.dart';

/// Value equality for immutable entities: equal when [props] are deeply equal.
mixin ValueEquality {
  List<Object?> get props;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other.runtimeType == runtimeType &&
          other is ValueEquality &&
          const DeepCollectionEquality().equals(props, other.props);

  @override
  int get hashCode => const DeepCollectionEquality().hash(props);
}
