import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';

/// A trip's items with their status; "I lost this" opens Lost Mode (UC-06).
class TripItemsSheet extends ConsumerWidget {
  const TripItemsSheet({required this.tripId, super.key});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(tripItemsProvider(tripId)).value ?? const <Item>[];
    return ListView(
      shrinkWrap: true,
      children: [
        if (items.isEmpty)
          const ListTile(title: Text('No items on this trip.')),
        for (final item in items)
          ListTile(
            leading: ItemThumbnail(item: item, size: 40),
            title: Text(item.name),
            subtitle: Text(statusLabel(item.status)),
            trailing: TextButton(
              onPressed: () => _open(context, item),
              child: Text(item.isTracked ? 'I lost this' : 'Lost Mode'),
            ),
          ),
      ],
    );
  }

  /// Marking an item lost can't be undone (LOST → FOUND only), so confirm.
  Future<void> _open(BuildContext context, Item item) async {
    final navigator = Navigator.of(context);
    if (item.isTracked) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Lost your ${item.name}?'),
          content: const Text(
            'Lost Mode shows where on your path you last had it.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Find it'),
            ),
          ],
        ),
      );
      if (!(sure ?? false)) return;
    }
    navigator.pop();
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => LostModeScreen(tripId: tripId, itemId: item.id),
      ),
    );
  }
}

String statusLabel(ItemStatus status) => switch (status) {
  ItemStatus.withMe => 'With me',
  ItemStatus.missing => 'Missing',
  ItemStatus.lost => 'Lost',
  ItemStatus.found => 'Found',
};
