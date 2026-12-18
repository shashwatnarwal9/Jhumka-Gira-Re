import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/application/providers.dart';
import 'package:jhumka_gira_re/application/tracking_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/config.dart';
import 'package:jhumka_gira_re/core/errors.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';
import 'package:jhumka_gira_re/presentation/screens/permission_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';
import 'package:jhumka_gira_re/presentation/widgets/item_thumbnail.dart';
import 'package:jhumka_gira_re/presentation/widgets/tracking_pill.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_map.dart';

/// The active trip: live map, "Tracking on" pill and one-tap Stop (NFR-6).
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
      unawaited(Future.microtask(_startTracking));
    }, fireImmediately: true);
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
    final access = tracking.access;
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
                    child: ref.watch(tripMapBuilderProvider)(tracking.path),
                  ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: TrackingPill(tracking: tracking.tracking),
                ),
                Positioned(
                  top: 16,
                  right: 12,
                  child: _StartedBadge(trip: trip),
                ),
                if (tracking.tracking && tracking.notificationsAllowed == false)
                  const Positioned(
                    top: 64,
                    left: 12,
                    right: 12,
                    child: Card(
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: Text(
                          'Notifications are off, so the tracking notice is '
                          'hidden. Tracking still stops with Stop below.',
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: AppConfig.devOverlay ? 40 : 8,
                  child: _InventoryStrip(tripId: trip.id),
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

/// The trip's inventory with thumbnails (FR-4.6).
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
              child: Chip(
                avatar: ItemThumbnail(item: item, size: 28),
                label: Text(item.name),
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
    'Started ${DateFormat('h:mm a').format(trip.startedAt.toLocal())}',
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
