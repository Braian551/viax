import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../../../../../theme/app_colors.dart';
import '../../../domain/models/trip_models.dart';
import 'trip_price_formatter.dart';
import '../../../domain/models/company_vehicle_models.dart';
import 'package:viax/src/features/company/presentation/widgets/company_logo.dart';

class TripVehicleBottomSheet extends StatelessWidget {
  const TripVehicleBottomSheet({
    super.key,
    required this.controller,
    required this.slideAnimation,
    required this.isDark,
    required this.vehicles,
    required this.vehicleQuotes,
    required this.selectedVehicleType,
    required this.selectedQuote,
    required this.selectedVehicleName,
    required this.onVehicleTap,
    required this.onConfirm,
    required this.currentSheetSize,
    this.companiesPerVehicle = const {},
    this.selectedCompanyIds = const {},
    this.onCompanyChanged,
    this.onOpenCompanyPicker,
    this.noVehiclesAvailable = false,
    this.noVehiclesMessage,
    this.onRetryAvailability,
    this.isLoading = false,
    this.lockDrag = false,
    this.modeLabel,
    this.navigationActionLabel,
    this.onNavigationTap,
  });

  final DraggableScrollableController controller;
  final Animation<Offset> slideAnimation;
  final bool isDark;
  final List<VehicleInfo> vehicles;
  final Map<String, TripQuote> vehicleQuotes;
  final String selectedVehicleType;
  final TripQuote? selectedQuote;
  final String selectedVehicleName;
  final void Function(VehicleInfo vehicle, TripQuote? quote, bool isSelected)
  onVehicleTap;
  final VoidCallback onConfirm;
  final double currentSheetSize;

  // Datos del selector de empresa.
  final Map<String, List<CompanyVehicleOption>> companiesPerVehicle;
  final Map<String, int> selectedCompanyIds;
  final Function(String, int)? onCompanyChanged;
  final Function(String, List<CompanyVehicleOption>)? onOpenCompanyPicker;

  // Estado del listado.
  final bool noVehiclesAvailable;
  final String? noVehiclesMessage;
  final VoidCallback? onRetryAvailability;
  final bool isLoading;
  final bool lockDrag;
  final String? modeLabel;
  final String? navigationActionLabel;
  final VoidCallback? onNavigationTap;

  static const double collapsedSheetSize = 0.30;
  static const double middleSheetSize = 0.56;
  static const double expandedSheetSize = 0.84;
  static const double compactModeThreshold = 0.34;
  static const List<double> sheetSnapAnchors = <double>[
    collapsedSheetSize,
    middleSheetSize,
    expandedSheetSize,
  ];

  static double nearestSheetAnchor(double size) {
    var bestAnchor = sheetSnapAnchors.first;
    var bestDistance = (size - bestAnchor).abs();

    for (final anchor in sheetSnapAnchors.skip(1)) {
      final distance = (size - anchor).abs();
      if (distance < bestDistance) {
        bestAnchor = anchor;
        bestDistance = distance;
      }
    }

    return bestAnchor;
  }

  static double snapTargetForGesture({
    required double currentSize,
    required double velocity,
  }) {
    const flingThreshold = 220.0;

    if (velocity.abs() < flingThreshold) {
      return nearestSheetAnchor(currentSize);
    }

    if (velocity < 0) {
      for (final anchor in sheetSnapAnchors) {
        if (anchor > currentSize + 0.01) {
          return anchor;
        }
      }
      return expandedSheetSize;
    }

    for (final anchor in sheetSnapAnchors.reversed) {
      if (anchor < currentSize - 0.01) {
        return anchor;
      }
    }
    return collapsedSheetSize;
  }

  static void expandFromTap(DraggableScrollableController controller) {
    if (!controller.isAttached) return;

    controller.animateTo(
      middleSheetSize,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  static void handleGestureDragUpdate({
    required DraggableScrollableController controller,
    required double? primaryDelta,
  }) {
    if (primaryDelta == null || !controller.isAttached) return;

    final delta = -primaryDelta / 340;
    final newSize = (controller.size + delta).clamp(
      collapsedSheetSize,
      expandedSheetSize,
    );
    controller.jumpTo(newSize);
  }

  static void handleGestureDragEnd({
    required DraggableScrollableController controller,
    required double velocity,
  }) {
    if (!controller.isAttached) return;

    final target = TripVehicleBottomSheet.snapTargetForGesture(
      currentSize: controller.size,
      velocity: velocity,
    );
    controller.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final selectedCardProgress = Curves.easeOutCubic.transform(
      ((currentSheetSize - collapsedSheetSize) /
              (expandedSheetSize - collapsedSheetSize))
          .clamp(0.0, 1.0)
          .toDouble(),
    );
    final listProgress =
        ((currentSheetSize - compactModeThreshold) /
                (expandedSheetSize - compactModeThreshold))
            .clamp(0.0, 1.0);
    final easedListProgress = Curves.easeOutCubic.transform(listProgress);
    final listRevealProgress = Curves.easeOutCubic.transform(
      ((currentSheetSize - compactModeThreshold) /
              (middleSheetSize - compactModeThreshold))
          .clamp(0.0, 1.0)
          .toDouble(),
    );
    final compactMode =
        currentSheetSize <= compactModeThreshold &&
        !isLoading &&
        !noVehiclesAvailable;

    return DraggableScrollableSheet(
      controller: controller,
      initialChildSize: middleSheetSize,
      minChildSize: lockDrag ? middleSheetSize : collapsedSheetSize,
      maxChildSize: lockDrag ? middleSheetSize : expandedSheetSize,
      snap: !lockDrag,
      snapSizes: lockDrag ? null : const <double>[middleSheetSize],
      snapAnimationDuration: const Duration(milliseconds: 240),
      builder: (context, scrollController) {
        return SlideTransition(
          position: slideAnimation,
          child: Container(
            decoration: BoxDecoration(
              color: isDark
                  ? colorScheme.surfaceContainerLow
                  : colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.1),
                  blurRadius: 20,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            child: Column(
              children: [
                _SheetGrabHeader(
                  controller: controller,
                  isDark: isDark,
                  lockDrag: lockDrag,
                  modeLabel: modeLabel,
                  navigationActionLabel: navigationActionLabel,
                  onNavigationTap: onNavigationTap,
                  title: isLoading
                      ? 'Cargando opciones de viaje'
                      : noVehiclesAvailable
                      ? (onRetryAvailability == null
                            ? 'Sin vehículos disponibles'
                            : 'Disponibilidad sin confirmar')
                      : compactMode
                      ? 'Viaje seleccionado'
                      : 'Elige tu viaje',
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInOutCubic,
                    layoutBuilder: (currentChild, previousChildren) {
                      // Mantener el hijo saliente dentro del stack evita que
                      // el layout pierda constraints cuando el drag cruza el
                      // umbral entre la lista completa y el modo compacto.
                      final stackedChildren = <Widget>[
                        if (previousChildren.isNotEmpty)
                          Positioned.fill(
                            child: IgnorePointer(child: previousChildren.last),
                          ),
                        if (currentChild != null)
                          Positioned.fill(child: currentChild),
                      ];

                      return ClipRect(
                        child: Stack(
                          fit: StackFit.expand,
                          children: stackedChildren.isEmpty
                              ? const <Widget>[SizedBox.shrink()]
                              : stackedChildren,
                        ),
                      );
                    },
                    transitionBuilder: (child, animation) {
                      // AnimatedSwitcher ya entrega una animación curvada;
                      // aquí solo normalizamos el rango antes de derivar
                      // opacidad y desplazamiento para no disparar asserts.
                      return AnimatedBuilder(
                        animation: animation,
                        child: child,
                        builder: (context, animatedChild) {
                          final safeProgress = animation.value
                              .clamp(0.0, 1.0)
                              .toDouble();

                          return Opacity(
                            opacity: safeProgress,
                            child: Transform.translate(
                              offset: Offset(0, 12 * (1 - safeProgress)),
                              child: Transform.scale(
                                scale: 0.975 + (0.025 * safeProgress),
                                alignment: Alignment.topCenter,
                                child: animatedChild,
                              ),
                            ),
                          );
                        },
                      );
                    },
                    child: isLoading
                        ? _SheetBodySlot(
                            key: const ValueKey<String>('trip-preview-loading'),
                            // Reusar el mismo scroll del sheet mantiene el
                            // shimmer visible y evita que el drag pierda su
                            // acople mientras se refrescan las opciones.
                            child: _VehicleLoadingList(
                              isDark: isDark,
                              scrollController: scrollController,
                            ),
                          )
                        : noVehiclesAvailable
                        ? _SheetBodySlot(
                            key: const ValueKey<String>('trip-preview-empty'),
                            child: _buildNoVehiclesState(),
                          )
                        : _SheetBodySlot(
                            key: const ValueKey<String>(
                              'trip-preview-selection-body',
                            ),
                            child: _VehicleSelectionList(
                              controller: controller,
                              scrollController: scrollController,
                              isDark: isDark,
                              vehicles: vehicles,
                              vehicleQuotes: vehicleQuotes,
                              selectedVehicleType: selectedVehicleType,
                              compactMode: compactMode,
                              selectedCardProgress: selectedCardProgress,
                              listProgress: easedListProgress,
                              listRevealProgress: listRevealProgress,
                              onVehicleTap: onVehicleTap,
                              companiesPerVehicle: companiesPerVehicle,
                              selectedCompanyIds: selectedCompanyIds,
                              onOpenCompanyPicker: onOpenCompanyPicker,
                            ),
                          ),
                  ),
                ),
                if (isLoading)
                  _ConfirmBarSkeleton(isDark: isDark)
                else if (!noVehiclesAvailable)
                  _ConfirmBar(
                    isDark: isDark,
                    quote: selectedQuote,
                    vehicleName: selectedVehicleName,
                    onConfirm: onConfirm,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNoVehiclesState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.orange.withValues(alpha: 0.15)
                  : Colors.orange.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.car_crash_outlined,
              size: 40,
              color: Colors.orange.shade700,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            noVehiclesMessage ?? 'Sin conductores cerca',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 16),
          if (onRetryAvailability != null)
            TextButton(
              onPressed: onRetryAvailability,
              child: const Text('Reintentar'),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lightbulb_outline,
                    size: 16,
                    color: Colors.amber.shade600,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Intenta cambiar el punto de origen',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SheetGrabHeader extends StatelessWidget {
  const _SheetGrabHeader({
    required this.controller,
    required this.isDark,
    required this.lockDrag,
    this.modeLabel,
    this.navigationActionLabel,
    this.onNavigationTap,
    required this.title,
  });

  final DraggableScrollableController controller;
  final bool isDark;
  final bool lockDrag;
  final String? modeLabel;
  final String? navigationActionLabel;
  final VoidCallback? onNavigationTap;
  final String title;

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark ? Colors.white : Colors.black87;

    // La cabecera completa actúa como zona de agarre para que el usuario no
    // tenga que acertar únicamente a la barra central.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (lockDrag) return;
        try {
          final currentAnchor = TripVehicleBottomSheet.nearestSheetAnchor(
            controller.size,
          );
          final target = switch (currentAnchor) {
            TripVehicleBottomSheet.collapsedSheetSize =>
              TripVehicleBottomSheet.middleSheetSize,
            TripVehicleBottomSheet.middleSheetSize =>
              TripVehicleBottomSheet.expandedSheetSize,
            _ => TripVehicleBottomSheet.middleSheetSize,
          };
          if (!controller.isAttached) return;
          controller.animateTo(
            target,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          );
        } catch (e) {
          // Ignorar si el controlador todavía no está listo.
        }
      },
      onVerticalDragUpdate: (details) {
        if (lockDrag) return;
        try {
          TripVehicleBottomSheet.handleGestureDragUpdate(
            controller: controller,
            primaryDelta: details.primaryDelta,
          );
        } catch (e) {
          // Ignorar si el controlador todavía no está listo.
        }
      },
      onVerticalDragEnd: (details) {
        if (lockDrag) return;
        try {
          TripVehicleBottomSheet.handleGestureDragEnd(
            controller: controller,
            velocity: details.primaryVelocity ?? 0,
          );
        } catch (e) {
          // Ignorar si el controlador todavía no está listo.
        }
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 46,
                height: 5,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: isDark ? Colors.white24 : Colors.black12,
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (modeLabel != null || onNavigationTap != null) ...[
              Row(
                children: [
                  if (modeLabel != null)
                    Expanded(
                      child: Text(
                        modeLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  if (onNavigationTap != null) ...[
                    const SizedBox(width: 10),
                    _SheetNavigationButton(
                      label: navigationActionLabel ?? 'Navegar',
                      onTap: onNavigationTap!,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
            ],
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: titleColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetNavigationButton extends StatelessWidget {
  const _SheetNavigationButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.navigation_rounded,
                color: Colors.white,
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VehicleLoadingList extends StatelessWidget {
  final bool isDark;
  final ScrollController scrollController;

  const _VehicleLoadingList({
    required this.isDark,
    required this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _SheetShimmerPalette.of(context, isDark: isDark);

    return Shimmer.fromColors(
      baseColor: palette.baseColor,
      highlightColor: palette.highlightColor,
      period: const Duration(milliseconds: 1400),
      child: ListView.separated(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
        itemCount: 4,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) =>
            _VehicleLoadingItem(palette: palette, isSelected: index == 0),
      ),
    );
  }
}

class _VehicleLoadingItem extends StatelessWidget {
  const _VehicleLoadingItem({required this.palette, required this.isSelected});

  final _SheetShimmerPalette palette;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final shadowColor = Colors.black.withValues(
      alpha: Theme.of(context).brightness == Brightness.dark ? 0.16 : 0.05,
    );

    return Container(
      padding: EdgeInsets.fromLTRB(14, 14, 14, isSelected ? 12 : 14),
      decoration: BoxDecoration(
        color: isSelected ? palette.selectedSurface : palette.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isSelected ? palette.selectedBorderColor : palette.borderColor,
          width: isSelected ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: shadowColor,
            blurRadius: isSelected ? 18 : 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _SkeletonBlock(width: 62, height: 48, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const _SkeletonBlock(
                          width: 86,
                          height: 16,
                          radius: 999,
                        ),
                        if (isSelected) ...[
                          const SizedBox(width: 8),
                          const _SkeletonBlock(
                            width: 16,
                            height: 16,
                            radius: 999,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    const _SkeletonBlock(
                      widthFactor: 0.88,
                      height: 11,
                      radius: 999,
                    ),
                    const SizedBox(height: 7),
                    _SkeletonBlock(
                      widthFactor: isSelected ? 0.56 : 0.72,
                      height: 10,
                      radius: 999,
                    ),
                    const SizedBox(height: 7),
                    _SkeletonBlock(
                      widthFactor: isSelected ? 0.42 : 0.54,
                      height: 10,
                      radius: 999,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _SkeletonBlock(
                    width: isSelected ? 84 : 72,
                    height: 20,
                    radius: 999,
                  ),
                  if (isSelected) ...[
                    const SizedBox(height: 8),
                    const _SkeletonBlock(width: 52, height: 10, radius: 999),
                  ],
                ],
              ),
            ],
          ),
          if (isSelected) ...[
            const SizedBox(height: 14),
            const _SkeletonBlock(widthFactor: 1, height: 1, radius: 1),
            const SizedBox(height: 12),
            // Replicar la fila de operador hace que la carga del estado
            // seleccionado se sienta consistente con la tarjeta real.
            Row(
              children: [
                const _SkeletonBlock(width: 72, height: 10, radius: 999),
                const SizedBox(width: 10),
                const _SkeletonBlock(width: 18, height: 18, radius: 999),
                const SizedBox(width: 8),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SkeletonBlock(
                        widthFactor: 0.42,
                        height: 12,
                        radius: 999,
                      ),
                      SizedBox(height: 6),
                      _SkeletonBlock(
                        widthFactor: 0.28,
                        height: 10,
                        radius: 999,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const _SkeletonBlock(width: 54, height: 12, radius: 999),
                const SizedBox(width: 6),
                const _SkeletonBlock(width: 12, height: 12, radius: 999),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SheetShimmerPalette {
  const _SheetShimmerPalette({
    required this.baseColor,
    required this.highlightColor,
    required this.cardSurface,
    required this.selectedSurface,
    required this.borderColor,
    required this.selectedBorderColor,
    required this.sheetSurface,
  });

  final Color baseColor;
  final Color highlightColor;
  final Color cardSurface;
  final Color selectedSurface;
  final Color borderColor;
  final Color selectedBorderColor;
  final Color sheetSurface;

  factory _SheetShimmerPalette.of(
    BuildContext context, {
    required bool isDark,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final sheetSurface = isDark
        ? colorScheme.surfaceContainerLow
        : colorScheme.surface;
    final cardSurfaceBase = isDark
        ? colorScheme.surfaceContainerHigh
        : colorScheme.surfaceContainerLow;
    final shimmerBase = Color.alphaBlend(
      colorScheme.onSurface.withValues(alpha: isDark ? 0.08 : 0.03),
      cardSurfaceBase,
    );
    final shimmerHighlight = Color.alphaBlend(
      colorScheme.onSurface.withValues(alpha: isDark ? 0.18 : 0.07),
      isDark ? colorScheme.surfaceBright : colorScheme.surfaceContainerLowest,
    );
    final elevatedCardSurface = Color.alphaBlend(
      colorScheme.onSurface.withValues(alpha: isDark ? 0.04 : 0.015),
      cardSurfaceBase,
    );

    return _SheetShimmerPalette(
      // En oscuro el shimmer necesita más separación tonal para no fundirse
      // con el fondo del panel durante los refrescos del drag.
      baseColor: shimmerBase,
      highlightColor: shimmerHighlight,
      cardSurface: elevatedCardSurface,
      selectedSurface: Color.alphaBlend(
        AppColors.primary.withValues(alpha: isDark ? 0.2 : 0.08),
        elevatedCardSurface,
      ),
      borderColor: colorScheme.outlineVariant.withValues(
        alpha: isDark ? 0.56 : 0.35,
      ),
      selectedBorderColor: AppColors.primary.withValues(
        alpha: isDark ? 0.82 : 0.9,
      ),
      sheetSurface: sheetSurface,
    );
  }
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({
    this.width,
    this.widthFactor,
    required this.height,
    this.radius = 12,
  });

  final double? width;
  final double? widthFactor;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    Widget block = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
    );

    if (width == null && widthFactor != null) {
      block = FractionallySizedBox(
        widthFactor: widthFactor,
        alignment: Alignment.centerLeft,
        child: block,
      );
    }

    return Align(alignment: Alignment.centerLeft, child: block);
  }
}

class _SheetBodySlot extends StatelessWidget {
  const _SheetBodySlot({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return child;
  }
}

class _VehicleSelectionList extends StatelessWidget {
  const _VehicleSelectionList({
    required this.controller,
    required this.scrollController,
    required this.isDark,
    required this.vehicles,
    required this.vehicleQuotes,
    required this.selectedVehicleType,
    required this.compactMode,
    required this.selectedCardProgress,
    required this.listProgress,
    required this.listRevealProgress,
    required this.onVehicleTap,
    required this.companiesPerVehicle,
    required this.selectedCompanyIds,
    this.onOpenCompanyPicker,
  });

  final DraggableScrollableController controller;
  final ScrollController scrollController;
  final bool isDark;
  final List<VehicleInfo> vehicles;
  final Map<String, TripQuote> vehicleQuotes;
  final String selectedVehicleType;
  final bool compactMode;
  final double selectedCardProgress;
  final double listProgress;
  final double listRevealProgress;
  final void Function(VehicleInfo vehicle, TripQuote? quote, bool isSelected)
  onVehicleTap;
  final Map<String, List<CompanyVehicleOption>> companiesPerVehicle;
  final Map<String, int> selectedCompanyIds;
  final Function(String, List<CompanyVehicleOption>)? onOpenCompanyPicker;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        4 + (6 * listProgress),
        16,
        8 + (10 * listProgress),
      ),
      itemCount: vehicles.length,
      itemBuilder: (context, index) {
        final vehicle = vehicles[index];
        final quote = vehicleQuotes[vehicle.type];
        final isSelected = vehicle.type == selectedVehicleType;
        final typeCompanies = companiesPerVehicle[vehicle.type] ?? [];
        final selectedCompanyId = selectedCompanyIds[vehicle.type];

        return _VehicleListItem(
          vehicle: vehicle,
          quote: quote,
          isSelected: isSelected,
          isDark: isDark,
          index: index,
          listProgress: isSelected ? selectedCardProgress : listProgress,
          itemRevealProgress: isSelected ? 1.0 : listRevealProgress,
          onTap: () {
            if (compactMode && isSelected) {
              TripVehicleBottomSheet.expandFromTap(controller);
              return;
            }

            onVehicleTap(vehicle, quote, isSelected);
          },
          companies: typeCompanies,
          selectedCompanyId: selectedCompanyId,
          onOpenPicker: () =>
              onOpenCompanyPicker?.call(vehicle.type, typeCompanies),
        );
      },
    );
  }
}

class _ConfirmBarSkeleton extends StatelessWidget {
  final bool isDark;

  const _ConfirmBarSkeleton({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final palette = _SheetShimmerPalette.of(context, isDark: isDark);
    final colorScheme = Theme.of(context).colorScheme;
    final bottomPadding = MediaQuery.of(context).padding.bottom + 12;

    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, bottomPadding),
      decoration: BoxDecoration(
        color: palette.sheetSurface,
        border: Border(
          top: BorderSide(
            color: colorScheme.outlineVariant.withValues(
              alpha: isDark ? 0.32 : 0.22,
            ),
            width: 1,
          ),
        ),
      ),
      child: Shimmer.fromColors(
        baseColor: palette.baseColor,
        highlightColor: palette.highlightColor,
        period: const Duration(milliseconds: 1400),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _SkeletonBlock(width: 74, height: 12, radius: 999),
                  const SizedBox(height: 8),
                  const _SkeletonBlock(width: 92, height: 18, radius: 999),
                  const SizedBox(height: 8),
                  const _SkeletonBlock(width: 58, height: 10, radius: 999),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Container(
              width: 168,
              height: 52,
              decoration: BoxDecoration(
                color: Color.alphaBlend(
                  AppColors.primary.withValues(alpha: isDark ? 0.18 : 0.1),
                  palette.sheetSurface,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: const Center(
                child: _SkeletonBlock(width: 94, height: 14, radius: 999),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehicleListItem extends StatelessWidget {
  const _VehicleListItem({
    required this.vehicle,
    required this.quote,
    required this.isSelected,
    required this.isDark,
    required this.index,
    required this.listProgress,
    this.itemRevealProgress = 1.0,
    required this.onTap,
    this.companies = const [],
    this.selectedCompanyId,
    this.onOpenPicker,
  });

  final VehicleInfo vehicle;
  final TripQuote? quote;
  final bool isSelected;
  final bool isDark;
  final int index;
  final double listProgress;
  final double itemRevealProgress;
  final VoidCallback onTap;
  final List<CompanyVehicleOption> companies;
  final int? selectedCompanyId;
  final VoidCallback? onOpenPicker;

  @override
  Widget build(BuildContext context) {
    final cardSpacing = 8 + (8 * listProgress);
    final cardPadding = 12 + (4 * listProgress);
    final imageWidth = 60 + (8 * listProgress);
    final imageHeight = 40 + (6 * listProgress);
    final titleSize = 15 + listProgress;
    final descriptionSize = 12 + (0.6 * listProgress);
    final metaSize = 11 + (0.4 * listProgress);
    final priceSize = 16 + listProgress;
    final selectionDetailSpacing = 12 + (4 * listProgress);
    final selectionDividerSpacing = 8 + (2 * listProgress);
    final selectedDetailProgress = isSelected
        ? Curves.easeOutCubic.transform(
            ((listProgress - 0.08) / 0.34).clamp(0.0, 1.0),
          )
        : 0.0;
    final selectedCompany = (companies.isNotEmpty && selectedCompanyId != null)
        ? companies.firstWhere(
            (c) => c.id == selectedCompanyId,
            orElse: () => companies.first,
          )
        : null;
    final suggestedCompany = companies.isNotEmpty ? companies.first : null;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 300 + (index * 60)),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        final safeReveal = itemRevealProgress.clamp(0.0, 1.0);
        final combinedProgress = (value * safeReveal).clamp(0.0, 1.0);

        return IgnorePointer(
          ignoring: safeReveal < 0.95,
          child: ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: safeReveal,
              child: Transform.translate(
                offset: Offset(0, 20 * (1 - combinedProgress)),
                child: Opacity(opacity: combinedProgress, child: child),
              ),
            ),
          ),
        );
      },
      child: Column(
        children: [
          GestureDetector(
            onTap: onTap,
            child: Container(
              margin: EdgeInsets.only(bottom: cardSpacing),
              padding: EdgeInsets.all(cardPadding),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: isSelected
                    ? (isDark
                          ? AppColors.primary.withValues(alpha: 0.15)
                          : AppColors.primary.withValues(alpha: 0.08))
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : Colors.grey.shade50),
                border: Border.all(
                  color: isSelected ? AppColors.primary : Colors.transparent,
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: imageWidth,
                        height: imageHeight,
                        child: Image.asset(
                          vehicle.imagePath,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return Icon(
                              vehicle.icon,
                              size: 32 + (4 * listProgress),
                              color: isDark ? Colors.white60 : Colors.black45,
                            );
                          },
                        ),
                      ),
                      SizedBox(width: 12 + (2 * listProgress)),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  vehicle.name,
                                  style: TextStyle(
                                    fontSize: titleSize,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                                if (isSelected) ...[
                                  SizedBox(width: 6 + listProgress),
                                  Icon(
                                    Icons.info_outline,
                                    size: 16 + listProgress,
                                    color: AppColors.primary.withValues(
                                      alpha: 0.7,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            SizedBox(height: 2 + listProgress),
                            Text(
                              quote != null
                                  ? '${quote!.formattedDuration} · ${vehicle.description}'
                                  : vehicle.description,
                              style: TextStyle(
                                fontSize: descriptionSize,
                                color: isDark ? Colors.white54 : Colors.black45,
                              ),
                            ),
                            if (quote?.pickupEtaMinutes != null)
                              Text(
                                'Recogida aprox. ${quote!.formattedPickupEta}',
                                style: TextStyle(
                                  fontSize: metaSize,
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.black54,
                                ),
                              ),
                            if (quote?.driverDistanceKm != null)
                              Text(
                                'Conductor a ${quote!.formattedDriverDistance}',
                                style: TextStyle(
                                  fontSize: metaSize,
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.black54,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (quote != null)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              formatCurrency(quote!.totalPrice),
                              style: TextStyle(
                                fontSize: priceSize,
                                fontWeight: FontWeight.w800,
                                color: isSelected
                                    ? AppColors.primary
                                    : (isDark ? Colors.white : Colors.black87),
                              ),
                            ),
                            if (quote!.surchargePercentage > 0)
                              Text(
                                _surchargeLabel(quote!),
                                style: TextStyle(
                                  fontSize: 10 + (0.4 * listProgress),
                                  color: Colors.orange,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            if (quote!.surgeMultiplier > 1.0)
                              Text(
                                _demandLabel(quote!),
                                style: TextStyle(
                                  fontSize: 10 + (0.4 * listProgress),
                                  color: Colors.orange,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),

                  // Bloque de empresa operadora.
                  if (isSelected)
                    ClipRect(
                      child: IgnorePointer(
                        ignoring: selectedDetailProgress < 0.9,
                        child: Align(
                          alignment: Alignment.topCenter,
                          heightFactor: selectedDetailProgress,
                          child: Opacity(
                            opacity: selectedDetailProgress,
                            child: Transform.translate(
                              offset: Offset(
                                0,
                                10 * (1 - selectedDetailProgress),
                              ),
                              child: Column(
                                children: [
                                  SizedBox(height: selectionDetailSpacing),
                                  Divider(
                                    height: 1,
                                    color: isDark
                                        ? Colors.white10
                                        : Colors.black.withValues(alpha: 0.05),
                                  ),
                                  SizedBox(height: selectionDividerSpacing),
                                  // El detalle de la empresa se despliega en
                                  // continuo para que el cambio de tamaño de la
                                  // tarjeta seleccionada no se sienta brusco.
                                  InkWell(
                                    onTap: companies.isNotEmpty
                                        ? onOpenPicker
                                        : null,
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        vertical: 4 + listProgress,
                                        horizontal: 4,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize
                                            .min, // Mantenerlo compacto.
                                        children: [
                                          Text(
                                            'Operado por:',
                                            style: TextStyle(
                                              fontSize:
                                                  12 + (0.4 * listProgress),
                                              color: isDark
                                                  ? Colors.white54
                                                  : Colors.black45,
                                            ),
                                          ),
                                          SizedBox(width: 8 + listProgress),
                                          if (selectedCompany == null)
                                            Icon(
                                              Icons.shuffle_rounded,
                                              size: 16 + listProgress,
                                              color: AppColors.primary,
                                            )
                                          else if (selectedCompany.logoUrl !=
                                                  null &&
                                              selectedCompany
                                                  .logoUrl!
                                                  .isNotEmpty)
                                            SizedBox(
                                              width: 20 + (2 * listProgress),
                                              height: 20 + (2 * listProgress),
                                              child: CompanyLogo(
                                                logoKey:
                                                    selectedCompany.logoUrl,
                                                nombreEmpresa:
                                                    selectedCompany.nombre,
                                                size: 20 + (2 * listProgress),
                                                fontSize: 10,
                                              ),
                                            )
                                          else
                                            Icon(
                                              Icons.business,
                                              size: 16 + listProgress,
                                              color: isDark
                                                  ? Colors.white70
                                                  : Colors.black54,
                                            ),

                                          SizedBox(width: 6 + listProgress),
                                          Text(
                                            selectedCompany?.nombre ??
                                                (quote?.isRandomEstimate ==
                                                            true &&
                                                        (quote?.randomCompanyCount ??
                                                                0) >
                                                            1
                                                    ? 'Al azar (promedio)'
                                                    : 'Al azar'),
                                            style: TextStyle(
                                              fontSize:
                                                  13 + (0.5 * listProgress),
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? Colors.white70
                                                  : Colors.black87,
                                            ),
                                          ),

                                          if (selectedCompany == null &&
                                              suggestedCompany != null) ...[
                                            SizedBox(width: 8 + listProgress),
                                            Flexible(
                                              child: Text(
                                                'Inicia por ${suggestedCompany.nombre}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize:
                                                      11 + (0.4 * listProgress),
                                                  color: isDark
                                                      ? Colors.white54
                                                      : Colors.black45,
                                                ),
                                              ),
                                            ),
                                          ],

                                          if (selectedCompany != null &&
                                              selectedCompany.calificacion >
                                                  0) ...[
                                            SizedBox(width: 8 + listProgress),
                                            Container(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 6 + listProgress,
                                                vertical:
                                                    2 + (0.5 * listProgress),
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(
                                                  0xFFFFB300,
                                                ), // Ámbar 600.
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: const Color(
                                                      0xFFFFB300,
                                                    ).withValues(alpha: 0.25),
                                                    blurRadius: 4,
                                                    offset: const Offset(0, 1),
                                                  ),
                                                ],
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.star_rounded,
                                                    size:
                                                        12 +
                                                        (0.4 * listProgress),
                                                    color: Colors.white,
                                                  ),
                                                  SizedBox(
                                                    width:
                                                        3 +
                                                        (0.3 * listProgress),
                                                  ),
                                                  Text(
                                                    selectedCompany.calificacion
                                                        .toStringAsFixed(1),
                                                    style: TextStyle(
                                                      fontSize:
                                                          11 +
                                                          (0.4 * listProgress),
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],

                                          if (companies.isNotEmpty) ...[
                                            const Spacer(),
                                            Text(
                                              'Cambiar',
                                              style: TextStyle(
                                                fontSize:
                                                    12 + (0.4 * listProgress),
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.primary,
                                              ),
                                            ),
                                            SizedBox(
                                              width: 2 + (0.3 * listProgress),
                                            ),
                                            Icon(
                                              Icons.keyboard_arrow_right,
                                              size: 16 + listProgress,
                                              color: AppColors.primary,
                                            ),
                                          ] else
                                            const Spacer(), // Solo llena el espacio restante.
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // El selector inline se removió para evitar duplicidad visual.
        ],
      ),
    );
  }

  String _surchargeLabel(TripQuote quote) {
    final period = quote.periodType.trim().toLowerCase();
    if (period.isEmpty || period == 'normal') {
      return '+${quote.surchargePercentage.toInt()}% recargos';
    }

    final normalized = period.replaceAll('+', ' + ');
    return '+${quote.surchargePercentage.toInt()}% $normalized';
  }

  String _demandLabel(TripQuote quote) {
    if (quote.surgeMultiplier >= 1.6) {
      return 'Alta demanda, pocos conductores disponibles';
    }
    if (quote.surgeMultiplier >= 1.3) {
      return 'Alta demanda en la zona';
    }
    if (quote.surgeMultiplier > 1.0) {
      return 'Demanda ligeramente alta';
    }
    return '';
  }
}

class _ConfirmBar extends StatelessWidget {
  const _ConfirmBar({
    required this.isDark,
    required this.quote,
    required this.vehicleName,
    required this.onConfirm,
  });

  final bool isDark;
  final TripQuote? quote;
  final String vehicleName;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom + 12;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 10, 16, bottomPadding),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white10
                : Colors.black.withValues(alpha: 0.05),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  vehicleName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                if (quote != null)
                  Text(
                    quote!.formattedTotal,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.white54 : Colors.black45,
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: onConfirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 28),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'Confirmar $vehicleName',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
