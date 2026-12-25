import 'package:flutter/material.dart';
import '../../../../../theme/app_colors.dart';

/// Información de ruta con icono y línea conectora
/// Muestra origen y destino de manera visual
class TripRouteInfo extends StatelessWidget {
  final String? origin;
  final String? destination;
  final bool showConnector;

  const TripRouteInfo({
    super.key,
    this.origin,
    this.destination,
    this.showConnector = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : AppColors.lightTextPrimary;

    return Column(
      children: [
        _RoutePoint(
          icon: Icons.location_on_rounded,
          iconColor: AppColors.success,
          text: origin ?? 'Punto de recogida',
          textColor: textColor,
          connectToNext: showConnector,
          connectorColor: isDark
              ? AppColors.darkTextSecondary
              : const Color(0xFF9E9E9E),
        ),
        if (!showConnector) const SizedBox(height: 12),
        _RoutePoint(
          icon: Icons.flag_rounded,
          iconColor: AppColors.error,
          text: destination ?? 'Destino',
          textColor: textColor,
        ),
      ],
    );
  }
}

class _RoutePoint extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String text;
  final Color textColor;
  final bool connectToNext;
  final Color? connectorColor;

  const _RoutePoint({
    required this.icon,
    required this.iconColor,
    required this.text,
    required this.textColor,
    this.connectToNext = false,
    this.connectorColor,
  });

  @override
  Widget build(BuildContext context) {
    final point = Row(
      crossAxisAlignment: connectToNext
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.start,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Icon(icon, color: iconColor, size: 20),
            ),
            if (connectToNext)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: SizedBox(
                    width: 2,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: connectorColor,
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 2, bottom: connectToNext ? 12 : 0),
            child: Text(
              text,
              style: TextStyle(
                color: textColor,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );

    // La línea se ajusta a la altura de la dirección de origen.
    return connectToNext ? IntrinsicHeight(child: point) : point;
  }
}
