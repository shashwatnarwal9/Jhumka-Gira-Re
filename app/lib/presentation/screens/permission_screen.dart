import 'package:flutter/material.dart';
import 'package:jhumka_gira_re/domain/ports/location_source.dart';

/// Rationale shown before the system prompt and when access is missing
/// (FR-3.1): explains why location is needed and offers the next step.
class PermissionRationale extends StatelessWidget {
  const PermissionRationale({
    required this.access,
    required this.onAllow,
    required this.onOpenSettings,
    super.key,
  });

  final LocationAccess access;
  final VoidCallback onAllow;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.location_on, size: 48),
          const SizedBox(height: 16),
          Text('Location is needed for this trip', style: text.titleLarge),
          const SizedBox(height: 12),
          const Text(
            'Jhumka Gira Re records your path only while a trip is active, '
            'with a notification you can always see. Your path lets the app '
            'ask "Still have everything?" when you leave a place and narrow '
            'down where an item went missing. It keeps working with the '
            'screen locked, so you do not need to keep the app open.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          switch (access) {
            LocationAccess.permanentlyDenied => FilledButton(
              onPressed: onOpenSettings,
              child: const Text('Open settings'),
            ),
            LocationAccess.servicesOff => const Text(
              'Turn on location services in quick settings, then come back.',
              textAlign: TextAlign.center,
            ),
            _ => FilledButton(
              onPressed: onAllow,
              child: const Text('Allow location'),
            ),
          },
        ],
      ),
    );
  }
}
