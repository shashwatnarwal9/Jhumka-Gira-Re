import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/presentation/screens/lost_mode_screen.dart';
import 'package:jhumka_gira_re/presentation/theme.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';

/// FR-5.4: answer a departure check. Every item starts as "with me" (an item
/// already missing starts as missing); Save records the answer.
class ChecklistScreen extends ConsumerStatefulWidget {
  const ChecklistScreen({
    required this.tripId,
    required this.checkId,
    this.includeItemIds = const {},
    super.key,
  });

  final String tripId;
  final String checkId;

  /// LOST items to ask about too (opened from Lost Mode, UC-06 2b).
  final Set<String> includeItemIds;

  @override
  ConsumerState<ChecklistScreen> createState() => _ChecklistScreenState();
}

class _ChecklistScreenState extends ConsumerState<ChecklistScreen> {
  Set<String>? _missing;
  var _saving = false;

  @override
  Widget build(BuildContext context) {
    final checks = ref.watch(tripChecksProvider(widget.tripId)).value;
    final items = ref.watch(tripItemsProvider(widget.tripId)).value;
    final check = checks?.where((c) => c.id == widget.checkId).firstOrNull;
    if (checks == null || items == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (check == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This check no longer exists.')),
      );
    }
    final tracked = [
      for (final i in items)
        if (i.isTracked || widget.includeItemIds.contains(i.id)) i,
    ];
    final missing = _missing ??= check.isPending
        ? {
            for (final i in tracked)
              if (i.status == ItemStatus.missing) i.id,
          }
        : check.missingItemIds.toSet();
    return Scaffold(
      appBar: AppBar(title: const Text('Still have everything?')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(_heading(check)),
          ),
          if (tracked.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No items left to check on this trip.'),
            ),
          for (final item in tracked)
            _CheckRow(
              item: item,
              missing: missing.contains(item.id),
              onChanged: (isMissing) => setState(() {
                isMissing ? missing.add(item.id) : missing.remove(item.id);
              }),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: _saving ? null : () => _save(missing),
            icon: const Icon(Icons.check),
            label: Text(missing.isEmpty ? 'All good' : 'Save'),
          ),
        ),
      ),
    );
  }

  String _heading(Check check) {
    final place = check.placeName ?? 'a place';
    final left = check.departedAt == null
        ? ''
        : ' at ${DateFormat('h:mm a').format(check.departedAt!.toLocal())}';
    final stay = check.stayMinutes == null
        ? ''
        : ' after ${check.stayMinutes} min';
    return 'You left $place$left$stay. Tap or swipe left on anything you no '
        'longer have.';
  }

  Future<void> _save(Set<String> missing) async {
    setState(() => _saving = true);
    final result = await ref
        .read(departureCheckControllerProvider.notifier)
        .answer(
          tripId: widget.tripId,
          checkId: widget.checkId,
          missingItemIds: missing,
          includeItemIds: widget.includeItemIds,
        );
    ref
      ..invalidate(tripItemsProvider(widget.tripId))
      ..invalidate(tripChecksProvider(widget.tripId));
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Err(:final error):
        showError(context, error);
      case Ok(value: final newlyMissing) when newlyMissing.isEmpty:
        Navigator.of(context).pop();
      case Ok(value: final newlyMissing):
        await _offerLostMode(newlyMissing.first);
    }
  }

  /// FR-5.6: marking an item missing offers Lost Mode for it right away.
  Future<void> _offerLostMode(Item item) async {
    final findIt = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${item.name} is missing'),
        content: const Text(
          'See where on your path you had it last, and which places to call.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Find it'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (findIt ?? false) {
      await navigator.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              LostModeScreen(tripId: widget.tripId, itemId: item.id),
        ),
      );
    } else {
      navigator.pop();
    }
  }
}

/// An item to confirm: a tap toggles it; a horizontal swipe tilts the card
/// (±3°) and snaps it to With me (right) or Missing (left).
class _CheckRow extends StatefulWidget {
  const _CheckRow({
    required this.item,
    required this.missing,
    required this.onChanged,
  });

  final Item item;
  final bool missing;
  final ValueChanged<bool> onChanged;

  @override
  State<_CheckRow> createState() => _CheckRowState();
}

class _CheckRowState extends State<_CheckRow> {
  double _dx = 0;
  var _dragging = false;

  void _end(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (_dx > 60 || v > 600) widget.onChanged(false);
    if (_dx < -60 || v < -600) widget.onChanged(true);
    setState(() {
      _dx = 0;
      _dragging = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final tilt = (_dx / width).clamp(-1.0, 1.0) * 3 * math.pi / 180;
    final missing = _dx < -20 || (_dx <= 20 && widget.missing);
    final (badge, fg, bg) = missing
        ? ('Missing', AppColors.error, AppColors.errorContainer)
        : ('With me', AppColors.success, AppColors.successContainer);
    return GestureDetector(
      onHorizontalDragStart: (_) => setState(() => _dragging = true),
      onHorizontalDragUpdate: (d) => setState(() => _dx += d.delta.dx),
      onHorizontalDragEnd: _end,
      child: AnimatedContainer(
        duration: _dragging ? Duration.zero : Motion.surfaceEnter,
        curve: Motion.enter,
        transformAlignment: Alignment.center,
        transform: Matrix4.translationValues(_dx, 0, 0)..rotateZ(tilt),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Semantics(
          toggled: !widget.missing,
          child: Card(
            color: missing ? AppColors.errorContainer : Colors.white,
            child: ListTile(
              leading: ItemThumbnail(item: widget.item, size: 40),
              title: Text(widget.item.name),
              trailing: AnimatedContainer(
                duration: Motion.stateChange,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: ShapeDecoration(
                  color: bg,
                  shape: StadiumBorder(side: BorderSide(color: fg)),
                ),
                child: Text(
                  badge,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: fg,
                  ),
                ),
              ),
              onTap: () => widget.onChanged(!widget.missing),
            ),
          ),
        ),
      ),
    );
  }
}
