import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart';
import 'package:viax/src/features/conductor/presentation/widgets/route_3d_overlay.dart';
import 'package:viax/src/global/models/simple_location.dart';
import 'package:viax/src/global/services/flutter_map_tile_provider_service.dart';
import 'package:viax/src/global/services/mapbox_service.dart';
import 'package:viax/src/theme/app_colors.dart';

/// Navegacion temporal de Lancha sobre la geometria fluvial ya calculada.
///
/// Esta pantalla no crea viajes ni toca realtime/backend. Reutiliza el estilo
/// de navegacion del conductor para seguir la ruta maritima localmente con GPS.
class TemporaryBoatNavigationScreen extends StatefulWidget {
  const TemporaryBoatNavigationScreen({
    super.key,
    required this.origin,
    required this.destination,
    required this.routePoints,
  });

  final SimpleLocation origin;
  final SimpleLocation destination;
  final List<LatLng> routePoints;

  @override
  State<TemporaryBoatNavigationScreen> createState() =>
      _TemporaryBoatNavigationScreenState();
}

class _TemporaryBoatNavigationScreenState
    extends State<TemporaryBoatNavigationScreen>
    with SingleTickerProviderStateMixin {
  final MapController _mapController = MapController();
  final Distance _distance = const Distance();
  late final AnimationController _pulseController;
  StreamSubscription<geo.Position>? _positionSub;

  LatLng? _currentLocation;
  String? _locationMessage;
  bool _mapReady = false;
  bool _followUser = true;
  bool _is3DMode = true;

  @override
  void initState() {
    super.initState();
    _currentLocation = widget.routePoints.isNotEmpty
        ? widget.routePoints.first
        : widget.origin.toLatLng();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
      lowerBound: 0.85,
      upperBound: 1.18,
    )..repeat(reverse: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fitRoute();
      unawaited(_startLocationTracking());
    });
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _startLocationTracking() async {
    final serviceEnabled = await geo.Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _setLocationMessage('Activa el GPS para seguir la ruta fluvial.');
      return;
    }

    var permission = await geo.Geolocator.checkPermission();
    if (permission == geo.LocationPermission.denied) {
      permission = await geo.Geolocator.requestPermission();
    }
    if (permission == geo.LocationPermission.denied ||
        permission == geo.LocationPermission.deniedForever) {
      _setLocationMessage('Permiso de ubicacion requerido para navegar.');
      return;
    }

    try {
      final position = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.bestForNavigation,
        ),
      );
      _applyPosition(position);
    } catch (_) {
      _setLocationMessage('Esperando ubicacion GPS...');
    }

    _positionSub?.cancel();
    _positionSub =
        geo.Geolocator.getPositionStream(
          locationSettings: const geo.LocationSettings(
            accuracy: geo.LocationAccuracy.bestForNavigation,
            distanceFilter: 5,
          ),
        ).listen(
          _applyPosition,
          onError: (_) {
            _setLocationMessage('No se pudo actualizar la ubicacion.');
          },
        );
  }

  void _applyPosition(geo.Position position) {
    if (!mounted) return;
    final raw = LatLng(position.latitude, position.longitude);
    final snapped = _snapToRoute(raw);
    setState(() {
      _currentLocation = snapped;
      _locationMessage = null;
    });

    if (_followUser && _mapReady) {
      _mapController.move(snapped, _is3DMode ? 17.2 : 15.5);
    }
  }

  LatLng _snapToRoute(LatLng point) {
    if (widget.routePoints.length < 2) return point;

    LatLng best = widget.routePoints.first;
    var bestDistance = double.infinity;
    for (var i = 0; i < widget.routePoints.length - 1; i++) {
      final projected = _projectPointOnSegment(
        point,
        widget.routePoints[i],
        widget.routePoints[i + 1],
      );
      final distance = _distance.as(LengthUnit.Meter, point, projected);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = projected;
      }
    }

    return bestDistance <= 450 ? best : point;
  }

  LatLng _projectPointOnSegment(LatLng target, LatLng start, LatLng end) {
    final centerLat = ((start.latitude + end.latitude) / 2) * math.pi / 180;
    final metersPerLat = 111320.0;
    final metersPerLng = metersPerLat * math.cos(centerLat);

    final ax = start.longitude * metersPerLng;
    final ay = start.latitude * metersPerLat;
    final bx = end.longitude * metersPerLng;
    final by = end.latitude * metersPerLat;
    final px = target.longitude * metersPerLng;
    final py = target.latitude * metersPerLat;

    final dx = bx - ax;
    final dy = by - ay;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) return start;

    final t = (((px - ax) * dx) + ((py - ay) * dy)) / lengthSquared;
    final clampedT = t.clamp(0.0, 1.0);
    return LatLng(
      start.latitude + (end.latitude - start.latitude) * clampedT,
      start.longitude + (end.longitude - start.longitude) * clampedT,
    );
  }

  double _remainingDistanceMeters() {
    final current = _currentLocation;
    if (current == null || widget.routePoints.length < 2) return 0;

    var bestIndex = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < widget.routePoints.length; i++) {
      final distance = _distance.as(
        LengthUnit.Meter,
        current,
        widget.routePoints[i],
      );
      if (distance < bestDistance) {
        bestDistance = distance;
        bestIndex = i;
      }
    }

    var total = bestDistance;
    for (var i = bestIndex; i < widget.routePoints.length - 1; i++) {
      total += _distance.as(
        LengthUnit.Meter,
        widget.routePoints[i],
        widget.routePoints[i + 1],
      );
    }
    return total;
  }

  int _etaMinutes(double meters) {
    const boatMetersPerSecond = 4.2;
    return math.max(1, (meters / boatMetersPerSecond / 60).round());
  }

  void _setLocationMessage(String message) {
    if (!mounted) return;
    setState(() => _locationMessage = message);
  }

  void _fitRoute() {
    if (!_mapReady || widget.routePoints.length < 2) return;
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(widget.routePoints),
        padding: const EdgeInsets.fromLTRB(42, 150, 42, 230),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final remainingMeters = _remainingDistanceMeters();
    final distanceLabel = remainingMeters < 1000
        ? '${remainingMeters.round()} m'
        : '${(remainingMeters / 1000).toStringAsFixed(1)} km';
    final eta = _etaMinutes(remainingMeters);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: colorScheme.surface,
        body: Stack(
          children: [
            Positioned.fill(child: _buildMap(isDark)),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: Column(
                  children: [
                    _TopNavigationBar(
                      isDark: isDark,
                      onBack: () => Navigator.of(context).pop(),
                      onFitRoute: () {
                        setState(() => _followUser = false);
                        _fitRoute();
                      },
                    ),
                    const SizedBox(height: 12),
                    _RiverNavigationCard(
                      distanceLabel: distanceLabel,
                      etaMinutes: eta,
                      destination: widget.destination.displayName,
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
            ),
            if (_locationMessage != null)
              Positioned(
                left: 18,
                right: 18,
                top: MediaQuery.of(context).padding.top + 144,
                child: _StatusBanner(
                  message: _locationMessage!,
                  isDark: isDark,
                ),
              ),
            Positioned(
              right: 16,
              bottom: 188,
              child: Column(
                children: [
                  _MapRoundButton(
                    icon: Icons.my_location_rounded,
                    isDark: isDark,
                    isActive: _followUser,
                    onTap: () {
                      setState(() => _followUser = true);
                      final current = _currentLocation;
                      if (current != null) {
                        _mapController.move(current, _is3DMode ? 17.2 : 15.5);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  _MapRoundButton(
                    icon: _is3DMode ? Icons.view_in_ar : Icons.map_outlined,
                    isDark: isDark,
                    isActive: _is3DMode,
                    onTap: () {
                      setState(() => _is3DMode = !_is3DMode);
                      final current = _currentLocation;
                      if (current != null) {
                        _mapController.move(current, _is3DMode ? 17.2 : 15.5);
                      }
                    },
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _BottomRoutePanel(
                isDark: isDark,
                origin: widget.origin.displayName,
                destination: widget.destination.displayName,
                distanceLabel: distanceLabel,
                etaMinutes: eta,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMap(bool isDark) {
    final routeOverlay = Route3DOverlay(
      routePoints: widget.routePoints,
      isDark: isDark,
      primaryColor: const Color(0xFF00B7D8),
      strokeWidth: _is3DMode ? 6.8 : 5.2,
      showDirectionArrow: false,
    );

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: widget.routePoints.isNotEmpty
            ? widget.routePoints.first
            : widget.origin.toLatLng(),
        initialZoom: 14,
        minZoom: 4,
        maxZoom: 18,
        onMapReady: () {
          _mapReady = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _fitRoute();
          });
        },
        onPositionChanged: (_, hasGesture) {
          if (hasGesture && _followUser) {
            setState(() => _followUser = false);
          }
        },
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: MapboxService.getTileUrl(isDarkMode: isDark),
          userAgentPackageName:
              FlutterMapTileProviderService.userAgentPackageName,
          tileProvider: FlutterMapTileProviderService.provider,
        ),
        ...routeOverlay.buildLayers(),
        MarkerLayer(
          markers: [
            Marker(
              point: widget.destination.toLatLng(),
              width: 58,
              height: 72,
              alignment: Alignment.topCenter,
              child: RouteMarkers.buildClientMarker(
                pulseAnimation: _pulseController,
                animate: false,
              ),
            ),
            if (_currentLocation != null)
              Marker(
                point: _currentLocation!,
                width: 76,
                height: 76,
                child: _BoatUserMarker(
                  isDark: isDark,
                  pulseAnimation: _pulseController,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _TopNavigationBar extends StatelessWidget {
  const _TopNavigationBar({
    required this.isDark,
    required this.onBack,
    required this.onFitRoute,
  });

  final bool isDark;
  final VoidCallback onBack;
  final VoidCallback onFitRoute;

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? Colors.black87 : Colors.white;
    return Row(
      children: [
        _MapRoundButton(
          icon: Icons.arrow_back_rounded,
          isDark: isDark,
          onTap: onBack,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: surface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.10),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.directions_boat_filled_rounded,
                  color: AppColors.primary,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Navegacion fluvial',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        _MapRoundButton(
          icon: Icons.route_rounded,
          isDark: isDark,
          onTap: onFitRoute,
        ),
      ],
    );
  }
}

class _RiverNavigationCard extends StatelessWidget {
  const _RiverNavigationCard({
    required this.distanceLabel,
    required this.etaMinutes,
    required this.destination,
    required this.isDark,
  });

  final String distanceLabel;
  final int etaMinutes;
  final String destination;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF00A8E8), Color(0xFF0077B6)],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.32),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.navigation_rounded, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  distanceLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'hacia $destination',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              '$etaMinutes min',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomRoutePanel extends StatelessWidget {
  const _BottomRoutePanel({
    required this.isDark,
    required this.origin,
    required this.destination,
    required this.distanceLabel,
    required this.etaMinutes,
  });

  final bool isDark;
  final String origin;
  final String destination;
  final String distanceLabel;
  final int etaMinutes;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).padding.bottom + 16;
    final background = isDark
        ? Theme.of(context).colorScheme.surfaceContainerLow
        : Theme.of(context).colorScheme.surface;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPadding),
      decoration: BoxDecoration(
        color: background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.12),
            blurRadius: 22,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 46,
              height: 5,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.black12,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Modo fluvial',
            style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 10),
          _RouteAddressRow(icon: Icons.radio_button_checked, label: origin),
          const SizedBox(height: 8),
          _RouteAddressRow(icon: Icons.flag_rounded, label: destination),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _MetricPill(label: 'Restante', value: distanceLabel),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MetricPill(label: 'ETA', value: '$etaMinutes min'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RouteAddressRow extends StatelessWidget {
  const _RouteAddressRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black87,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.70),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
          ),
        ],
      ),
    );
  }
}

class _MapRoundButton extends StatelessWidget {
  const _MapRoundButton({
    required this.icon,
    required this.isDark,
    required this.onTap,
    this.isActive = false,
  });

  final IconData icon;
  final bool isDark;
  final VoidCallback onTap;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isActive
          ? AppColors.primary
          : (isDark ? Colors.black87 : Colors.white),
      shape: const CircleBorder(),
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.20),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(
            icon,
            color: isActive
                ? Colors.white
                : (isDark ? Colors.white : AppColors.primary),
          ),
        ),
      ),
    );
  }
}

class _BoatUserMarker extends StatelessWidget {
  const _BoatUserMarker({required this.isDark, required this.pulseAnimation});

  final bool isDark;
  final Animation<double> pulseAnimation;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: pulseAnimation,
      builder: (context, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 68 * pulseAnimation.value,
              height: 68 * pulseAnimation.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(
                  0xFF00B7D8,
                ).withValues(alpha: 0.22 / pulseAnimation.value),
              ),
            ),
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkCard : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF00B7D8), width: 3.5),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF00B7D8).withValues(alpha: 0.35),
                    blurRadius: 14,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: const Icon(
                Icons.directions_boat_filled_rounded,
                color: Color(0xFF0077B6),
                size: 26,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, required this.isDark});

  final String message;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? Colors.black87 : Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(
            Icons.gps_fixed_rounded,
            color: AppColors.primary,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
