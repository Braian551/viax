import 'package:flutter/material.dart';
import 'package:viax/src/global/services/mapbox_service.dart';
import 'package:viax/src/theme/app_colors.dart';

/// Carriles informados por Directions para la próxima maniobra.
class NavigationLaneGuidance extends StatelessWidget {
  final List<MapboxLane> lanes;

  const NavigationLaneGuidance({super.key, required this.lanes});

  static IconData _direction(String direction) => switch (direction) {
    'left' => Icons.turn_left_rounded,
    'sharp left' => Icons.turn_sharp_left_rounded,
    'slight left' => Icons.turn_slight_left_rounded,
    'right' => Icons.turn_right_rounded,
    'sharp right' => Icons.turn_sharp_right_rounded,
    'slight right' => Icons.turn_slight_right_rounded,
    'straight' => Icons.straight_rounded,
    'uturn' => Icons.u_turn_left_rounded,
    _ => Icons.more_horiz_rounded,
  };

  @override
  Widget build(BuildContext context) {
    if (lanes.isEmpty || !lanes.any((lane) => lane.indications.isNotEmpty)) {
      return const SizedBox.shrink();
    }
    final hasPreferred = lanes.any((lane) => lane.active && lane.valid);
    return Semantics(
      label: 'Asistencia de carriles',
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (final lane in lanes)
              Semantics(
                label: 'Carril ${lane.active && lane.valid ? "recomendado" : lane.valid ? "permitido" : "no permitido"}: ${lane.indications.join(", ")}',
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final direction in [
                        if (lane.valid && lane.validIndication != null)
                          lane.validIndication!
                        else
                          ...lane.indications,
                      ])
                        Icon(
                          _direction(direction),
                          size: 24,
                          color: (hasPreferred ? lane.active && lane.valid : lane.valid)
                              ? Colors.white
                              : const Color(0xFFB3D8F7),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
