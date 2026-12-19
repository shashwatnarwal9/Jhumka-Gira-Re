import 'package:flutter/material.dart';
import 'package:jhumka_gira_re/presentation/theme.dart';
import 'package:jhumka_gira_re/presentation/widgets/motion.dart';

/// Always-visible tracking indicator on the trip screen (NFR-6, BR-1); a
/// radar ring pulses when tracking starts.
class TrackingPill extends StatelessWidget {
  const TrackingPill({required this.tracking, super.key});

  final bool tracking;

  @override
  Widget build(BuildContext context) {
    final color = tracking ? AppColors.primary : AppColors.outline;
    return Semantics(
      label: tracking ? 'Location tracking is on' : 'Location tracking is off',
      child: RadarPulse(
        active: tracking,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const ShapeDecoration(
            color: Colors.white,
            shape: StadiumBorder(
              side: BorderSide(color: AppColors.border),
            ),
            shadows: [
              BoxShadow(color: Color(0x1FC43B70), blurRadius: 8),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                tracking ? Icons.my_location : Icons.location_disabled,
                color: color,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                tracking ? 'Tracking on' : 'Tracking off',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
