import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart';

import '../../../../../global/services/mapbox_service.dart';
import '../../../../../theme/app_colors.dart';

/// Capa de puntos entre el pasajero y el punto de encuentro.
/// Se coloca dentro de FlutterMap, debajo de los marcadores existentes.
class PickupWalkingGuide extends StatefulWidget {
  final LatLng? clientLocation;
  final LatLng? pickupLocation;
  final double? accuracy;
  final bool isMoving;
  final bool isDark;

  /// En la espera se reutiliza la ubicación del sistema sin solicitar permisos.
  final bool trackLocation;

  const PickupWalkingGuide({
    super.key,
    this.clientLocation,
    required this.pickupLocation,
    this.accuracy,
    this.isMoving = false,
    required this.isDark,
    this.trackLocation = false,
  });

  @override
  State<PickupWalkingGuide> createState() => _PickupWalkingGuideState();
}

class _PickupWalkingGuideState extends State<PickupWalkingGuide> {
  static const _distance = Distance();
  static const _targetTolerance = 12.0;
  static const _sourceTolerance = 40.0;
  static const _minimumRequestInterval = Duration(seconds: 15);

  StreamSubscription<geo.Position>? _positions;
  LatLng? _liveLocation;
  double? _liveAccuracy;
  List<LatLng>? _route;
  LatLng? _routeTarget;
  LatLng? _requestedFrom;
  LatLng? _requestedTo;
  LatLng? _scheduledTarget;
  DateTime? _lastRequest;
  Timer? _debounce;
  Timer? _retry;
  int _generation = 0;

  LatLng? get _client =>
      widget.trackLocation ? _liveLocation : widget.clientLocation;
  double? get _accuracy =>
      widget.trackLocation ? _liveAccuracy : widget.accuracy;

  @override
  void initState() {
    super.initState();
    if (widget.trackLocation) unawaited(_startTracking());
    _scheduleRoute();
  }

  @override
  void didUpdateWidget(covariant PickupWalkingGuide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trackLocation != oldWidget.trackLocation) {
      unawaited(_positions?.cancel());
      _positions = null;
      _liveLocation = null;
      _liveAccuracy = null;
      if (widget.trackLocation) unawaited(_startTracking());
    }
    _scheduleRoute();
  }

  Future<void> _startTracking() async {
    try {
      final permission = await geo.Geolocator.checkPermission();
      if (!mounted ||
          !widget.trackLocation ||
          permission == geo.LocationPermission.denied ||
          permission == geo.LocationPermission.deniedForever) {
        return;
      }
      _positions =
          geo.Geolocator.getPositionStream(
            locationSettings: const geo.LocationSettings(
              accuracy: geo.LocationAccuracy.high,
              distanceFilter: 5,
            ),
          ).listen((position) {
            if (!mounted) return;
            setState(() {
              _liveLocation = LatLng(position.latitude, position.longitude);
              _liveAccuracy = position.accuracy;
            });
            _scheduleRoute();
          }, onError: (Object _) {});
    } catch (_) {
      // Sin permiso o GPS disponible se mantiene el mapa sin la guía.
    }
  }

  double _meters(LatLng a, LatLng b) => _distance.as(LengthUnit.Meter, a, b);

  bool get _isNear {
    final client = _client;
    final target = widget.pickupLocation;
    if (client == null || target == null) return true;
    final accuracy = _accuracy;
    final threshold = accuracy != null && accuracy.isFinite && accuracy > 0
        ? accuracy.clamp(12.0, 30.0).toDouble()
        : 12.0;
    return _meters(client, target) <= threshold;
  }

  void _scheduleRoute() {
    final client = _client;
    final target = widget.pickupLocation;
    if (client == null || target == null || widget.isMoving || _isNear) {
      _debounce?.cancel();
      _retry?.cancel();
      _retry = null;
      _debounce = null;
      _scheduledTarget = null;
      _requestedFrom = null;
      _requestedTo = null;
      _generation++;
      return;
    }

    // Un movimiento pequeño del GPS reutiliza la geometría ya solicitada.
    final from = _requestedFrom;
    final to = _requestedTo;
    if (from != null &&
        to != null &&
        _meters(from, client) < _sourceTolerance &&
        _meters(to, target) < _targetTolerance) {
      return;
    }
    if (_debounce != null &&
        _scheduledTarget != null &&
        _meters(_scheduledTarget!, target) < _targetTolerance) {
      return;
    }

    _debounce?.cancel();
    _scheduledTarget = target;
    final elapsed = _lastRequest == null
        ? _minimumRequestInterval
        : DateTime.now().difference(_lastRequest!);
    final remaining = _minimumRequestInterval - elapsed;
    // Los cambios de punto se agrupan; el GPS respeta además el intervalo mínimo.
    final targetChanged = to == null || _meters(to, target) >= _targetTolerance;
    final delay =
        !targetChanged && remaining > const Duration(milliseconds: 700)
        ? remaining
        : const Duration(milliseconds: 700);
    _debounce = Timer(delay, () {
      _debounce = null;
      _scheduledTarget = null;
      if (!mounted || widget.isMoving || _isNear) return;
      final current = _client;
      final destination = widget.pickupLocation;
      if (current != null && destination != null) {
        unawaited(_loadRoute(current, destination));
      }
    });
  }

  Future<void> _loadRoute(LatLng from, LatLng to) async {
    _retry?.cancel();
    _retry = null;
    final generation = ++_generation;
    _requestedFrom = from;
    _requestedTo = to;
    _lastRequest = DateTime.now();
    final route = await MapboxService.getRoute(
      waypoints: [from, to],
      profile: 'walking',
      forceRefresh: true,
    );
    if (!mounted || generation != _generation || widget.isMoving) return;
    final target = widget.pickupLocation;
    final geometry = route?.geometry;
    // Rechaza rutas ajustadas demasiado lejos de los puntos solicitados.
    final valid =
        target != null &&
        _meters(target, to) < _targetTolerance &&
        geometry != null &&
        geometry.length >= 2 &&
        (route?.distance ?? 0) > 0 &&
        _meters(geometry.first, from) <= 40 &&
        _meters(geometry.last, to) <= 40;
    setState(() {
      _route = valid ? geometry : null;
      _routeTarget = valid ? to : null;
    });
    if (!valid) {
      _retry = Timer(const Duration(seconds: 45), () {
        if (!mounted) return;
        _requestedFrom = null;
        _requestedTo = null;
        _scheduleRoute();
      });
    }
  }

  /// Recorta la parte recorrida para que los puntos partan del GPS actual.
  List<LatLng>? _remainingRoute(LatLng client, LatLng target) {
    final route = _route;
    final routeTarget = _routeTarget;
    if (widget.isMoving ||
        route == null ||
        routeTarget == null ||
        _meters(routeTarget, target) >= _targetTolerance) {
      return null;
    }

    var bestDistance = double.infinity;
    var bestIndex = 0;
    var nearest = route.first;
    final scale = math.cos(client.latitude * math.pi / 180).abs();
    for (var i = 0; i < route.length - 1; i++) {
      final a = route[i];
      final b = route[i + 1];
      final dx = (b.longitude - a.longitude) * scale;
      final dy = b.latitude - a.latitude;
      final length = dx * dx + dy * dy;
      final t = length == 0
          ? 0.0
          : (((client.longitude - a.longitude) * scale * dx +
                        (client.latitude - a.latitude) * dy) /
                    length)
                .clamp(0.0, 1.0)
                .toDouble();
      final point = LatLng(
        a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t,
      );
      final distance = _meters(client, point);
      if (distance < bestDistance) {
        bestDistance = distance;
        bestIndex = i;
        nearest = point;
      }
    }
    if (bestDistance > 35) return null;
    return [nearest, ...route.skip(bestIndex + 1)];
  }

  @override
  void dispose() {
    _generation++;
    _debounce?.cancel();
    _retry?.cancel();
    unawaited(_positions?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;
    final target = widget.pickupLocation;
    if (client == null || target == null) return const SizedBox.shrink();

    final route = _remainingRoute(client, target);
    final reducedMotion =
        MediaQuery.disableAnimationsOf(context) ||
        WidgetsBinding
            .instance
            .platformDispatcher
            .accessibilityFeatures
            .reduceMotion;
    final referenceColor = widget.isDark
        ? AppColors.primaryLight
        : AppColors.blue200;

    Polyline dots(List<LatLng> points, Color color, double spacing) => Polyline(
      points: points,
      strokeWidth: 4,
      pattern: StrokePattern.dotted(spacingFactor: spacing),
      color: color,
    );

    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: _isNear ? 0 : 1,
        duration: reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 220),
        child: TweenAnimationBuilder<LatLng>(
          tween: _GuidePositionTween(begin: client, end: client),
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          builder: (context, position, _) => PolylineLayer(
            polylines: [
              if (!_isNear && route != null && route.length > 1) ...[
                // Los extremos ajustados por Mapbox se unen con puntos de referencia.
                if (_meters(position, route.first) > 2)
                  dots([position, route.first], referenceColor, 4.5),
                dots(route, AppColors.primary, 3.2),
                if (_meters(route.last, target) > 2)
                  dots([route.last, target], referenceColor, 4.5),
              ] else if (!_isNear)
                // Sin ruta válida, la conexión directa es solo una referencia.
                dots([position, target], referenceColor, 4.5),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuidePositionTween extends Tween<LatLng> {
  _GuidePositionTween({required super.begin, required super.end});

  @override
  LatLng lerp(double t) => LatLng(
    begin!.latitude + (end!.latitude - begin!.latitude) * t,
    begin!.longitude + (end!.longitude - begin!.longitude) * t,
  );
}
