import 'package:flutter/material.dart';

import '../../../../../theme/app_colors.dart';

/// Datos de un filtro del historial.
class TripFilter {
  final String id;
  final String label;
  final IconData icon;

  const TripFilter({required this.id, required this.label, required this.icon});
}

/// Filtros horizontales del historial de viajes.
class TripHistoryFilters extends StatefulWidget {
  final String selectedFilter;
  final ValueChanged<String> onFilterChanged;
  final bool isDark;

  const TripHistoryFilters({
    super.key,
    required this.selectedFilter,
    required this.onFilterChanged,
    this.isDark = false,
  });

  @override
  State<TripHistoryFilters> createState() => _TripHistoryFiltersState();
}

class _TripHistoryFiltersState extends State<TripHistoryFilters>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;

  static const _filters = [
    TripFilter(id: 'all', label: 'Todos', icon: Icons.grid_view_rounded),
    TripFilter(
      id: 'completada',
      label: 'Completados',
      icon: Icons.check_circle_rounded,
    ),
    TripFilter(
      id: 'en_curso',
      label: 'En curso',
      icon: Icons.directions_car_rounded,
    ),
    TripFilter(
      id: 'cancelada',
      label: 'Cancelados',
      icon: Icons.cancel_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        child: Row(
          children: [
            for (final filter in _filters)
              Padding(
                padding: EdgeInsets.only(
                  right: filter == _filters.last ? 0 : 12,
                ),
                child: _FilterChip(
                  filter: filter,
                  isSelected: widget.selectedFilter == filter.id,
                  isDark: widget.isDark,
                  onTap: () => widget.onFilterChanged(filter.id),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final TripFilter filter;
  final bool isSelected;
  final VoidCallback onTap;
  final bool isDark;

  const _FilterChip({
    required this.filter,
    required this.isSelected,
    required this.onTap,
    required this.isDark,
  });

  Color _filterColor() {
    switch (filter.id) {
      case 'completada':
        return const Color(0xFF4CAF50);
      case 'cancelada':
        return const Color(0xFFF44336);
      case 'en_curso':
        return const Color(0xFFFF9800);
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = _filterColor();
    final inactiveBg = isDark
        ? const Color(0xFF2C2C2C)
        : const Color(0xFFF5F5F5);
    final inactiveText = isDark ? Colors.white60 : Colors.black54;
    final borderColor = isDark
        ? const Color(0xFF414141)
        : const Color(0xFFE6E6E6);

    // Los filtros usan superficies sólidas sin sombras que se recorten al desplazar.
    return Semantics(
      button: true,
      selected: isSelected,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? activeColor : inactiveBg,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: isSelected ? activeColor : borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                filter.icon,
                size: 18,
                color: isSelected ? Colors.white : inactiveText,
              ),
              const SizedBox(width: 8),
              Text(
                filter.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? Colors.white : inactiveText,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
