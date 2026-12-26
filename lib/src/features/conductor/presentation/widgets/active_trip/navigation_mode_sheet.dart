import 'package:flutter/material.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';
import 'package:viax/src/theme/app_colors.dart';

/// Selector de perspectiva del mapa de conducción.
class NavigationModeSheet extends StatelessWidget {
  const NavigationModeSheet({super.key, required this.selected});

  final DriverNavigationMode selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Vista del mapa',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              _option(
                context,
                DriverNavigationMode.twoD,
                Icons.map_outlined,
                '2D',
                'Vista superior clásica',
              ),
              _option(
                context,
                DriverNavigationMode.navigation,
                Icons.navigation_outlined,
                '2.5D',
                'Navegación optimizada',
                recommended: true,
              ),
              _option(
                context,
                DriverNavigationMode.threeD,
                Icons.view_in_ar_outlined,
                '3D',
                'Perspectiva inclinada de la vía',
              ),
              _option(
                context,
                DriverNavigationMode.super3D,
                Icons.view_in_ar_outlined,
                'Super 3D',
                'Edificios y perspectiva inmersiva',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _option(
    BuildContext context,
    DriverNavigationMode mode,
    IconData icon,
    String title,
    String description, {
    bool recommended = false,
  }) {
    final selectedMode = selected == mode;
    final theme = Theme.of(context);
    return Semantics(
      selected: selectedMode,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        leading: Icon(
          icon,
          color: selectedMode
              ? AppColors.primary
              : theme.colorScheme.onSurfaceVariant,
        ),
        title: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (recommended)
              Text(
                'Recomendado',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        subtitle: Text(description),
        trailing: selectedMode
            ? const Icon(Icons.check_circle, color: AppColors.primary)
            : null,
        onTap: () => Navigator.of(context).pop(mode),
      ),
    );
  }
}
