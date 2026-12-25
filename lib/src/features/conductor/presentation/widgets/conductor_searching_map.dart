import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../global/services/mapbox_service.dart';
import '../../../../global/widgets/map_retry_wrapper.dart';
import '../../../../theme/app_colors.dart';
import '../models/trip_request_view.dart';

class ConductorSearchingMap extends StatefulWidget {
  const ConductorSearchingMap({
    super.key,
    required this.mapController,
    required this.currentLocation,
    required this.request,
    required this.routeToClient,
    required this.isDark,
    required this.bottomInset,
    required this.topInset,
  });

  final MapController mapController;
  final LatLng? currentLocation;
  final TripRequestView? request;
  final MapboxRoute? routeToClient;
  final bool isDark;

  /// Altura del panel que cubre la parte inferior del mapa.
  final double Function() bottomInset;
  final double topInset;

  @override
  State<ConductorSearchingMap> createState() => _ConductorSearchingMapState();
}

class _ConductorSearchingMapState extends State<ConductorSearchingMap> {
  bool _mapReady = false;
  bool _fitScheduled = false;

  @override
  void didUpdateWidget(covariant ConductorSearchingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.routeToClient != oldWidget.routeToClient ||
        widget.request?.id != oldWidget.request?.id ||
        (oldWidget.currentLocation == null && widget.currentLocation != null)) {
      _scheduleFit();
    }
  }

  void _onMapReady(VoidCallback onMapReady) {
    onMapReady();
    _mapReady = true;
    _scheduleFit();
  }

  void _scheduleFit() {
    if (!_mapReady || _fitScheduled) return;
    _fitScheduled = true;
    // Espera a que el mapa y el panel tengan sus dimensiones reales.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fitScheduled = false;
      if (!mounted || !_mapReady) return;
      final location = widget.currentLocation;
      final request = widget.request;
      if (location == null || request == null) return;

      final points = [
        location,
        ...?widget.routeToClient?.geometry,
        request.origen,
      ];
      final screenHeight = MediaQuery.sizeOf(context).height;
      final top = widget.topInset;
      final bottom = math.min(
        widget.bottomInset() + 20,
        math.max(0.0, screenHeight - top - 80),
      );
      widget.mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(points),
          padding: EdgeInsets.fromLTRB(36, top, 36, bottom),
          maxZoom: 16,
        ),
      );
    });
  }

  double _driverRotation() {
    final points = widget.routeToClient?.geometry;
    final location = widget.currentLocation;
    if (points == null || points.length < 2 || location == null) return 0;

    const distance = Distance();
    var nearest = 0;
    var nearestDistance = double.infinity;
    for (var i = 0; i < points.length; i++) {
      final value = distance(location, points[i]);
      if (value < nearestDistance) {
        nearestDistance = value;
        nearest = i;
      }
    }
    // Usa el siguiente tramo disponible para orientar el marcador del conductor.
    final start = nearest == points.length - 1 ? nearest - 1 : nearest;
    var end = start + 1;
    while (end < points.length && points[end] == points[start]) {
      end++;
    }
    if (end == points.length) return 0;
    final bearing = distance.bearing(points[start], points[end]);
    // El icono de navegación de Material apunta inicialmente al noreste.
    return (bearing - 45) * math.pi / 180;
  }

  @override
  Widget build(BuildContext context) {
    final location = widget.currentLocation;
    if (location == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    final geometry = widget.routeToClient?.geometry ?? const <LatLng>[];
    return MapRetryWrapper(
      isDark: widget.isDark,
      builder: ({required mapKey, required onMapReady, required onTileError}) =>
          FlutterMap(
            key: mapKey,
            mapController: widget.mapController,
            options: MapOptions(
              initialCenter: location,
              initialZoom: 15,
              onMapReady: () => _onMapReady(onMapReady),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: MapboxService.getTileUrl(
                  isDarkMode: widget.isDark,
                ),
                userAgentPackageName: 'com.example.ping_go',
                errorTileCallback: (tile, error, stackTrace) =>
                    onTileError(error, stackTrace),
              ),
              if (geometry.length > 1)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: geometry,
                      strokeWidth: 6,
                      color: AppColors.primary,
                      borderStrokeWidth: 2,
                      borderColor: AppColors.blue300,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  if (widget.request != null)
                    _buildPickupMarker(widget.request!.origen),
                  // El marcador direccional representa al conductor en su posición GPS.
                  Marker(
                    point: location,
                    width: 64,
                    height: 64,
                    child: Center(
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Color(0x402196F3), blurRadius: 12),
                          ],
                        ),
                        child: Transform.rotate(
                          angle: _driverRotation(),
                          child: const Icon(
                            Icons.navigation_rounded,
                            color: Colors.white,
                            size: 25,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
    );
  }

  Marker _buildPickupMarker(LatLng point) {
    return Marker(
      point: point,
      width: 76,
      height: 84,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
          ),
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.warning,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
            child: const Icon(
              Icons.location_on_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          Positioned(
            top: 65,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'Origen',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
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
