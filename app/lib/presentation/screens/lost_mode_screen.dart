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
import 'package:jhumka_gira_re/domain/entities/place_candidate.dart';
import 'package:jhumka_gira_re/presentation/screens/checklist_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/friends_screen.dart';
import 'package:jhumka_gira_re/presentation/theme.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';
import 'package:jhumka_gira_re/presentation/widgets/motion.dart';
import 'package:jhumka_gira_re/presentation/widgets/open_url.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

/// Lost Mode for one item (F6, F7, UC-06 to UC-09): when and where on the
/// path it was lost, and the places along that part to call.
class LostModeScreen extends ConsumerWidget {
  const LostModeScreen({required this.tripId, required this.itemId, super.key});

  final String tripId;
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final args = (tripId: tripId, itemId: itemId);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lost Mode'),
        actions: [
          // FR-9.5: a friend nearby can go and look.
          IconButton(
            tooltip: 'Ask a friend',
            icon: const Icon(Icons.group_outlined),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (_) => AskFriendSheet(args: args),
            ),
          ),
        ],
      ),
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
          flex: 4,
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
        Expanded(
          flex: 5,
          child: _Places(state: state, args: args),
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
    if (!context.mounted) return;
    switch (result) {
      case Err(:final error):
        showError(context, error);
      case Ok() when outcome == LostOutcome.found:
        sparkleBurst(context);
      case Ok():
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

/// FR-7.1, FR-7.2, UC-07, UC-08: places along the window with Call.
class _Places extends ConsumerWidget {
  const _Places({required this.state, required this.args});

  final LostModeState state;
  final LostModeArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(
    lostPlacesProvider(args),
  )) {
    AsyncData(value: final places) when places.isEmpty => const ListTile(
      leading: Icon(Icons.storefront_outlined),
      title: Text('No places found near this part of your path.'),
    ),
    AsyncData(value: final places) => ListView(
      children: [
        for (final (i, c) in places.indexed)
          // FR-8.1: the top 5 carry their A4 estimate (none on
          // snapshots saved before A4, or with no time in the window).
          PopIn(
            delay: Duration(milliseconds: 60 * (i < 8 ? i : 8)),
            child: PlaceTile(
              candidate: c,
              showEstimate: i < 5 && c.estimate > 0,
            ),
          ),
      ],
    ),
    AsyncError(:final error) => ListTile(
      leading: const Icon(Icons.cloud_off),
      title: Text(
        (error is AppError ? error.code : ErrorCode.placesUnavailable)
            .userMessage,
      ),
      trailing: TextButton(
        onPressed: () => ref.invalidate(lostPlacesProvider(args)),
        child: const Text('Retry'),
      ),
    ),
    _ => const ListTile(
      leading: SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      title: Text('Finding places along this part of your path...'),
    ),
  };
}

/// A place along a lost window with Call (FR-7.1, FR-7.2); also on a
/// search shared with a friend, where the path is [whose] (FR-9.5).
class PlaceTile extends ConsumerWidget {
  const PlaceTile({
    required this.candidate,
    this.showEstimate = false,
    this.whose = 'your',
    super.key,
  });

  final PlaceCandidate candidate;
  final bool showEstimate;
  final String whose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = candidate;
    final tel = c.place.telUri;
    final near = c.nearby.inMinutes >= 1
        ? '${c.nearby.inMinutes} min nearby'
        : 'passed by';
    return ListTile(
      leading: Icon(
        c.place.isUnlistedStop
            ? Icons.location_on_outlined
            : Icons.storefront_outlined,
        color: AppColors.primary,
      ),
      title: Text(c.place.title),
      subtitle: Text(
        [
          if (c.place.address.isNotEmpty) c.place.address,
          '${c.distanceM.round()} m from $whose path · $near',
          if (showEstimate) 'Estimate: ${percent(c.estimate)}',
        ].join('\n'),
      ),
      trailing: tel == null
          ? null
          : IconButton.filled(
              tooltip: 'Call',
              color: Colors.white,
              icon: const Icon(Icons.call),
              onPressed: () => _open(context, ref, tel),
            ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, Uri uri) async {
    final opened = await ref.read(openUrlProvider)(uri);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No app on this phone can open that.')),
      );
    }
  }
}

/// FR-8.1: an A4 estimate as a whole percentage, "<1 %" when it rounds to 0.
String percent(double share) =>
    share < 0.005 ? '<1 %' : '${(share * 100).round()} %';
