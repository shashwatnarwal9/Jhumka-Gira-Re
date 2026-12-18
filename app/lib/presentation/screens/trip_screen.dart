import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:jhumka_gira_re/application/trip_controller.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';

/// The active trip. The live map, tracking pill and checks arrive in M2/M4.
class TripScreen extends ConsumerWidget {
  const TripScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripControllerProvider).value?.active;
    return Scaffold(
      appBar: AppBar(title: Text(trip?.title ?? 'Current trip')),
      body: trip == null
          ? const Center(child: Text('No active trip'))
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Started ${_hm(trip.startedAt)}'),
            ),
      bottomNavigationBar: trip == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.icon(
                  onPressed: () => _endTrip(context, ref),
                  icon: const Icon(Icons.stop),
                  label: const Text('End trip'),
                ),
              ),
            ),
    );
  }

  static String _hm(DateTime utc) => DateFormat('h:mm a').format(utc.toLocal());

  Future<void> _endTrip(BuildContext context, WidgetRef ref) async {
    final result = await ref.read(tripControllerProvider.notifier).endTrip();
    if (!context.mounted) return;
    switch (result) {
      case Ok():
        Navigator.of(context).pop();
      case Err(:final error):
        showError(context, error);
    }
  }
}
