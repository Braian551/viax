import 'package:flutter/material.dart';
import 'package:viax/src/global/services/mapbox_service.dart';
import 'package:viax/src/theme/app_colors.dart';

/// Próxima maniobra y carriles proporcionados por Directions.
class NavigationCard extends StatelessWidget {
  final String distanceText;
  final bool toPickup;
  final bool hasLocation;
  final String? instruction;
  final String? modifier;
  final String? maneuver;
  final String? roadReference;
  final String? roadName;
  final List<MapboxLane> lanes;

  const NavigationCard({
    super.key,
    required this.distanceText,
    required this.toPickup,
    this.hasLocation = true,
    this.instruction,
    this.modifier,
    this.maneuver,
    this.roadReference,
    this.roadName,
    this.lanes = const [],
  });

  static IconData directionIcon(String? direction, [String? type]) {
    if (type == 'roundabout' || type == 'rotary' || type == 'roundabout turn') {
      return Icons.roundabout_right_rounded;
    }
    if (type == 'merge' || type == 'on ramp' || type == 'off ramp') {
      return Icons.merge_rounded;
    }
    return switch (direction) {
      'left' || 'sharp left' || 'slight left' => Icons.turn_left_rounded,
      'right' || 'sharp right' || 'slight right' => Icons.turn_right_rounded,
      'uturn' => Icons.u_turn_left_rounded,
      'straight' => Icons.straight_rounded,
      _ => Icons.place_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  directionIcon(modifier, maneuver),
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      hasLocation ? distanceText : 'Sin GPS',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (roadName != null && roadName!.trim().isNotEmpty)
                      Text(
                        roadName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    Text(
                      [
                        if (roadReference != null && roadReference!.isNotEmpty)
                          roadReference!,
                        instruction ??
                            (toPickup
                                ? 'hacia el punto de recogida'
                                : 'hacia el destino'),
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (lanes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final lane in lanes)
                  Semantics(
                    label:
                        'Carril ${lane.valid ? "permitido" : "no recomendado"}: ${lane.indications.join(", ")}',
                    child: ExcludeSemantics(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: lane.valid
                              ? Colors.white.withValues(alpha: 0.18)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final direction in [
                              if (lane.validIndication != null)
                                lane.validIndication!
                              else
                                ...lane.indications,
                            ])
                              Icon(
                                directionIcon(direction),
                                size: 22,
                                color: lane.valid
                                    ? Colors.white
                                    : Colors.white38,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
