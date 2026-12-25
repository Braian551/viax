import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:viax/src/theme/app_colors.dart';

/// Botón flotante simple con soporte para estado activo.
///
/// Usado para controles del mapa y acciones secundarias.
class FloatingButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool isDark;
  final double size;
  final bool isActive;
  final Color? activeColor;
  final bool accentWhenInactive;

  const FloatingButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.isDark,
    this.size = 48,
    this.isActive = false,
    this.activeColor,
    this.accentWhenInactive = false,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveActiveColor = activeColor ?? AppColors.primary;
    final background = isActive
        ? effectiveActiveColor
        : (isDark ? AppColors.darkCard : Colors.white);
    final iconColor = isActive
        ? Colors.white
        : accentWhenInactive
        ? effectiveActiveColor
        : (isDark ? Colors.white : const Color(0xFF616161));

    return Material(
      color: background,
      elevation: 3,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: isActive || accentWhenInactive
            ? BorderSide(color: effectiveActiveColor, width: 1.5)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: iconColor, size: 22),
        ),
      ),
    );
  }
}
