import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/application/friends_controller.dart';
import 'package:jhumka_gira_re/application/session_controller.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/check.dart';
import 'package:jhumka_gira_re/domain/entities/trip.dart';
import 'package:jhumka_gira_re/presentation/screens/fitcheck_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/friends_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/settings_screen.dart';
import 'package:jhumka_gira_re/presentation/screens/trip_screen.dart';
import 'package:jhumka_gira_re/presentation/widgets/trip_items_sheet.dart';

/// Shown once signed in: opening it refreshes friends and, while sharing is
/// on, sends a position (FR-9.3).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(ref.read(presenceControllerProvider).refresh()),
    );
  }

  @override
  Widget build(BuildContext context) => const _Home();
}

class _Home extends ConsumerWidget {
  const _Home();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(tripControllerProvider);
    final active = trips.value?.active;
    final requests =
        ref.watch(friendsControllerProvider).value?.incomingCount ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Jhumka Gira Re'),
        actions: [
          IconButton(
            tooltip: 'Friends',
            icon: Badge(
              isLabelVisible: requests > 0,
              label: Text('$requests'),
              child: const Icon(Icons.people_outline),
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const FriendsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Departure check settings',
            icon: const Icon(Icons.tune),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: () => _signOut(context, ref),
          ),
        ],
      ),
      body: trips.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load trips: $e')),
        data: (state) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (state.active case final trip?)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.directions_walk),
                  title: Text(trip.title ?? 'Current trip'),
                  subtitle: Text('Started ${_time(trip.startedAt)}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openTrip(context),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Start a trip before you head out. We will ask '
                  '"Still have everything?" when you leave a place.',
                ),
              ),
            if (state.history.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 24, bottom: 8),
                child: Text(
                  'Past trips',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            for (final trip in state.history) _PastTripTile(trip: trip),
          ],
        ),
      ),
      floatingActionButton: trips.hasValue && active == null
          ? FloatingActionButton.extended(
              onPressed: () => _startTrip(context, ref),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start trip'),
            )
          : null,
    );
  }

  /// FR-2.1: a trip starts with its fitcheck (F4).
  Future<void> _startTrip(BuildContext context, WidgetRef ref) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const FitcheckScreen()),
      );

  void _openTrip(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const TripScreen()));

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final session = ref.read(sessionControllerProvider);
    var result = await session.signOut();
    if (result is Err<void> && context.mounted) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Unsynced changes'),
          content: const Text(
            'Some trip data has not reached the server yet. Signing out now '
            'deletes it from this phone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Stay signed in'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sign out anyway'),
            ),
          ],
        ),
      );
      if (discard ?? false) {
        result = await session.signOut(discardUnsynced: true);
      }
    }
  }
}

/// FR-2.4: "18 Dec, 3:30 PM · 42 min · 1.2 km · 2 stays".
class _PastTripTile extends ConsumerWidget {
  const _PastTripTile({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final minutes = trip.endedAt?.difference(trip.startedAt).inMinutes ?? 0;
    final checks = ref.watch(tripChecksProvider(trip.id)).value;
    final stays = checks?.where((c) => c.type == CheckType.departure).length;
    return ListTile(
      leading: const Icon(Icons.history),
      title: Text(
        trip.title ?? DateFormat.yMMMd().format(trip.startedAt.toLocal()),
      ),
      subtitle: Text(
        [
          _time(trip.startedAt),
          '$minutes min',
          distanceLabel(trip.distanceM),
          if (stays != null) stays == 1 ? '1 stay' : '$stays stays',
        ].join(' · '),
      ),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) =>
            TripItemsSheet(tripId: trip.id, deletable: trip.canDelete),
      ),
    );
  }
}

String distanceLabel(double metres) => metres < 1000
    ? '${metres.round()} m'
    : '${(metres / 1000).toStringAsFixed(1)} km';

String _time(DateTime utc) => DateFormat('d MMM, h:mm a').format(utc.toLocal());
