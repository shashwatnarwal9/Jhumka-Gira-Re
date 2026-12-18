import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/application/lost_mode_controller.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/algorithms/lost_window.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/lost_case.dart';
import 'package:jhumka_gira_re/presentation/screens/checklist_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

/// Lost Mode for one item (F6, UC-06, UC-09): when and where on the path it
/// was lost; places to call follow in M6.
class LostModeScreen extends ConsumerWidget {
  const LostModeScreen({required this.tripId, required this.itemId, super.key});

  final String tripId;
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (tripId: tripId, itemId: itemId);
    return Scaffold(
      appBar: AppBar(title: const Text('Lost Mode')),
      body: switch (ref.watch(lostModeControllerProvider(args))) {
        AsyncData(:final value) => _Body(state: value, args: args),
        AsyncError(:final error) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              error is AppError && error.message.isNotEmpty
                  ? error.message
                  : "Couldn't open Lost Mode.",
              textAlign: TextAlign.center,
            ),
          ),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.state, required this.args});

  final LostModeState state;
  final LostModeArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = state.window;
    final pending = window.pendingInside;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: ItemThumbnail(item: state.item),
          title: Text(state.item.name),
          subtitle: Text(windowText(window)),
        ),
        if (window.firstMissing == null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(lastConfirmedText(window)),
          ),
        if (state.noPath)
          Card(
            child: ListTile(
              leading: const Icon(Icons.wrong_location_outlined),
              title: Text(ErrorCode.noPathInWindow.userMessage),
            ),
          ),
        if (pending.isNotEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.help_outline),
              title: Text(
                pending.length == 1
                    ? 'Answer the pending check to narrow this down'
                    : 'Answer ${pending.length} pending checks to narrow '
                          'this down',
              ),
              trailing: TextButton(
                onPressed: () => _answer(context, ref, pending.first),
                child: const Text('Answer'),
              ),
            ),
          ),
        Expanded(
          child: ref.watch(lostMapBuilderProvider)(
            state.path,
            state.segment,
            _pins(),
          ),
        ),
        if (state.stops.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final stop in state.stops)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, top: 4),
                    child: Chip(
                      avatar: const Icon(Icons.place_outlined, size: 18),
                      label: Text(
                        'Stopped ${stop.duration.inMinutes} min · '
                        '${_hm(stop.arrivedAt)}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: state.lostCase.isOpen
                ? Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () =>
                              _resolve(context, ref, LostOutcome.notFound),
                          child: const Text('Not found'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () =>
                              _resolve(context, ref, LostOutcome.found),
                          child: const Text('Found it'),
                        ),
                      ),
                    ],
                  )
                : Text(
                    state.lostCase.outcome == LostOutcome.found
                        ? 'Marked found ${_hm(state.lostCase.resolvedAt)}.'
                        : 'Marked not found ${_hm(state.lostCase.resolvedAt)}.',
                    textAlign: TextAlign.center,
                  ),
          ),
        ),
      ],
    );
  }

  List<MapPin> _pins() {
    final last = state.window.lastPresent;
    final first = state.path.firstOrNull;
    return [
      for (final (i, stop) in state.stops.indexed)
        (
          id: 'stop-$i',
          lat: stop.centre.lat,
          lng: stop.centre.lng,
          kind: PinKind.stop,
        ),
      if (last.lat != null && last.lng != null)
        (id: last.id, lat: last.lat!, lng: last.lng!, kind: PinKind.allGood)
      else if (first != null)
        (id: 'start', lat: first.lat, lng: first.lng, kind: PinKind.start),
      if (state.window.firstMissing case Check(
        :final id,
        :final lat?,
        :final lng?,
      ))
        (id: id, lat: lat, lng: lng, kind: PinKind.missing),
    ];
  }

  /// UC-06 2b: answer an older check about this item too, then recompute.
  Future<void> _answer(BuildContext context, WidgetRef ref, Check check) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChecklistScreen(
          tripId: args.tripId,
          checkId: check.id,
          includeItemIds: {args.itemId},
        ),
      ),
    );
    ref.invalidate(lostModeControllerProvider(args));
  }

  Future<void> _resolve(
    BuildContext context,
    WidgetRef ref,
    LostOutcome outcome,
  ) async {
    final result = await ref
        .read(lostModeControllerProvider(args).notifier)
        .resolve(outcome);
    if (result case Err(:final error) when context.mounted) {
      showError(context, error);
    }
  }
}

String _hm(DateTime? utc) =>
    utc == null ? '' : DateFormat('h:mm a').format(utc.toLocal());

String _place(Check c) =>
    c.placeName ?? 'the place you stayed ${c.stayMinutes ?? 0} min';

String _evidence(Check c, {required bool present}) =>
    c.type == CheckType.startFitcheck
    ? 'trip start'
    : 'left ${_place(c)}, ${present ? 'all good' : 'missing'}';

/// FR-6.2: "Lost between 4:10 PM (left Cafe X, all good) and 5:02 PM (left
/// Shop Y, missing)"; without a missing mark the window ends now (active
/// trip) or at the trip end.
String windowText(LostWindow w) {
  final from = '${_hm(w.start)} (${_evidence(w.lastPresent, present: true)})';
  if (w.firstMissing case final m?) {
    return 'Lost between $from and ${_hm(w.end)} '
        '(${_evidence(m, present: false)})';
  }
  if (w.endsNow) return 'Lost since $from';
  return 'Lost between $from and ${_hm(w.end)} (trip end)';
}

/// UC-06 3a: no later missing mark.
String lastConfirmedText(LostWindow w) =>
    w.lastPresent.type == CheckType.startFitcheck
    ? 'Last confirmed at the trip start.'
    : 'Last confirmed at ${_place(w.lastPresent)}.';
