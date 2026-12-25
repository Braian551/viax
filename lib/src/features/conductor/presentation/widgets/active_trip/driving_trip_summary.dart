import 'package:flutter/material.dart';
import 'package:viax/src/theme/app_colors.dart';

/// Información esencial visible mientras el conductor usa la vista despejada.
class DrivingTripSummary extends StatelessWidget {
  final bool toPickup;
  final bool waiting;
  final double? remainingMeters;
  final int? remainingMinutes;
  final double? speedKmh;
  final int unreadCount;
  final String? maneuverInstruction;
  final double? maneuverMeters;
  final String? maneuverModifier;
  final bool isDark;
  final VoidCallback onMessage;

  const DrivingTripSummary({
    super.key,
    required this.toPickup,
    required this.waiting,
    required this.remainingMeters,
    required this.remainingMinutes,
    required this.speedKmh,
    required this.unreadCount,
    required this.isDark,
    this.maneuverInstruction,
    this.maneuverMeters,
    this.maneuverModifier,
    required this.onMessage,
  });

  String? get _distanceText {
    final meters = remainingMeters;
    if (meters == null || !meters.isFinite || meters < 0) return null;
    return meters < 1000
        ? '${meters.round()} m'
        : '${(meters / 1000).toStringAsFixed(1)} km';
  }

  @override
  Widget build(BuildContext context) {
    final instruction = maneuverInstruction?.trim();
    final meters = maneuverMeters;
    final showManeuver =
        !waiting &&
        instruction != null &&
        instruction.isNotEmpty &&
        meters != null &&
        meters.isFinite &&
        meters >= 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSummary(),
        if (showManeuver) ...[
          const SizedBox(height: 8),
          Material(
            color: isDark ? AppColors.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(switch (maneuverModifier) {
                    'left' ||
                    'slight left' ||
                    'sharp left' => Icons.turn_left_rounded,
                    'right' ||
                    'slight right' ||
                    'sharp right' => Icons.turn_right_rounded,
                    'uturn' => Icons.u_turn_left_rounded,
                    'straight' => Icons.straight_rounded,
                    _ => Icons.navigation_rounded,
                  }, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'En ${meters < 1000 ? "${meters.round()} m" : "${(meters / 1000).toStringAsFixed(1)} km"} · $instruction',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF212121),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSummary() {
    final distance = _distanceText;
    final speed = speedKmh;
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    waiting
                        ? 'Recogida'
                        : toPickup
                        ? 'Hacia la recogida'
                        : 'Hacia el destino',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (waiting)
                    const Text(
                      'Esperando al pasajero',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  else ...[
                    Semantics(
                      label: distance == null
                          ? 'Ruta no disponible'
                          : 'Distancia restante, $distance',
                      excludeSemantics: true,
                      child: Text(
                        distance ?? 'Sin ruta',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (remainingMinutes != null ||
                        (speed != null && speed.isFinite)) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 14,
                        runSpacing: 4,
                        children: [
                          if (remainingMinutes != null)
                            _Metric(
                              icon: Icons.schedule_rounded,
                              label: '$remainingMinutes min',
                              semanticLabel:
                                  'Tiempo estimado, $remainingMinutes minutos',
                            ),
                          if (speed != null && speed.isFinite)
                            _Metric(
                              icon: Icons.speed_rounded,
                              label: '${speed.round()} km/h',
                              semanticLabel:
                                  'Velocidad, ${speed.round()} kilómetros por hora',
                            ),
                        ],
                      ),
                    ],
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Tooltip(
              message: unreadCount > 0
                  ? 'Mensajes sin leer, $unreadCount'
                  : 'Mensajes',
              child: Semantics(
                button: true,
                label: unreadCount > 0
                    ? 'Abrir chat, $unreadCount mensajes sin leer'
                    : 'Abrir chat',
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: onMessage,
                        child: const SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            Icons.message_rounded,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                    if (unreadCount > 0)
                      Positioned(
                        right: -5,
                        top: -5,
                        child: ExcludeSemantics(
                          child: Container(
                            constraints: const BoxConstraints(
                              minWidth: 20,
                              minHeight: 20,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.error,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              unreadCount > 99 ? '99+' : '$unreadCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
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

class _Metric extends StatelessWidget {
  final IconData icon;
  final String label;
  final String semanticLabel;

  const _Metric({
    required this.icon,
    required this.label,
    required this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 17),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
