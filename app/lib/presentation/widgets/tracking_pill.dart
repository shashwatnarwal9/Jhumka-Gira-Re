import 'package:flutter/material.dart';

/// Always-visible tracking indicator on the trip screen (NFR-6, BR-1).
class TrackingPill extends StatelessWidget {
  const TrackingPill({required this.tracking, super.key});

  final bool tracking;

  @override
  Widget build(BuildContext context) {
    final color = tracking ? Colors.green.shade700 : Colors.grey.shade700;
    return Semantics(
      label: tracking ? 'Location tracking is on' : 'Location tracking is off',
      child: Chip(
        avatar: Icon(
          tracking ? Icons.my_location : Icons.location_disabled,
          color: Colors.white,
          size: 18,
        ),
        label: Text(tracking ? 'Tracking on' : 'Tracking off'),
        labelStyle: const TextStyle(color: Colors.white),
        backgroundColor: color,
        side: BorderSide.none,
      ),
    );
  }
}
