import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:jhumka_gira_re/application/settings_controller.dart';
import 'package:jhumka_gira_re/core/result.dart';
import 'package:jhumka_gira_re/domain/entities/departure_settings.dart';
import 'package:jhumka_gira_re/presentation/widgets/error_text.dart';

/// FR-5.8: how long a stay must be, and how far away counts as leaving.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  DepartureSettings? _draft;

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(settingsControllerProvider).value;
    if (saved == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final draft = _draft ?? saved;
    return Scaffold(
      appBar: AppBar(title: const Text('Departure checks')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Ask after a stay of at least ${draft.dwellMinutes} min'),
          Slider(
            value: draft.dwellMinutes.toDouble(),
            min: DepartureSettings.minDwellMinutes.toDouble(),
            max: 30,
            divisions: 29,
            label: '${draft.dwellMinutes} min',
            onChanged: (v) => setState(
              () => _draft = DepartureSettings(
                dwellMinutes: v.round(),
                leaveDistanceM: draft.leaveDistanceM,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text('Count as left once ${draft.leaveDistanceM} m away'),
          Slider(
            value: draft.leaveDistanceM.toDouble(),
            min: DepartureSettings.minLeaveDistanceM.toDouble(),
            max: 200,
            divisions: 30,
            label: '${draft.leaveDistanceM} m',
            onChanged: (v) => setState(
              () => _draft = DepartureSettings(
                dwellMinutes: draft.dwellMinutes,
                leaveDistanceM: v.round(),
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text('Changes apply from your next trip.'),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: draft == saved ? null : () => _save(draft),
            child: const Text('Save'),
          ),
        ),
      ),
    );
  }

  Future<void> _save(DepartureSettings draft) async {
    final result = await ref
        .read(settingsControllerProvider.notifier)
        .save(draft);
    if (!mounted) return;
    switch (result) {
      case Ok():
        Navigator.of(context).pop();
      case Err(:final error):
        showError(context, error);
    }
  }
}
