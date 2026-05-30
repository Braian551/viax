import 'package:flutter/material.dart';

class TripPreviewAnimatedMapBadge extends StatelessWidget {
  const TripPreviewAnimatedMapBadge({
    super.key,
    required this.animation,
    required this.entryOffset,
    required this.label,
    required this.emphasized,
  });

  final Animation<double> animation;
  final Offset entryOffset;
  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          // El badge anima su propia entrada para no depender de rebuilds del
          // screen completo mientras el mapa actualiza cámara o polilínea.
          final rawValue = animation.value.clamp(0.0, 1.0);
          final animationValue = Curves.easeOutBack.transform(rawValue);
          final opacityValue = Curves.easeOutCubic.transform(rawValue);

          return Opacity(
            opacity: opacityValue,
            child: Transform.translate(
              offset: Offset(
                entryOffset.dx * (1 - animationValue),
                entryOffset.dy * (1 - animationValue),
              ),
              child: Transform.scale(
                scale: 0.92 + (0.08 * animationValue),
                child: TripPreviewMapBadge(
                  label: label,
                  emphasized: emphasized,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class TripPreviewMapBadge extends StatelessWidget {
  const TripPreviewMapBadge({
    super.key,
    required this.label,
    required this.emphasized,
  });

  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final backgroundColor = emphasized
        ? colorScheme.primaryContainer.withValues(alpha: isDark ? 0.90 : 0.96)
        : colorScheme.surface.withValues(alpha: isDark ? 0.94 : 0.98);
    final foregroundColor = emphasized
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurface;
    final borderColor = emphasized
        ? colorScheme.primary.withValues(alpha: isDark ? 0.34 : 0.22)
        : colorScheme.outlineVariant.withValues(alpha: isDark ? 0.34 : 0.42);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 156),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: colorScheme.shadow.withValues(alpha: isDark ? 0.20 : 0.10),
              blurRadius: emphasized ? 14 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              // El texto cambia con un deslizamiento corto para evitar saltos
              // bruscos cuando pasa de nombre a ETA o llegada.
              final offsetAnimation = Tween<Offset>(
                begin: const Offset(0, 0.18),
                end: Offset.zero,
              ).animate(animation);

              return FadeTransition(
                opacity: animation,
                child: SlideTransition(position: offsetAnimation, child: child),
              );
            },
            child: Text(
              label,
              key: ValueKey<String>(label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
