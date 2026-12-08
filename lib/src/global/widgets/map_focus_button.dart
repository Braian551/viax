import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_colors.dart';

class MapFocusButton extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final String tooltip;
  final double size;

  const MapFocusButton({
    super.key,
    required this.onTap,
    this.icon = Icons.my_location_rounded,
    this.tooltip = 'Enfocar mapa',
    this.size = 46,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final buttonRadius = size / 2;
    final iconSize = size * 0.46;

    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(buttonRadius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Material(
              color: isDark
                  ? colorScheme.surface.withValues(alpha: 0.76)
                  : colorScheme.surface.withValues(alpha: 0.88),
              child: InkWell(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onTap();
                },
                borderRadius: BorderRadius.circular(buttonRadius),
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isDark
                          ? colorScheme.outlineVariant.withValues(alpha: 0.24)
                          : colorScheme.outlineVariant.withValues(alpha: 0.38),
                    ),
                    boxShadow: [
                      // Reducir el contraste evita que el control robe protagonismo al mapa.
                      BoxShadow(
                        color: colorScheme.shadow.withValues(
                          alpha: isDark ? 0.18 : 0.12,
                        ),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    icon,
                    color: AppColors.primary.withValues(
                      alpha: isDark ? 0.92 : 0.82,
                    ),
                    size: iconSize,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}