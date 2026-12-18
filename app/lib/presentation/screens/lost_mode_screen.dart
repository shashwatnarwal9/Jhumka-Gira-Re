import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';

/// Lost Mode for one item (F6). M4 opens it from the missing-item offer;
/// the window, path highlight and places arrive in M5/M6.
class LostModeScreen extends ConsumerWidget {
  const LostModeScreen({required this.tripId, required this.itemId, super.key});

  final String tripId;
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref
        .watch(tripItemsProvider(tripId))
        .value
        ?.where((i) => i.id == itemId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Lost Mode')),
      body: Center(
        child: Text(item == null ? 'Item not found' : 'Finding ${item.name}'),
      ),
    );
  }
}
