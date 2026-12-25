import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:viax/src/theme/app_colors.dart';
import 'package:viax/src/features/conductor/services/navigation_launcher_service.dart';
import 'package:viax/src/features/conductor/services/document_upload_service.dart';
import 'package:viax/src/widgets/navigation_app_icon.dart';

import '../common/pulsing_dot.dart';

/// Panel inferior deslizable para viaje activo.
///
/// Diseño estilo DiDi/Uber con información del pasajero,
/// estadísticas del viaje y acciones principales.
class TripBottomPanel extends StatefulWidget {
  final bool isDark;
  final bool toPickup;
  final bool arrivedAtPickup; // NUEVO: esperando iniciar viaje
  final String passengerName;
  final String? passengerPhoto;
  final double? passengerRating;
  final double? estimatedFare;
  final String pickupAddress;
  final String destinationAddress;
  final int etaMinutes;
  final double distanceKm;
  final String arrivalTime;
  final bool isLoading;
  final VoidCallback onArrivedPickup;
  final VoidCallback onStartTrip; // NUEVO: iniciar viaje
  final VoidCallback onFinishTrip;
  final VoidCallback? onCall;
  final VoidCallback? onMessage;
  // Coordenadas para navegación externa
  final double? pickupLat;
  final double? pickupLng;
  final double? destinationLat;
  final double? destinationLng;

  final double? currentLat;
  final double? currentLng;
  final int unreadCount;
  final ValueChanged<double>? onExtentChanged;

  const TripBottomPanel({
    super.key,
    required this.isDark,
    required this.toPickup,
    required this.arrivedAtPickup,
    required this.passengerName,
    this.passengerPhoto,
    this.passengerRating,
    this.estimatedFare,
    required this.pickupAddress,
    required this.destinationAddress,
    required this.etaMinutes,
    required this.distanceKm,
    required this.arrivalTime,
    required this.isLoading,
    required this.onArrivedPickup,
    required this.onStartTrip,
    required this.onFinishTrip,
    this.onCall,
    this.onMessage,
    this.pickupLat,
    this.pickupLng,
    this.destinationLat,
    this.destinationLng,
    this.currentLat,
    this.currentLng,
    this.unreadCount = 0,
    this.onExtentChanged,
  });

  @override
  State<TripBottomPanel> createState() => _TripBottomPanelState();
}

class _TripBottomPanelState extends State<TripBottomPanel> {
  final DraggableScrollableController _dragController =
      DraggableScrollableController();

  static const double _minSize = 0.20;
  static const double _midSize = 0.38;
  static const double _maxSize = 0.78;
  static const double _detailsThreshold = 0.48;

  bool _isExpanded = false;

  @override
  void initState() {
    super.initState();
    _dragController.addListener(_reportExtent);
  }

  void _reportExtent() {
    if (!_dragController.isAttached) return;
    final extent = _dragController.size;
    // Los detalles siguen el tamaño real al deslizar o pulsar el panel.
    final expanded = extent >= _detailsThreshold;
    if (expanded != _isExpanded) {
      setState(() => _isExpanded = expanded);
    }
    widget.onExtentChanged?.call(extent);
  }

  @override
  void dispose() {
    _dragController.removeListener(_reportExtent);
    _dragController.dispose();
    super.dispose();
  }

  bool get _atPickupStage => widget.toPickup || widget.arrivedAtPickup;

  String get _displayName => widget.passengerName.trim().isNotEmpty
      ? widget.passengerName.trim()
      : 'Pasajero';

  double? get _displayRating {
    final value = widget.passengerRating;
    if (value == null || value <= 0) return null;
    if (value > 5) return 5;
    return value;
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      controller: _dragController,
      initialChildSize: _midSize,
      minChildSize: _minSize,
      maxChildSize: _maxSize,
      snap: true,
      snapSizes: const [_minSize, _midSize, _maxSize],
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: widget.isDark ? const Color(0xFF1C1C1E) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, -5),
              ),
            ],
          ),
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollController,
                  physics: const ClampingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildDragHandle(),
                      _buildPassengerInfo(),
                      if (_isExpanded) _buildExpandedContent(),
                      _buildNavigationSection(),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
              // La acción del estado permanece disponible mientras se consulta la ruta.
              SafeArea(
                top: false,
                left: false,
                right: false,
                child: _buildActionButton(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDragHandle() {
    return Semantics(
      button: true,
      label: _isExpanded
          ? 'Contraer detalles del viaje'
          : 'Ampliar detalles del viaje',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _handleTap,
        child: Container(
          width: double.infinity,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 18),
          child: Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: widget.isDark ? const Color(0xFF5B5B60) : Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }

  void _handleTap() {
    HapticFeedback.lightImpact();
    if (!_dragController.isAttached) return;
    final target = _dragController.size >= _detailsThreshold
        ? _midSize
        : _maxSize;
    _dragController.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  Widget _buildPassengerInfo() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildAvatar(),
              const SizedBox(width: 12),
              Expanded(child: _buildPassengerDetails()),
              _buildQuickActions(),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 60),
            child: _buildPassengerBadges(),
          ),
        ],
      ),
    );
  }

  Widget _buildPassengerBadges() {
    final rating = _displayRating;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _StatusBadge(
          text: widget.arrivedAtPickup
              ? 'Esperando'
              : (widget.toPickup ? 'Hacia recogida' : 'En viaje'),
          color: widget.toPickup || widget.arrivedAtPickup
              ? AppColors.warning
              : AppColors.success,
          isDark: widget.isDark,
        ),
        if (rating != null) _RatingBadge(rating: rating, isDark: widget.isDark),
      ],
    );
  }

  Widget _buildAvatar() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(14),
      ),
      child: widget.passengerPhoto != null
          ? ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(
                DocumentUploadService.getDocumentUrl(widget.passengerPhoto!),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    Icon(Icons.person_rounded, color: Colors.white, size: 26),
              ),
            )
          : Icon(Icons.person_rounded, color: Colors.white, size: 26),
    );
  }

  Widget _buildPassengerDetails() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _displayName,
          style: TextStyle(
            color: widget.isDark ? Colors.white : Colors.grey[900],
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.location_on_rounded, color: AppColors.primary, size: 14),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                _atPickupStage
                    ? widget.pickupAddress
                    : widget.destinationAddress,
                style: TextStyle(
                  color: widget.isDark
                      ? const Color(0xFFB0B0B0)
                      : Colors.grey[600],
                  fontSize: 12,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        _QuickActionButton(
          icon: Icons.phone_rounded,
          isDark: widget.isDark,
          onTap: widget.onCall ?? () {},
        ),
        const SizedBox(width: 8),
        _QuickActionButton(
          icon: Icons.message_rounded,
          isDark: widget.isDark,
          onTap: widget.onMessage ?? () {},
          badgeCount: widget.unreadCount,
        ),
      ],
    );
  }

  Future<void> _openGoogleMaps(double lat, double lng) async {
    HapticFeedback.lightImpact();
    final success = await NavigationLauncherService.openGoogleMaps(
      destinationLat: lat,
      destinationLng: lng,
      originLat: widget.currentLat,
      originLng: widget.currentLng,
    );
    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No se pudo abrir Google Maps'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  Future<void> _openWaze(double lat, double lng) async {
    HapticFeedback.lightImpact();
    final success = await NavigationLauncherService.openWaze(
      destinationLat: lat,
      destinationLng: lng,
    );
    if (!success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No se pudo abrir Waze'),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  Widget _buildExpandedContent() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Resumen del viaje',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: widget.isDark ? Colors.white : AppColors.lightTextPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          _buildRouteDetails(),
          const SizedBox(height: 12),
          if (widget.arrivedAtPickup)
            Text(
              'Esperando al pasajero',
              style: TextStyle(
                color: widget.isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
                fontSize: 13,
              ),
            )
          else ...[
            Text(
              _atPickupStage ? 'Hasta la recogida' : 'Hasta el destino',
              style: TextStyle(
                color: widget.isDark
                    ? AppColors.darkTextSecondary
                    : AppColors.lightTextSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            _buildStatsRow(),
            if (widget.arrivalTime != '--:--' &&
                widget.arrivalTime.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildArrivalInfo(),
            ],
          ],
          if (widget.estimatedFare != null &&
              widget.estimatedFare!.isFinite &&
              widget.estimatedFare! > 0) ...[
            const SizedBox(height: 8),
            _buildFareInfo(widget.estimatedFare!),
          ],
        ],
      ),
    );
  }

  Widget _buildFareInfo(double fare) {
    final amount = NumberFormat.decimalPattern('es_CO').format(fare.round());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: widget.isDark ? AppColors.darkCard : AppColors.lightBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: widget.isDark ? AppColors.darkDivider : AppColors.lightDivider,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.payments_outlined,
            color: AppColors.primary,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tarifa estimada',
              style: TextStyle(
                color: widget.isDark
                    ? Colors.white
                    : AppColors.lightTextPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Flexible(
            child: Text(
              '\$$amount',
              textAlign: TextAlign.end,
              style: TextStyle(
                color: widget.isDark
                    ? Colors.white
                    : AppColors.lightTextPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteDetails() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: widget.isDark ? AppColors.darkCard : AppColors.lightBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: widget.isDark ? AppColors.darkDivider : AppColors.lightDivider,
        ),
      ),
      child: Column(
        children: [
          _RouteDetail(
            label: 'Recogida',
            address: widget.pickupAddress,
            icon: Icons.radio_button_checked_rounded,
            isCurrent: widget.toPickup || widget.arrivedAtPickup,
            isDark: widget.isDark,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              color: widget.isDark
                  ? AppColors.darkDivider
                  : AppColors.lightDivider,
            ),
          ),
          _RouteDetail(
            label: 'Destino',
            address: widget.destinationAddress,
            icon: Icons.location_on_rounded,
            isCurrent: !widget.toPickup && !widget.arrivedAtPickup,
            isDark: widget.isDark,
          ),
        ],
      ),
    );
  }

  /// Construye la sección de botones de navegación externa.
  /// Se muestra siempre visible para fácil acceso.
  Widget _buildNavigationSection() {
    final targetLat = _atPickupStage ? widget.pickupLat : widget.destinationLat;
    final targetLng = _atPickupStage ? widget.pickupLng : widget.destinationLng;

    if (targetLat == null || targetLng == null) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Navegar con',
              style: TextStyle(
                color: widget.isDark
                    ? const Color(0xFFB0B0B0)
                    : Colors.grey[600],
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _NavigationButton(
                  label: 'Google Maps',
                  app: NavigationApp.googleMaps,
                  onTap: () => _openGoogleMaps(targetLat, targetLng),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NavigationButton(
                  label: 'Waze',
                  app: NavigationApp.waze,
                  onTap: () => _openWaze(targetLat, targetLng),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: widget.isDark ? AppColors.darkCard : AppColors.lightBackground,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _StatCard(
              icon: Icons.schedule_rounded,
              value: widget.etaMinutes > 0 ? '${widget.etaMinutes}' : '—',
              unit: widget.etaMinutes > 0 ? 'min' : '',
              label: 'Tiempo',
              isDark: widget.isDark,
            ),
          ),
          Container(
            width: 1,
            height: 44,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: widget.isDark
                ? AppColors.darkDivider
                : AppColors.lightDivider,
          ),
          Expanded(
            child: _StatCard(
              icon: Icons.route_rounded,
              value: widget.distanceKm <= 0
                  ? '—'
                  : widget.distanceKm < 1
                  ? '${(widget.distanceKm * 1000).round()}'
                  : widget.distanceKm.toStringAsFixed(1),
              unit: widget.distanceKm <= 0
                  ? ''
                  : (widget.distanceKm < 1 ? 'm' : 'km'),
              label: 'Distancia',
              isDark: widget.isDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArrivalInfo() {
    return Row(
      children: [
        const Icon(
          Icons.access_time_rounded,
          color: AppColors.primary,
          size: 19,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Hora estimada de llegada',
            style: TextStyle(
              color: widget.isDark
                  ? AppColors.darkTextSecondary
                  : AppColors.lightTextSecondary,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          widget.arrivalTime,
          style: TextStyle(
            color: widget.isDark ? Colors.white : AppColors.lightTextPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 15,
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton() {
    // Determinar texto, acción y estilo según el estado actual
    String buttonText;
    VoidCallback buttonAction;
    IconData buttonIcon;

    if (widget.toPickup) {
      // Estado 1: En camino al punto de recogida
      buttonText = 'Llegué al punto';
      buttonAction = widget.onArrivedPickup;
      buttonIcon = Icons.check_circle_rounded;
    } else if (widget.arrivedAtPickup) {
      // Estado 2: Llegó al punto, esperando al cliente
      buttonText = 'Comenzar viaje';
      buttonAction = widget.onStartTrip;
      buttonIcon = Icons.play_arrow_rounded;
    } else {
      // Estado 3: Viaje en curso, hacia el destino
      buttonText = 'Finalizar viaje';
      buttonAction = widget.onFinishTrip;
      buttonIcon = Icons.flag_rounded;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton(
          onPressed: widget.isLoading
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  buttonAction();
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFF56616F),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 4,
          ),
          child: widget.isLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(buttonIcon, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      buttonText,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

// ===========================================================================
// WIDGETS AUXILIARES PRIVADOS
// ===========================================================================

class _StatusBadge extends StatelessWidget {
  final String text;
  final Color color;
  final bool isDark;

  const _StatusBadge({
    required this.text,
    required this.color,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final isWaiting = color == AppColors.warning;
    final background = isWaiting
        ? (isDark ? const Color(0xFF503516) : const Color(0xFFFFF0D6))
        : (isDark ? const Color(0xFF16422A) : const Color(0xFFE1F3E5));
    final foreground = isWaiting
        ? (isDark ? const Color(0xFFFFD180) : const Color(0xFF854A00))
        : (isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1B5E20));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PulsingDot(color: foreground, size: 6),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: foreground,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingBadge extends StatelessWidget {
  final double rating;
  final bool isDark;

  const _RatingBadge({required this.rating, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF493B19) : const Color(0xFFFFF3CD),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, color: Color(0xFFFFB300), size: 12),
          const SizedBox(width: 4),
          Text(
            rating.toStringAsFixed(1),
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF7A5600),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final bool isDark;
  final VoidCallback onTap;
  final int badgeCount;

  const _QuickActionButton({
    required this.icon,
    required this.isDark,
    required this.onTap,
    this.badgeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 22),
              if (badgeCount > 0)
                Positioned(
                  top: -4,
                  right: -4,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
                        width: 1.5,
                      ),
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 14,
                      minHeight: 14,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RouteDetail extends StatelessWidget {
  final String label;
  final String address;
  final IconData icon;
  final bool isCurrent;
  final bool isDark;

  const _RouteDetail({
    required this.label,
    required this.address,
    required this.icon,
    required this.isCurrent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final secondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: isCurrent ? AppColors.primary : secondary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: isCurrent ? AppColors.primary : secondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                address.trim().isEmpty
                    ? 'Dirección no disponible'
                    : address.trim(),
                style: TextStyle(
                  color: isDark ? Colors.white : AppColors.lightTextPrimary,
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String unit;
  final String label;
  final bool isDark;

  const _StatCard({
    required this.icon,
    required this.value,
    required this.unit,
    required this.label,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.primary, size: 18),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: isDark
                      ? AppColors.darkTextSecondary
                      : AppColors.lightTextSecondary,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          unit.isEmpty ? value : '$value $unit',
          style: TextStyle(
            color: isDark ? Colors.white : AppColors.lightTextPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ],
    );
  }
}

/// Botón para abrir aplicación de navegación externa.
class _NavigationButton extends StatelessWidget {
  final String label;
  final NavigationApp app;
  final VoidCallback onTap;

  const _NavigationButton({
    required this.label,
    required this.app,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              NavigationAppIcon(app: app),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
