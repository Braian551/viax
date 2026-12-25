import 'package:flutter/material.dart';
import 'package:viax/src/theme/app_colors.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_preferences.dart';

/// Velocidad GPS y límite publicado cuando Directions lo proporciona.
class SpeedIndicator extends StatelessWidget {
  final double currentSpeed;
  final bool isDark;
  final double? speedLimit;
  final bool showLimit;
  final bool speedAlerts;
  final DriverSpeedUnit unit;

  const SpeedIndicator({
    super.key,
    required this.currentSpeed,
    required this.isDark,
    this.speedLimit,
    this.showLimit = true,
    this.speedAlerts = true,
    this.unit = DriverSpeedUnit.kmh,
  });

  @override
  Widget build(BuildContext context) {
    final speed = currentSpeed.isFinite && currentSpeed > 0 ? currentSpeed : 0.0;
    final rawLimit = speedLimit;
    final limit = rawLimit != null && rawLimit.isFinite && rawLimit > 0
        ? rawLimit : null;
    final displaySpeed = (speed * unit.fromKmh).round();
    final exceeded = speedAlerts && limit != null && speed > limit + 3;
    return Semantics(
      label:
          'Velocidad $displaySpeed ${unit.label}'
          '${!showLimit || limit == null ? "" : ", límite ${(limit * unit.fromKmh).round()}"}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? Colors.black54 : Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$displaySpeed',
                  style: TextStyle(
                    color: exceeded
                        ? Colors.red
                        : isDark
                        ? Colors.white
                        : AppColors.primary,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  unit.label,
                  style: TextStyle(
                    color: isDark ? Colors.white70 : Colors.grey[600],
                    fontSize: 10,
                  ),
                ),
              ],
            ),
            if (showLimit && limit != null) ...[
              const SizedBox(width: 8),
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.red, width: 3),
                ),
                child: Text(
                  '${(limit * unit.fromKmh).round()}',
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
