import 'package:flutter/material.dart';

import '../../../../../global/models/simple_location.dart';
import '../../../../../theme/app_colors.dart';

class TripPreviewTopOverlay extends StatelessWidget {
  const TripPreviewTopOverlay({
    super.key,
    required this.slideAnimation,
    required this.fadeAnimation,
    required this.isDark,
    required this.origin,
    required this.destination,
    required this.onBack,
    required this.onOriginTap,
    required this.onDestinationTap,
  });

  final Animation<Offset> slideAnimation;
  final Animation<double> fadeAnimation;
  final bool isDark;
  final SimpleLocation origin;
  final SimpleLocation destination;
  final VoidCallback onBack;
  final VoidCallback onOriginTap;
  final VoidCallback onDestinationTap;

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
                crossAxisAlignment: CrossAxisAlignment.start,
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
                        onOriginTap: onOriginTap,
                        onDestinationTap: onDestinationTap,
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
            color: isDark ? colorScheme.onSurface : AppColors.primary,
          ),
          child: const SizedBox(
            width: 42,
            height: 42,
            child: Icon(Icons.arrow_back_ios_new_rounded, size: 17),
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
    required this.onOriginTap,
    required this.onDestinationTap,
  });

  final bool isDark;
  final SimpleLocation origin;
  final SimpleLocation destination;
  final VoidCallback onOriginTap;
  final VoidCallback onDestinationTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? colorScheme.surface.withValues(alpha: 0.95)
            : colorScheme.surface.withValues(alpha: 0.98),
        borderRadius: BorderRadius.circular(18),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Compactar el card y limitar su ancho lo acerca al patrón ligero del preview de referencia.
          _RouteRow(
            icon: Icons.trip_origin_rounded,
            iconColor: Colors.orangeAccent,
            label: _bestLabel(origin),
            isDark: isDark,
            onEdit: onOriginTap,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 18),
            child: Divider(
              height: 8,
              thickness: 1,
              color: colorScheme.outlineVariant.withValues(
                alpha: isDark ? 0.14 : 0.22,
              ),
            ),
          ),
          _RouteRow(
            icon: Icons.flag_rounded,
            iconColor: AppColors.primary,
            label: _bestLabel(destination),
            isDark: isDark,
            onEdit: onDestinationTap,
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
    required this.isDark,
    required this.onEdit,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final bool isDark;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      children: [
        Icon(icon, size: 14, color: iconColor),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          onPressed: onEdit,
          tooltip: 'Editar ubicación',
          visualDensity: VisualDensity.compact,
          iconSize: 15,
          splashRadius: 16,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          color: colorScheme.onSurface.withValues(alpha: isDark ? 0.62 : 0.48),
          icon: const Icon(Icons.edit_outlined),
        ),
      ],
    );
  }
}