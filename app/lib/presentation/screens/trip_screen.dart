import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/application/departure_check_controller.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/item.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';
import 'package:jhumka_gira_re/presentation/screens/checklist_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/permission_screen.dart';
import 'package:jhumka_gira_re/presentation/theme.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';
import 'package:jhumka_gira_re/presentation/widgets/motion.dart';
import 'package:jhumka_gira_re/presentation/widgets/tracking_pill.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_items_sheet.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

const _startPinId = 'start';

/// The active trip: live map with stay pins, "Tracking on" pill and one-tap
/// Stop (NFR-6), pending departure checks (FR-5.5).
class TripScreen extends ConsumerStatefulWidget {
  const TripScreen({super.key});

  @override
  ConsumerState<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends ConsumerState<TripScreen> {
  String? _autoStartedFor;

  @override
  void initState() {
    super.initState();
    // While this screen is visible the location foreground service may start
    // (Android 14 while-in-use rule). Start as soon as the active trip loads.
    ref.listenManual(tripControllerProvider, (_, next) {
      final trip = next.value?.active;
      if (trip == null || _autoStartedFor == trip.id) return;
      _autoStartedFor = trip.id;
      unawaited(Future.microtask(() => _begin(trip)));
    }, fireImmediately: true);
  }

  Future<void> _begin(Trip trip) async {
    // Detection first: it queues fixes until the recorded path is replayed.
    unawaited(ref.read(departureCheckControllerProvider.notifier).attach(trip));
    await _startTracking();
  }

  Future<void> _startTracking({bool prompt = false}) async {
    final trip = ref.read(tripControllerProvider).value?.active;
    if (trip == null || !mounted) return;
    await ref
        .read(trackingControllerProvider.notifier)
        .start(trip, prompt: prompt);
  }

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(tripControllerProvider).value?.active;
    final tracking = ref.watch(trackingControllerProvider);
    final departure = ref.watch(departureCheckControllerProvider);
    final access = tracking.access;
    final pending = departure.pending;
    return Scaffold(
      appBar: AppBar(title: Text(trip?.title ?? 'Current trip')),
      body: trip == null
          ? const Center(child: Text('No active trip'))
          : Stack(
              children: [
                if (access != null && access != LocationAccess.granted)
                  PermissionRationale(
                    access: access,
                    onAllow: () => _startTracking(prompt: true),
                    onOpenSettings: () => unawaited(
                      ref.read(locationSourceProvider).openSettings(),
                    ),
                  )
                else
                  Positioned.fill(
                    child: ref.watch(tripMapBuilderProvider)(
                      tracking.path,
                      _pins(tracking, departure),
                      (id) => _showPin(trip, id),
                    ),
                  ),
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          TrackingPill(tracking: tracking.tracking),
                          const Spacer(),
                          _StartedBadge(trip: trip),
                        ],
                      ),
                      _StayChip(departure: departure),
                      if (tracking.tracking &&
                          tracking.notificationsAllowed == false)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(8),
                            child: Text(
                              'Notifications are off: the tracking notice is '
                              'hidden and departure checks appear here '
                              'instead. Stop below ends tracking.',
                            ),
                          ),
                        ),
                      if (pending.isNotEmpty)
                        _PendingBanner(
                          check: pending.first,
                          more: pending.length - 1,
                          onAnswer: () => _openChecklist(trip, pending.first),
                        ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: AppConfig.devOverlay ? 40 : 8,
                  child: Column(
                    children: [
                      _StaysStrip(
                        checks: departure.departures,
                        onTap: (c) => _showPin(trip, c.id),
                      ),
                      _InventoryStrip(tripId: trip.id),
                    ],
                  ),
                ),
                if (AppConfig.devOverlay)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    child: _DevOverlay(state: tracking),
                  ),
              ],
            ),
      bottomNavigationBar: trip == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: _stop,
                  icon: const Icon(Icons.stop),
                  label: const Text('Stop'),
                ),
              ),
            ),
    );
  }

  /// FR-5.7: the trip start, then every stay the user left.
  List<MapPin> _pins(TrackingState tracking, DepartureState departure) => [
    if (tracking.path.firstOrNull case final start?)
      (
        id: _startPinId,
        lat: start.lat,
        lng: start.lng,
        kind: PinKind.start,
      ),
    for (final c in departure.departures)
      if (c.lat != null && c.lng != null)
        (id: c.id, lat: c.lat!, lng: c.lng!, kind: _kind(c)),
  ];

  static PinKind _kind(Check c) => c.isPending
      ? PinKind.pending
      : c.missingItemIds.isEmpty
      ? PinKind.allGood
      : PinKind.missing;

  Future<void> _openChecklist(Trip trip, Check check) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChecklistScreen(tripId: trip.id, checkId: check.id),
        ),
      );

  void _showPin(Trip trip, String pinId) {
    final check = ref
        .read(departureCheckControllerProvider)
        .departures
        .where((c) => c.id == pinId)
        .firstOrNull;
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) => check == null
            ? _StartSheet(trip: trip)
            : _CheckSheet(
                tripId: trip.id,
                check: check,
                onAnswer: () {
                  Navigator.pop(sheet);
                  unawaited(_openChecklist(trip, check));
                },
              ),
      ),
    );
  }

  /// One tap ends the trip: stops tracking, flushes, sets ENDED (FR-2.3).
  Future<void> _stop() async {
    final result = await ref.read(tripControllerProvider.notifier).endTrip();
    if (!mounted) return;
    switch (result) {
      case Ok():
        Navigator.of(context).pop();
      case Err(:final error):
        showError(context, error);
    }
  }
}

String _hm(DateTime? utc) =>
    utc == null ? '' : DateFormat('h:mm a').format(utc.toLocal());

/// FR-5.5: the oldest unanswered check, answerable from here.
class _PendingBanner extends StatelessWidget {
  const _PendingBanner({
    required this.check,
    required this.more,
    required this.onAnswer,
  });

  final Check check;
  final int more;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context) => SlideUpIn(
    child: Card(
      child: ListTile(
        leading: const Icon(Icons.help_outline, color: AppColors.primary),
        title: const Text('Still have everything?'),
        subtitle: Text(
          'You left ${check.placeName ?? 'a place'} at '
          '${_hm(check.departedAt)}'
          '${more > 0 ? ' · $more more to answer' : ''}',
        ),
        trailing: FilledButton(
          onPressed: onAnswer,
          child: const Text('Answer'),
        ),
      ),
    ),
  );
}

/// "Here for N min" (A6), shown once a stop is likely (3 min, as A3).
class _StayChip extends ConsumerStatefulWidget {
  const _StayChip({required this.departure});

  final DepartureState departure;

  @override
  ConsumerState<_StayChip> createState() => _StayChipState();
}

class _StayChipState extends ConsumerState<_StayChip> {
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    // A6: a 60 s timer only refreshes this display; detection is driven by
    // fixes.
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stay = widget.departure.stay;
    if (stay == null) return const SizedBox.shrink();
    final minutes = ref
        .read(clockProvider)
        .now()
        .difference(stay.arrivedAt)
        .inMinutes;
    if (minutes < 3) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Chip(
        avatar: const Icon(Icons.timer_outlined, size: 18),
        label: Text('Here for $minutes min'),
      ),
    );
  }
}

/// Every stay as a chip: the accessible counterpart of the map pins.
class _StaysStrip extends StatelessWidget {
  const _StaysStrip({required this.checks, required this.onTap});

  final List<Check> checks;
  final void Function(Check) onTap;

  @override
  Widget build(BuildContext context) {
    if (checks.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final c in checks)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                avatar: Icon(
                  c.isPending
                      ? Icons.help_outline
                      : c.missingItemIds.isEmpty
                      ? Icons.check_circle_outline
                      : Icons.report_outlined,
                  size: 18,
                ),
                label: Text('${c.placeName ?? 'Stay'} · ${c.stayMinutes} min'),
                onPressed: () => onTap(c),
              ),
            ),
        ],
      ),
    );
  }
}

/// FR-5.7: a stay pin's place, length and check result.
class _CheckSheet extends ConsumerWidget {
  const _CheckSheet({
    required this.tripId,
    required this.check,
    required this.onAnswer,
  });

  final String tripId;
  final Check check;
  final VoidCallback onAnswer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = {
      for (final i in ref.watch(tripItemsProvider(tripId)).value ?? <Item>[])
        i.id: i,
    };
    final missing = [
      for (final id in check.missingItemIds) items[id]?.name ?? 'an item',
    ];
    final result = check.isPending
        ? 'Not answered yet'
        : missing.isEmpty
        ? 'All good'
        : 'Missing: ${missing.join(', ')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            check.placeName ?? 'Stay',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            '${_hm(check.arrivedAt)} to ${_hm(check.departedAt)} · '
            '${check.stayMinutes} min',
          ),
          const SizedBox(height: 8),
          Text(result),
          const SizedBox(height: 8),
          TextButton(
            onPressed: onAnswer,
            child: Text(check.isPending ? 'Answer' : 'Change answer'),
          ),
        ],
      ),
    );
  }
}

/// FR-5.7: the trip start pin shows the fitcheck photo.
class _StartSheet extends ConsumerWidget {
  const _StartSheet({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = trip.fitcheckPhotoKey;
    final url = key == null ? null : ref.watch(photoUrlProvider(key)).value;
    final items = ref.watch(tripItemsProvider(trip.id)).value ?? const [];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Trip start · ${_hm(trip.startedAt)}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (url != null && url.scheme != 'file')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  url.toString(),
                  height: 160,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final item in items)
                Chip(
                  avatar: ItemThumbnail(item: item, size: 24),
                  label: Text(item.name),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The trip's inventory with thumbnails (FR-4.6); a tap opens the items
/// sheet with "I lost this" (UC-06).
class _InventoryStrip extends ConsumerWidget {
  const _InventoryStrip({required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(tripItemsProvider(tripId)).value ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                avatar: ItemThumbnail(item: item, size: 28),
                label: Text(
                  item.isTracked
                      ? item.name
                      : '${item.name} (${statusLabel(item.status)})',
                ),
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (_) => TripItemsSheet(tripId: tripId),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StartedBadge extends StatelessWidget {
  const _StartedBadge({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) => Text(
    'Started ${_hm(trip.startedAt)}',
    style: Theme.of(context).textTheme.labelLarge,
  );
}

class _DevOverlay extends StatelessWidget {
  const _DevOverlay({required this.state});

  final TrackingState state;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black54,
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Text(
        'points ${state.path.length} · pending ${state.pendingUploads} · '
        'last acc ${state.lastFix?.accuracy.toStringAsFixed(0) ?? '-'} m'
        ' · ${state.uploadError?.code.wire ?? 'ok'}',
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    ),
  );
}
