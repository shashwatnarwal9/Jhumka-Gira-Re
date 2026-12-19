import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';

/// A trip's items with their status; "I lost this" opens Lost Mode (UC-06).
/// An ENDED trip can be deleted from here (FR-2.5).
class TripItemsSheet extends ConsumerWidget {
  const TripItemsSheet({
    required this.tripId,
    this.deletable = false,
    super.key,
  });

  final String tripId;
  final bool deletable;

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
        if (deletable)
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('Delete trip'),
            iconColor: Theme.of(context).colorScheme.error,
            textColor: Theme.of(context).colorScheme.error,
            onTap: () => _delete(context, ref),
          ),
      ],
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this trip?'),
        content: const Text(
          'Its items, checks, photos and path are removed from this phone '
          'and the server. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!(sure ?? false) || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(tripControllerProvider.notifier)
        .deleteTrip(tripId);
    final message = switch (result) {
      Ok() => 'Trip deleted',
      Err(:final error) when error.code == ErrorCode.networkOffline =>
        "Couldn't delete this trip. Check your connection and try again.",
      Err(:final error) => error.code.userMessage,
    };
    // Only while the sheet is open: once swiped away, pop would close home.
    if (result.isOk && context.mounted) Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text(message)));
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
