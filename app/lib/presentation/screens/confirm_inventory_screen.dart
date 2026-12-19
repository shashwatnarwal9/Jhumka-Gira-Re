import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/fitcheck_controller.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/item_category.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/motion.dart';

/// F4 step 2 (BR-4): the user confirms, renames, adds or removes items;
/// what the AI skipped is listed collapsed (FR-4.3).
class ConfirmInventoryScreen extends ConsumerWidget {
  const ConfirmInventoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(fitcheckControllerProvider);
    final notifier = ref.read(fitcheckControllerProvider.notifier);
    final starting = state.phase == FitcheckPhase.starting;
    return Scaffold(
      appBar: AppBar(title: const Text('Your items')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (state.error case final error?)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(error.code.userMessage),
                // The trip's single AI call is only spent once the model has
                // answered; after a passing outage it can be tried again.
                trailing: state.tagged
                    ? null
                    : TextButton(
                        onPressed: state.phase == FitcheckPhase.tagging
                            ? null
                            : notifier.tag,
                        child: const Text('Try again'),
                      ),
              ),
            ),
          if (state.drafts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No items yet. Add what you are carrying.'),
            ),
          for (final (i, draft) in state.drafts.indexed)
            PopIn(
              key: ValueKey('pop-$i-${draft.category.name}'),
              delay: Duration(milliseconds: 70 * (i < 6 ? i : 6)),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextFormField(
                              key: ValueKey('name-$i-${draft.category.name}'),
                              initialValue: draft.name,
                              decoration: const InputDecoration(
                                labelText: 'Name',
                              ),
                              onChanged: (name) =>
                                  notifier.renameDraft(i, name),
                            ),
                            DropdownButton<ItemCategory>(
                              value: draft.category,
                              isExpanded: true,
                              items: [
                                for (final c in ItemCategory.values)
                                  DropdownMenuItem(
                                    value: c,
                                    child: Text(c.label),
                                  ),
                              ],
                              onChanged: (c) {
                                if (c != null) notifier.setCategory(i, c);
                              },
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => notifier.removeDraft(i),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          TextButton.icon(
            onPressed: () => _addItem(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('Add an item'),
          ),
          if (state.skipped.isNotEmpty)
            ExpansionTile(
              title: Text('Skipped (${state.skipped.length})'),
              subtitle: const Text(
                'Clothes, shoes, phones and tracked devices',
              ),
              children: [
                for (final s in state.skipped)
                  ListTile(
                    dense: true,
                    title: Text(s.name),
                    trailing: Text(s.category),
                  ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: state.drafts.isEmpty || starting
                ? null
                : () => _start(context, ref),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start trip'),
          ),
        ),
      ),
    );
  }

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final result = await ref
        .read(fitcheckControllerProvider.notifier)
        .confirm();
    if (!context.mounted) return;
    switch (result) {
      case Ok():
        await Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const TripScreen()),
          (route) => route.isFirst,
        );
      case Err(:final error):
        showError(context, error);
    }
  }

  Future<void> _addItem(BuildContext context, WidgetRef ref) async {
    final added = await showDialog<(String, ItemCategory)>(
      context: context,
      builder: (_) => const _AddItemDialog(),
    );
    if (added case (final name, final category) when name.trim().isNotEmpty) {
      ref
          .read(fitcheckControllerProvider.notifier)
          .addManualItem(name.trim(), category);
    }
  }
}

/// Owns its text controller, so it outlives the dialog's exit animation.
class _AddItemDialog extends StatefulWidget {
  const _AddItemDialog();

  @override
  State<_AddItemDialog> createState() => _AddItemDialogState();
}

class _AddItemDialogState extends State<_AddItemDialog> {
  final _name = TextEditingController();
  ItemCategory _category = ItemCategory.otherSmallItem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add an item'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        DropdownButton<ItemCategory>(
          value: _category,
          isExpanded: true,
          items: [
            for (final c in ItemCategory.values)
              DropdownMenuItem(value: c, child: Text(c.label)),
          ],
          onChanged: (c) => setState(() => _category = c ?? _category),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, (_name.text, _category)),
        child: const Text('Add'),
      ),
    ],
  );
}
