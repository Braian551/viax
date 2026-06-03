import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart' as ll;
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:viax/src/features/conductor/presentation/widgets/active_trip/speed_indicator.dart';
import 'package:viax/src/global/models/simple_location.dart';
import 'package:viax/src/global/services/app_secrets_service.dart';
import 'package:viax/src/theme/app_colors.dart';

/// Navegacion temporal de Lancha sobre la geometria fluvial ya calculada.
///
/// Reutiliza el patron de viaje activo del conductor: Mapbox nativo, pitch 3D,
/// puck con rumbo y camara en seguimiento. No crea viaje ni publica tracking.
class TemporaryBoatNavigationScreen extends StatefulWidget {
  const TemporaryBoatNavigationScreen({
    super.key,
    required this.origin,
    required this.destination,
    required this.routePoints,
  });

  final SimpleLocation origin;
  final SimpleLocation destination;
  final List<ll.LatLng> routePoints;

  @override
  State<TemporaryBoatNavigationScreen> createState() =>
      _TemporaryBoatNavigationScreenState();
}

class _TemporaryBoatNavigationScreenState
    extends State<TemporaryBoatNavigationScreen> {
  static bool _mapboxInitialized = false;
  static const String _routeSourceId = 'temporary-boat-route-source';
  static const String _routeOutlineLayerId = 'temporary-boat-route-outline';
  static const String _routeGlowLayerId = 'temporary-boat-route-glow';
  static const String _routeLayerId = 'temporary-boat-route-line';
  static const String _guideConnectorSourceId =
      'temporary-boat-guide-connector-source';
  static const String _guideConnectorLayerId =
      'temporary-boat-guide-connector-layer';
  static const String _destinationSourceId =
      'temporary-boat-destination-source';
  static const String _destinationLayerId = 'temporary-boat-destination-layer';
  static const String _mapStyleUri = 'mapbox://styles/mapbox/streets-v12';
  static const Duration _cameraUpdateThrottle = Duration(milliseconds: 900);
  static const Duration _statusVisibleDuration = Duration(seconds: 5);
  static const Duration _staleGpsNoticeCooldown = Duration(minutes: 2);
  static const ll.Distance _distance = ll.Distance();

  MapboxMap? _mapboxMap;
  StreamSubscription<geo.Position>? _positionSub;
  StreamSubscription<CompassEvent>? _compassSub;
  Timer? _staleLocationTimer;
  Timer? _locationMessageTimer;
  DateTime? _lastLocationAt;
  DateTime? _lastStaleGpsNoticeAt;

  ll.LatLng? _currentLocation;
  ll.LatLng? _rawLocation;
  String? _locationMessage;
  bool _mapReady = false;
  bool _followUser = true;
  bool _is3DMode = true;
  bool _mapError = false;
  bool _isCameraAnimating = false;
  double _currentSpeedKmh = 0;
  double _currentHeading = 0;
  DateTime _lastCameraUpdate = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _currentLocation = widget.routePoints.isNotEmpty
        ? widget.routePoints.first
        : widget.origin.toLatLng();
    _rawLocation = _currentLocation;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_startLocationTracking());
      _startCompassTracking();
      _startStaleLocationWatch();
    });
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _compassSub?.cancel();
    _staleLocationTimer?.cancel();
    _locationMessageTimer?.cancel();
    _disableLocationPuck();
    _mapboxMap = null;
    super.dispose();
  }

  Future<void> _ensureMapboxInitialized() async {
    if (_mapboxInitialized) return;
    final token = AppSecretsService.instance.mapboxToken;
    if (token.isNotEmpty) {
      MapboxOptions.setAccessToken(token);
      _mapboxInitialized = true;
    }
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    await _ensureMapboxInitialized();
    _mapboxMap = map;
    await _hideMapOrnaments();
  }

  Future<void> _onStyleLoaded() async {
    _mapReady = true;
    _mapError = false;
    await _enableLocationPuck();
    await _drawBoatRoute();
    await _drawDestinationMarker();
    await _drawCurrentGuide();
    await _moveCameraToNavigation(animated: false);
    if (mounted) setState(() {});
  }

  void _onMapLoadError(MapLoadingErrorEventData eventData) {
    if (!mounted) return;
    if (eventData.type == MapLoadErrorType.TILE) {
      _setLocationMessage('Conexion inestable: la ruta fluvial sigue activa.');
      return;
    }
    setState(() {
      _mapError = true;
      _locationMessage = 'No se pudo cargar el mapa 3D.';
    });
  }

  Future<void> _hideMapOrnaments() async {
    final map = _mapboxMap;
    if (map == null) return;
    try {
      await Future.wait([
        map.compass.updateSettings(CompassSettings(enabled: false)),
        map.scaleBar.updateSettings(ScaleBarSettings(enabled: false)),
        map.logo.updateSettings(
          LogoSettings(marginLeft: -100, marginBottom: -100),
        ),
        map.attribution.updateSettings(
          AttributionSettings(marginLeft: -100, marginBottom: -100),
        ),
      ]);
    } catch (_) {}
  }

  Future<void> _enableLocationPuck() async {
    final map = _mapboxMap;
    if (map == null) return;
    try {
      await map.location.updateSettings(
        LocationComponentSettings(
          enabled: true,
          pulsingEnabled: true,
          showAccuracyRing: false,
          puckBearingEnabled: true,
          puckBearing: PuckBearing.HEADING,
        ),
      );
    } catch (_) {}
  }

  Future<void> _disableLocationPuck() async {
    try {
      await _mapboxMap?.location.updateSettings(
        LocationComponentSettings(enabled: false),
      );
    } catch (_) {}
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
            distanceFilter: 3,
          ),
        ).listen(
          _applyPosition,
          onError: (_) =>
              _setLocationMessage('No se pudo actualizar la ubicacion.'),
        );
  }

  void _startCompassTracking() {
    _compassSub?.cancel();
    _compassSub = FlutterCompass.events?.listen((event) {
      final heading = event.heading;
      if (!mounted || heading == null || !heading.isFinite) return;
      // El compas mantiene la camara alineada con la direccion real del equipo.
      setState(
        () => _currentHeading = _smoothHeading(_currentHeading, heading),
      );
      if (_followUser && _mapReady) {
        unawaited(_moveCameraToNavigation());
      }
    });
  }

  void _startStaleLocationWatch() {
    _staleLocationTimer?.cancel();
    _staleLocationTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (!mounted || _lastLocationAt == null) return;
      final stale = DateTime.now().difference(_lastLocationAt!).inSeconds > 18;
      if (stale) {
        _showStaleGpsMessage();
      }
    });
  }

  void _applyPosition(geo.Position position) {
    if (!mounted) return;
    final raw = ll.LatLng(position.latitude, position.longitude);
    final snapped = _snapToRoute(raw);
    final speedKmh = position.speed.isFinite
        ? math.max(0.0, position.speed * 3.6)
        : 0.0;
    final gpsHeading = position.heading.isFinite && position.heading >= 0
        ? position.heading
        : null;

    // La camara navega sobre la linea fluvial, pero el puck nativo muestra el GPS real.
    setState(() {
      _rawLocation = raw;
      _currentLocation = snapped;
      _currentSpeedKmh = speedKmh;
      _currentHeading = _smoothHeading(
        _currentHeading,
        gpsHeading ?? _currentHeadingIfValid(snapped),
      );
      _locationMessage = null;
      _lastLocationAt = DateTime.now();
    });

    if (_followUser && _mapReady) {
      unawaited(_moveCameraToNavigation());
    }
    if (_mapReady) {
      unawaited(_drawCurrentGuide());
    }
  }

  double _smoothHeading(double current, double next) {
    final normalizedCurrent = ((current % 360) + 360) % 360;
    final normalizedNext = ((next % 360) + 360) % 360;
    final delta = ((normalizedNext - normalizedCurrent + 540) % 360) - 180;
    return (normalizedCurrent + delta * 0.35 + 360) % 360;
  }

  double _currentHeadingIfValid(ll.LatLng point) {
    if (_currentHeading.isFinite && _currentHeading >= 0) {
      return _currentHeading;
    }
    return _bearingFromRoute(point);
  }

  ll.LatLng _snapToRoute(ll.LatLng point) {
    if (widget.routePoints.length < 2) return point;

    var best = widget.routePoints.first;
    var bestDistance = double.infinity;
    for (var i = 0; i < widget.routePoints.length - 1; i++) {
      final projected = _projectPointOnSegment(
        point,
        widget.routePoints[i],
        widget.routePoints[i + 1],
      );
      final distance = _distance.as(ll.LengthUnit.Meter, point, projected);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = projected;
      }
    }

    return bestDistance <= 450 ? best : point;
  }

  ll.LatLng _projectPointOnSegment(
    ll.LatLng target,
    ll.LatLng start,
    ll.LatLng end,
  ) {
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
    return ll.LatLng(
      start.latitude + (end.latitude - start.latitude) * clampedT,
      start.longitude + (end.longitude - start.longitude) * clampedT,
    );
  }

  double _bearingFromRoute(ll.LatLng point) {
    if (widget.routePoints.length < 2) return 0;

    var bestIndex = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < widget.routePoints.length - 1; i++) {
      final projected = _projectPointOnSegment(
        point,
        widget.routePoints[i],
        widget.routePoints[i + 1],
      );
      final distance = _distance.as(ll.LengthUnit.Meter, point, projected);
      if (distance < bestDistance) {
        bestDistance = distance;
        bestIndex = i;
      }
    }

    return _bearing(
      widget.routePoints[bestIndex],
      widget.routePoints[bestIndex + 1],
    );
  }

  double _bearing(ll.LatLng start, ll.LatLng end) {
    final startLat = start.latitude * math.pi / 180;
    final endLat = end.latitude * math.pi / 180;
    final deltaLng = (end.longitude - start.longitude) * math.pi / 180;
    final y = math.sin(deltaLng) * math.cos(endLat);
    final x =
        math.cos(startLat) * math.sin(endLat) -
        math.sin(startLat) * math.cos(endLat) * math.cos(deltaLng);
    return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
  }

  double _remainingDistanceMeters() {
    final current = _currentLocation;
    if (current == null || widget.routePoints.length < 2) return 0;

    var bestIndex = 0;
    var bestDistance = double.infinity;
    for (var i = 0; i < widget.routePoints.length; i++) {
      final distance = _distance.as(
        ll.LengthUnit.Meter,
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
        ll.LengthUnit.Meter,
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

  Future<void> _moveCameraToNavigation({bool animated = true}) async {
    final map = _mapboxMap;
    final current = _currentLocation;
    if (map == null || current == null || !_mapReady) return;
    final now = DateTime.now();
    if (animated &&
        (_isCameraAnimating ||
            now.difference(_lastCameraUpdate) < _cameraUpdateThrottle)) {
      return;
    }
    _lastCameraUpdate = now;

    final options = CameraOptions(
      center: Point(coordinates: Position(current.longitude, current.latitude)),
      zoom: _is3DMode ? 17.5 : 16.2,
      pitch: _is3DMode ? 55 : 0,
      bearing: _is3DMode ? _currentHeading : 0,
    );

    try {
      if (animated) {
        _isCameraAnimating = true;
        await map.easeTo(options, MapAnimationOptions(duration: 650));
      } else {
        await map.setCamera(options);
      }
    } catch (_) {
    } finally {
      _isCameraAnimating = false;
    }
  }

  Future<void> _fitRoute() async {
    final map = _mapboxMap;
    if (map == null || !_mapReady || widget.routePoints.length < 2) return;
    try {
      final bounds = _routeBounds();
      final camera = await map.cameraForCoordinateBounds(
        bounds,
        MbxEdgeInsets(top: 190, left: 46, bottom: 260, right: 46),
        null,
        null,
        null,
        null,
      );
      await map.easeTo(camera, MapAnimationOptions(duration: 850));
    } catch (_) {}
  }

  CoordinateBounds _routeBounds() {
    var south = double.infinity;
    var west = double.infinity;
    var north = double.negativeInfinity;
    var east = double.negativeInfinity;

    for (final point in widget.routePoints) {
      south = math.min(south, point.latitude);
      west = math.min(west, point.longitude);
      north = math.max(north, point.latitude);
      east = math.max(east, point.longitude);
    }

    return CoordinateBounds(
      southwest: Point(coordinates: Position(west, south)),
      northeast: Point(coordinates: Position(east, north)),
      infiniteBounds: false,
    );
  }

  Future<void> _drawBoatRoute() async {
    final map = _mapboxMap;
    if (map == null || widget.routePoints.length < 2) return;
    final style = map.style;
    try {
      await _safeRemoveLayer(style, _routeLayerId);
      await _safeRemoveLayer(style, _routeOutlineLayerId);
      await _safeRemoveLayer(style, _routeGlowLayerId);
      await _safeRemoveSource(style, _routeSourceId);

      final coordinates = widget.routePoints
          .map((point) => [point.longitude, point.latitude])
          .toList();
      final geoJson = jsonEncode({
        'type': 'Feature',
        'properties': const <String, dynamic>{},
        'geometry': {'type': 'LineString', 'coordinates': coordinates},
      });

      await style.addSource(GeoJsonSource(id: _routeSourceId, data: geoJson));
      await style.addLayer(
        LineLayer(
          id: _routeGlowLayerId,
          sourceId: _routeSourceId,
          lineColor: 0x6600B7D8,
          lineWidth: 14.0,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
      );
      await style.addLayer(
        LineLayer(
          id: _routeOutlineLayerId,
          sourceId: _routeSourceId,
          lineColor: 0xFF003D5B,
          lineWidth: 8.5,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
      );
      await style.addLayer(
        LineLayer(
          id: _routeLayerId,
          sourceId: _routeSourceId,
          lineColor: 0xFF19D3FF,
          lineWidth: 5.2,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
      );
    } catch (error) {
      _setLocationMessage('Ruta fluvial activa, mapa recuperando estilo.');
    }
  }

  Future<void> _drawDestinationMarker() async {
    final map = _mapboxMap;
    if (map == null) return;
    final style = map.style;
    try {
      await _safeRemoveLayer(style, _destinationLayerId);
      await _safeRemoveSource(style, _destinationSourceId);
      final destination = widget.destination.toLatLng();
      final geoJson = jsonEncode({
        'type': 'Feature',
        'geometry': {
          'type': 'Point',
          'coordinates': [destination.longitude, destination.latitude],
        },
        'properties': const <String, dynamic>{},
      });
      await style.addSource(
        GeoJsonSource(id: _destinationSourceId, data: geoJson),
      );
      await style.addLayer(
        CircleLayer(
          id: _destinationLayerId,
          sourceId: _destinationSourceId,
          circleRadius: 10,
          circleColor: 0xFF2196F3,
          circleStrokeColor: 0xFFFFFFFF,
          circleStrokeWidth: 3,
        ),
      );
    } catch (_) {}
  }

  Future<void> _drawCurrentGuide() async {
    final map = _mapboxMap;
    final current = _currentLocation;
    if (map == null || current == null || !_mapReady) return;
    final style = map.style;

    try {
      await _safeRemoveLayer(style, _guideConnectorLayerId);
      await _safeRemoveSource(style, _guideConnectorSourceId);

      await _drawGpsToRiverConnector(style);
    } catch (_) {}
  }

  Future<void> _drawGpsToRiverConnector(StyleManager style) async {
    final raw = _rawLocation;
    final current = _currentLocation;
    if (raw == null || current == null) return;

    final gapMeters = _distance.as(ll.LengthUnit.Meter, raw, current);
    if (gapMeters < 12 || gapMeters > 1200) return;

    // El conector evita que el punto guiado sobre el rio se vea suelto del GPS real.
    final connectorGeoJson = jsonEncode({
      'type': 'Feature',
      'properties': const <String, dynamic>{},
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          [raw.longitude, raw.latitude],
          [current.longitude, current.latitude],
        ],
      },
    });
    await style.addSource(
      GeoJsonSource(id: _guideConnectorSourceId, data: connectorGeoJson),
    );
    await style.addLayer(
      LineLayer(
        id: _guideConnectorLayerId,
        sourceId: _guideConnectorSourceId,
        lineColor: 0xCC00A8E8,
        lineWidth: 4.5,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
      ),
    );
  }

  Future<void> _safeRemoveLayer(StyleManager style, String layerId) async {
    try {
      await style.removeStyleLayer(layerId);
    } catch (_) {}
  }

  Future<void> _safeRemoveSource(StyleManager style, String sourceId) async {
    try {
      await style.removeStyleSource(sourceId);
    } catch (_) {}
  }

  void _setLocationMessage(String message) {
    if (!mounted) return;
    _locationMessageTimer?.cancel();
    setState(() => _locationMessage = message);
    _locationMessageTimer = Timer(_statusVisibleDuration, () {
      if (!mounted || _locationMessage != message) return;
      setState(() => _locationMessage = null);
    });
  }

  void _showStaleGpsMessage() {
    final now = DateTime.now();
    final lastNotice = _lastStaleGpsNoticeAt;
    if (lastNotice != null &&
        now.difference(lastNotice) < _staleGpsNoticeCooldown) {
      return;
    }
    _lastStaleGpsNoticeAt = now;
    _setLocationMessage(
      'GPS sin actualizacion reciente. Manteniendo la ruta fluvial.',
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
    final controlBottom = MediaQuery.of(context).padding.bottom + 218;
    final headingLabel = _headingLabel(_currentHeading);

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
                        unawaited(_fitRoute());
                      },
                    ),
                    const SizedBox(height: 12),
                    _RiverNavigationCard(
                      distanceLabel: distanceLabel,
                      etaMinutes: eta,
                      destination: widget.destination.displayName,
                      headingLabel: headingLabel,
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
              bottom: controlBottom,
              child: Column(
                children: [
                  _MapRoundButton(
                    icon: Icons.my_location_rounded,
                    isDark: isDark,
                    isActive: _followUser,
                    onTap: () {
                      setState(() => _followUser = true);
                      unawaited(_moveCameraToNavigation());
                    },
                  ),
                  const SizedBox(height: 10),
                  _MapRoundButton(
                    icon: _is3DMode ? Icons.view_in_ar : Icons.map_outlined,
                    isDark: isDark,
                    isActive: _is3DMode,
                    onTap: () {
                      setState(() => _is3DMode = !_is3DMode);
                      unawaited(_moveCameraToNavigation());
                    },
                  ),
                ],
              ),
            ),
            Positioned(
              left: 16,
              bottom: controlBottom,
              child: SpeedIndicator(
                currentSpeed: _currentSpeedKmh,
                isDark: isDark,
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
    if (_mapError) {
      return Container(
        color: isDark ? const Color(0xFF101010) : const Color(0xFFEAF6FB),
        child: Center(
          child: Text(
            'Recuperando mapa 3D...',
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }

    final current = _currentLocation ?? widget.origin.toLatLng();
    return MapWidget(
      key: const ValueKey<String>('temporary_boat_mapbox_navigation'),
      cameraOptions: CameraOptions(
        center: Point(
          coordinates: Position(current.longitude, current.latitude),
        ),
        zoom: 17.0,
        pitch: 55,
        bearing: _currentHeading,
      ),
      styleUri: _mapStyleUri,
      textureView: true,
      // Mantiene el mismo hosting Android usado por la navegacion del conductor.
      // ignore: experimental_member_use
      androidHostingMode: AndroidPlatformViewHostingMode.TLHC_HC,
      onMapCreated: (map) => unawaited(_onMapCreated(map)),
      onStyleLoadedListener: (_) => unawaited(_onStyleLoaded()),
      onMapLoadErrorListener: _onMapLoadError,
    );
  }

  String _headingLabel(double heading) {
    const labels = ['N', 'NE', 'E', 'SE', 'S', 'SO', 'O', 'NO'];
    final normalized = ((heading % 360) + 360) % 360;
    final index = ((normalized + 22.5) ~/ 45) % labels.length;
    return 'Mirando ${labels[index]}';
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
    required this.headingLabel,
  });

  final String distanceLabel;
  final int etaMinutes;
  final String destination;
  final String headingLabel;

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
            constraints: const BoxConstraints(minWidth: 82),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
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
                const SizedBox(height: 6),
                Text(
                  headingLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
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
    final bottomPadding = MediaQuery.of(context).padding.bottom + 14;
    final background = isDark
        ? Theme.of(context).colorScheme.surfaceContainerLow
        : Theme.of(context).colorScheme.surface;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 10, 20, bottomPadding),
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
          const SizedBox(height: 12),
          Text(
            'Modo fluvial',
            style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          _RouteAddressRow(icon: Icons.radio_button_checked, label: origin),
          const SizedBox(height: 6),
          _RouteAddressRow(icon: Icons.flag_rounded, label: destination),
          const SizedBox(height: 12),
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
