import 'package:flutter/material.dart';

import '../../../../../global/models/simple_location.dart';

class TripPreviewTopOverlay extends StatelessWidget {
  const TripPreviewTopOverlay({
    super.key,
    required this.slideAnimation,
    required this.fadeAnimation,
    required this.isDark,
    required this.origin,
    required this.destination,
    required this.onBack,
    required this.onChangeTap,
  });

  final Animation<Offset> slideAnimation;
  final Animation<double> fadeAnimation;
  final bool isDark;
  final SimpleLocation origin;
  final SimpleLocation destination;
  final VoidCallback onBack;
  final VoidCallback onChangeTap;

  @override
  Widget build(BuildContext context) {
    final maxCardWidth = MediaQuery.sizeOf(context).width * 0.74;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: SlideTransition(
          position: slideAnimation,
          child: FadeTransition(
            opacity: fadeAnimation,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _PreviewBackButton(onBack: onBack, isDark: isDark),
                  const SizedBox(width: 8),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxCardWidth),
                      child: _RouteSummaryCard(
                        isDark: isDark,
                        origin: origin,
                        destination: destination,
                        onChangeTap: onChangeTap,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewBackButton extends StatelessWidget {
  const _PreviewBackButton({required this.onBack, required this.isDark});

  final VoidCallback onBack;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: isDark
          ? colorScheme.surface.withValues(alpha: 0.95)
          : colorScheme.surface.withValues(alpha: 0.98),
      shape: CircleBorder(
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(
            alpha: isDark ? 0.24 : 0.42,
          ),
        ),
      ),
      elevation: isDark ? 4 : 3,
      child: InkWell(
        onTap: onBack,
        customBorder: const CircleBorder(),
        child: IconTheme(
          data: IconThemeData(
            color: isDark ? colorScheme.onSurface : colorScheme.primary,
          ),
          child: const SizedBox(
            width: 40,
            height: 40,
            child: Icon(Icons.arrow_back_ios_new_rounded, size: 16),
          ),
        ),
      ),
    );
  }
}

class _RouteSummaryCard extends StatelessWidget {
  const _RouteSummaryCard({
    required this.isDark,
    required this.origin,
    required this.destination,
    required this.onChangeTap,
  });

  final bool isDark;
  final SimpleLocation origin;
  final SimpleLocation destination;
  final VoidCallback onChangeTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surface.withValues(alpha: 0.95)
            : colorScheme.surface.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(
            alpha: isDark ? 0.18 : 0.28,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: colorScheme.shadow.withValues(alpha: isDark ? 0.14 : 0.07),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Agrupar ambas ubicaciones en una sola columna reduce altura sin perder contexto.
                _RouteRow(
                  icon: Icons.trip_origin_rounded,
                  iconColor: colorScheme.tertiary,
                  label: _bestLabel(origin),
                ),
                const SizedBox(height: 6),
                _RouteRow(
                  icon: Icons.flag_rounded,
                  iconColor: colorScheme.primary,
                  label: _bestLabel(destination),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Un único CTA simplifica el regreso al selector y deja listo el foco en destino.
          TextButton(
            onPressed: onChangeTap,
            style: TextButton.styleFrom(
              foregroundColor: colorScheme.primary,
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Cambiar',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _bestLabel(SimpleLocation location) {
    final display = location.displayName.trim();
    if (display.isNotEmpty) return display;
    return location.address.trim();
  }
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({
    required this.icon,
    required this.iconColor,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Icon(icon, size: 12, color: iconColor),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
        ),
      ],
    );
  }
}