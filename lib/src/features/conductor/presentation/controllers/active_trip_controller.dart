import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_camera.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_puck_renderer.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_preferences.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_provider.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_voice.dart';
import 'package:viax/src/features/conductor/services/driver_route_renderer.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:viax/src/global/services/mapbox_service.dart';
import 'package:viax/src/global/services/app_secrets_service.dart';
import 'package:viax/src/global/services/map_preload_service.dart';
import 'package:viax/src/global/services/trip_persistence_service.dart';
import 'package:viax/src/features/conductor/services/trip_tracking_service.dart';
import 'package:viax/src/core/location/tracking_location_settings.dart';

/// Controlador para la lógica de negocio del viaje activo.
///
/// Separa la lógica del mapa y geolocalización de la UI para
/// mejor mantenimiento y testing.
class ActiveTripController {
  // =========================================================================
  // CONSTANTES
  // =========================================================================

  static bool _mapboxInitialized = false;
  static const String stableMapStyleUri = MapboxStyles.STANDARD;
  static const String _navigationModeKey = 'driver_navigation_mode';

  // =========================================================================
  // ESTADO
  // =========================================================================

  bool isDisposed = false;
  bool mapReady = false;
  bool mapError = false;
  DriverNavigationMode navigationMode = DriverNavigationMode.navigation;
  DriverNavigationPreferences navigationPreferences = const DriverNavigationPreferences();
  final DriverNavigationProvider _navigationProvider = const MapboxDriverNavigationProvider();
  final DriverNavigationVoice _voice = DriverNavigationVoice();
  final DriverTrafficProvider _trafficProvider = const MapboxDriverTrafficProvider();
  final DriverGuidanceProvider _guidanceProvider = const MapboxDriverGuidanceProvider();
  final DriverSpeedLimitProvider _speedLimitProvider = const MapboxDriverSpeedLimitProvider();
  List<double>? _remainingSecondsFromSegment;
  late final Future<void> _preferenceReady;
  Future<void> get preferencesReady => _preferenceReady;
  DriverRouteProgress? _routeProgress;
  geo.Position? _lastFix;
  final DriverNavigationCamera _camera = DriverNavigationCamera();
  Ticker? _cameraTicker;
  Future<void>? _cameraWrite;
  ({CameraOptions? camera, DriverCameraPose puck})? _pendingCamera;
  DriverNavigationPuckRenderer? _puckRenderer;
  StreamSubscription<CompassEvent>? _compassSubscription;
  bool _compassAttempted = false;
  Timer? _compassTimeout;
  DateTime? _lastCameraFrame;
  DateTime? _panelAnimationStart;
  Duration _panelAnimationDuration = Duration.zero;
  double _panelFrom = 0.38;
  List<MapboxStep>? _routeSteps;
  /// Distancia restante sobre la ruta activa, a partir del avance confirmado por GPS.
  double? get remainingRouteMeters {
    final progress = _routeProgress;
    if (driverLocation == null || progress == null || progress.lengthMeters <= 0) {
      return null;
    }
    return (progress.lengthMeters - progress.progressMeters)
        .clamp(0.0, progress.lengthMeters)
        .toDouble();
  }

  /// Estima el tiempo restante en proporción al recorrido pendiente.
  int? get remainingRouteMinutes {
    final progress = _routeProgress;
    final segment = progress?.matchedSegment;
    final seconds = _remainingSecondsFromSegment;
    final durations = _visualRoute?.segmentDurations;
    if (segment != null && progress != null && seconds != null && durations != null &&
        segment < durations.length && segment < seconds.length) {
      return ((seconds[segment] - durations[segment] * progress.segmentFraction) / 60).ceil();
    }
    final remaining = remainingRouteMeters;
    final length = progress?.lengthMeters;
    final duration = _visualRoute?.duration;
    if (remaining == null || length == null || length <= 0 ||
        duration == null || !duration.isFinite || duration <= 0) {
      return null;
    }
    return (duration * remaining / length / 60).ceil();
  }

  bool get hasRouteMatch {
    final progress = _routeProgress;
    final fix = _lastFix;
    return progress?.matchedSegment != null && fix != null &&
        fix.accuracy <= 12 && (progress!.distanceToRoute ?? double.infinity) <= 8;
  }

  double? get nextManeuverMeters => driverLocation == null ? null : _routeProgress?.nextManeuverMeters;
  double? get currentSpeedLimit {
    return _speedLimitProvider.limitAt(_visualRoute, _routeProgress?.reliableSegment);
  }

  String? get currentRoadName {
    final step = _guidanceProvider.stepAt(_routeSteps, _routeProgress?.currentStepIndex);
    final name = step?.name?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  double? get routeProgressFraction => _routeProgress?.progressFraction;

  MapboxStep? get nextManeuver {
    if (driverLocation == null) return null;
    return _guidanceProvider.stepAt(_routeSteps, _routeProgress?.nextManeuverIndex);
  }
  bool toPickup = true; // En camino al punto de recogida
  bool arrivedAtPickup = false; // Llegó al punto, esperando iniciar viaje
  bool loadingRoute = false;
  String? error;

  // Datos de navegación
  double distanceKm = 0; // Distancia ESTIMADA de la ruta
  double distanciaRecorridaKm = 0; // Distancia REAL recorrida (tracking)
  int etaMinutes = 0;
  double currentSpeed = 0;
  double currentBearing = 0;

  bool _darkMap = false;
  double _viewportHeight = 0;
  double _topOverlayHeight = 0;
  double _panelExtent = 0.38;
  double _safeBottom = 0;
  Timer? _ornamentTimer;
  Timer? _gpsRetryTimer;
  Timer? _resumeFollowingTimer;
  Timer? _cameraRetryTimer;
  int _cameraWriteFailures = 0;
  bool _resumeAfterExplore = false;
  Timer? _routeRetryTimer;
  Timer? _trafficTimer;
  List<ll.LatLng>? _routeWaypoints;
  int _trafficRefreshFailures = 0;
  int trafficRefreshAttempts = 0;
  int _initialRouteFailures = 0;
  bool _startingLocation = false;
  bool _navigationSuspended = false;
  bool _ornamentsUpdating = false;
  bool _ornamentsDirty = false;
  List<ll.LatLng>? _routeGeometry;
  int _routeRequestId = 0;
  DriverRouteRenderer? _routeRenderer;
  MapboxRoute? _visualRoute;
  DateTime? _lastReroute;
  Point? _lastRerouteOrigin;
  int _rerouteFailures = 0;
  int _offRouteFixes = 0;

  bool get isFollowingDriver => _camera.follows;
  bool get hasCurrentLocation => _lastFix != null;
  bool get headingUp => _camera.headingUp;
  DriverCameraMode get cameraMode => _camera.mode;

  // Datos de tracking en tiempo real
  double precioActual = 0;
  int tiempoTranscurridoSeg = 0;
  bool trackingActivo = false;

  // Ubicaciones
  Point? driverLocation;
  late final Point pickup;
  late final Point dropoff;

  // Mapa y geolocalización
  MapboxMap? mapboxMap;
  StreamSubscription<geo.Position>? positionStream;

  // Persistencia y GPS acumulativo
  double _accumulatedDistance = 0.0;
  Point? _lastSavedLocation;
  DateTime? _startTime;

  // Servicio de tracking en tiempo real
  final TripTrackingService _trackingService = TripTrackingService();

  // Throttling
  bool _locationTrackingStarted = false;
  int _overviewRequestId = 0;
  int _styleLoadToken = 0;

  // Callback
  final VoidCallback onStateChanged;

  // =========================================================================
  // CONSTRUCTOR
  // =========================================================================

  ActiveTripController({
    required double origenLat,
    required double origenLng,
    required double destinoLat,
    required double destinoLng,
    required this.onStateChanged,
  }) {
    pickup = Point(coordinates: Position(origenLng, origenLat));
    dropoff = Point(coordinates: Position(destinoLng, destinoLat));
    _preferenceReady = _loadNavigationPreference();
  }

  // =========================================================================
  // CICLO DE VIDA
  // =========================================================================

  void dispose() {
    isDisposed = true;
    _voice.stop();
    _styleLoadToken++;
    mapReady = false;
    _ornamentTimer?.cancel();
    _gpsRetryTimer?.cancel();
    _resumeFollowingTimer?.cancel();
    _cameraRetryTimer?.cancel();
    _stopInitialCompass();
    _routeRetryTimer?.cancel();
    _trafficTimer?.cancel();
    _cameraTicker?.dispose();
    _cameraTicker = null;
    _pendingCamera = null;
    unawaited(_stopLocationTracking());
    _cleanupMapResources();
    _cleanupTrackingService();
    if (identical(MapPreloadService.mapInstance, mapboxMap)) {
      MapPreloadService.mapInstance = null;
    }
    mapboxMap = null;
  }

  Future<void> _stopLocationTracking() async {
    final stream = positionStream;
    positionStream = null;
    await stream?.cancel();
  }

  void _cleanupTrackingService() {
    _trackingService.onTrackingUpdate = null;
    _trackingService.onError = null;
    // No detenemos el tracking aquí porque puede ser que el usuario
    // esté navegando fuera temporalmente. El tracking se detiene
    // explícitamente al finalizar o cancelar el viaje.
  }

  void _cleanupMapResources() {
    final renderer = _routeRenderer;
    _routeRenderer = null;
    if (renderer != null) unawaited(renderer.dispose());
    final puck = _puckRenderer;
    _puckRenderer = null;
    if (puck != null) unawaited(puck.dispose());

    try {
      mapboxMap?.location.updateSettings(
        LocationComponentSettings(enabled: false),
      );
    } catch (_) {}
  }

  Future<void> _loadNavigationPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (isDisposed) return;
      navigationMode = DriverNavigationMode.fromKey(prefs.getString(_navigationModeKey));
      _configureCamera(headingUp: prefs.getBool('driver_heading_up') ?? true);
      navigationPreferences = await DriverNavigationPreferences.load();
      if (isDisposed) return;
      onStateChanged();
    } catch (e) {
      debugPrint('No se pudo leer la preferencia de navegación: $e');
    }
  }

  void pauseNavigationVoice() => _voice.stop();

  Future<void> setNavigationPreferences(DriverNavigationPreferences value) async {
    final trafficChanged = navigationPreferences.traffic != value.traffic;
    navigationPreferences = value;
    _scheduleTrafficRefresh();
    if (!value.voice) _voice.stop();
    final renderer = _routeRenderer;
    if (trafficChanged && renderer != null) {
      renderer.showTraffic = value.traffic;
      await renderer.setRoute(_visualRoute, _routeProgress);
      _refreshRouteVisuals();
    }
    if (!isDisposed) onStateChanged();
    await value.save();
  }

  /// Conserva la elección entre viajes y reinicios.
  Future<void> setNavigationMode(DriverNavigationMode mode) async {
    await _preferenceReady;
    if (isDisposed || navigationMode == mode) return;
    navigationMode = mode;
    onStateChanged();
    await _configureStandardStyle();
    if (isDisposed) return;
    await _applyNavigationCamera();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_navigationModeKey, mode.key);
    } catch (e) {
      debugPrint('No se pudo guardar la preferencia de navegación: $e');
    }
  }

  /// Cambia la iluminación sin recargar las capas de la ruta.
  Future<void> updateStyle(bool isDark) async {
    _darkMap = isDark;
    if (mapboxMap == null || isDisposed || !mapReady) return;
    await _configureStandardStyle();
    // Si el tema cambió de nuevo mientras se configuraba el mapa, usar el último valor.
    await _routeRenderer?.setDark(_darkMap);
  }

  Future<void> _configureStandardStyle() async {
    final map = mapboxMap;
    if (map == null || isDisposed || !mapReady) return;
    try {
      final showDetails = navigationMode.shows3dObjects;
      await map.style.setStyleImportConfigProperty('basemap', 'show3dObjects', showDetails);
      // Restablecer los detalles al cambiar de Super 3D a las otras vistas.
      await map.style.setStyleImportConfigProperty('basemap', 'show3dFacades', navigationMode == DriverNavigationMode.super3D);
      await map.style.setStyleImportConfigProperty('basemap', 'show3dLandmarks', showDetails);
      await map.style.setStyleImportConfigProperty('basemap', 'show3dTrees', navigationMode == DriverNavigationMode.super3D);
      if (isDisposed || !identical(map, mapboxMap)) return;
      await map.style.setStyleImportConfigProperty('basemap', 'showPointOfInterestLabels', false);
      await map.style.setStyleImportConfigProperty(
        'basemap', 'lightPreset', _darkMap ? 'night' : 'day',
      );
    } catch (e) {
      debugPrint('No se pudo configurar el estilo de Mapbox: $e');
      if (navigationMode == DriverNavigationMode.super3D && !isDisposed) {
        // Mantener la preferencia guardada y ofrecer una vista operativa.
        navigationMode = DriverNavigationMode.navigation;
        error = 'Super 3D no está disponible. Se activó la vista 2.5D.';
        onStateChanged();
        try {
          await map.style.setStyleImportConfigProperty('basemap', 'show3dObjects', false);
          await map.style.setStyleImportConfigProperty('basemap', 'show3dFacades', false);
          await map.style.setStyleImportConfigProperty('basemap', 'show3dLandmarks', false);
          await map.style.setStyleImportConfigProperty('basemap', 'show3dTrees', false);
        } catch (_) {}
      }
    }
  }

  /// Ajusta el mapa y sus atribuciones al área visible del panel.
  void updateViewportHeight(double height, double safeBottom) {
    if (height <= 0 || ((_viewportHeight - height).abs() < 1 && _safeBottom == safeBottom)) return;
    _viewportHeight = height;
    _safeBottom = safeBottom;
    _scheduleOrnaments();
    if (mapReady && _camera.follows) unawaited(moveCameraToDriver());
  }

  /// Ajusta el encuadre al tamaño real de los controles superiores.
  void updateTopOverlayHeight(double height) {
    if (height <= 0 || (_topOverlayHeight - height).abs() < 1 || isDisposed) return;
    _topOverlayHeight = height;
    if (_camera.follows) _scheduleCameraFrame();
  }

  /// El panel y el GPS comparten un único escritor de cámara.
  void animatePanelExtent(double extent, {required Duration duration}) {
    _panelFrom = _renderedPanelExtent(DateTime.now());
    _panelExtent = extent;
    _panelAnimationDuration = duration;
    _panelAnimationStart = duration == Duration.zero ? null : DateTime.now();
    _scheduleOrnaments();
    _scheduleCameraFrame();
  }

  void updatePanelExtent(double extent) {
    if ((extent - _panelExtent).abs() < 0.001) return;
    _panelAnimationStart = null;
    _panelExtent = extent;
    _scheduleOrnaments();
    _scheduleCameraFrame();
  }

  double _renderedPanelExtent(DateTime now) {
    final start = _panelAnimationStart;
    if (start == null || _panelAnimationDuration == Duration.zero) return _panelExtent;
    final t = (now.difference(start).inMicroseconds /
        _panelAnimationDuration.inMicroseconds).clamp(0.0, 1.0).toDouble();
    if (t >= 1) _panelAnimationStart = null;
    return _panelFrom + (_panelExtent - _panelFrom) * Curves.easeInOutCubic.transform(t);
  }

  void _scheduleOrnaments() {
    _ornamentsDirty = true;
    if (mapboxMap == null || _ornamentTimer != null || _ornamentsUpdating || isDisposed) return;
    _ornamentTimer = Timer(const Duration(milliseconds: 64), () async {
      _ornamentTimer = null;
      _ornamentsDirty = false;
      _ornamentsUpdating = true;
      await _configureMapOrnaments();
      _ornamentsUpdating = false;
      if (_ornamentsDirty) _scheduleOrnaments();
    });
  }


  void onUserMapGesture() {
    if (isDisposed || _navigationSuspended) return;
    // Una pausa después del gesto permite explorar antes de recuperar el seguimiento.
    _resumeAfterExplore = true;
    _resumeFollowingTimer?.cancel();
    _resumeFollowingTimer = Timer(const Duration(seconds: 10), () {
      _resumeFollowingTimer = null;
      if (!isDisposed && !_navigationSuspended && hasCurrentLocation &&
          _camera.mode == DriverCameraMode.freeExplore) {
        unawaited(centerOnDriver());
      }
    });
    _overviewRequestId++;
    if (_camera.mode == DriverCameraMode.freeExplore) return;
    _camera.explore();
    _stopCameraFrames();
    _scheduleCameraFrame();
    onStateChanged();
  }

  void _cancelAutomaticResume() {
    _resumeFollowingTimer?.cancel();
    _resumeFollowingTimer = null;
    _resumeAfterExplore = false;
  }

  // =========================================================================
  // MAPA - INICIALIZACIÓN
  // =========================================================================

  Future<void> onMapCreated(MapboxMap map) async {
    if (isDisposed) return;

    // Registrar el mapa antes de cualquier espera evita perder el evento de estilo.
    mapboxMap = map;
    MapPreloadService.mapInstance = map;
    await _ensureMapboxInitialized();
    if (isDisposed || !identical(map, mapboxMap)) return;
    await _configureMapOrnaments();
    try {
      await Future.wait([
        map.compass.updateSettings(CompassSettings(enabled: false)),
        map.scaleBar.updateSettings(ScaleBarSettings(enabled: false)),
      ]);
    } catch (e) {
      debugPrint('No se pudieron configurar los controles auxiliares: $e');
    }
  }

  Future<void> _ensureMapboxInitialized() async {
    if (_mapboxInitialized) return;

    try {
      final token = AppSecretsService.instance.mapboxToken;
      if (token.isNotEmpty) {
        MapboxOptions.setAccessToken(token);
        _mapboxInitialized = true;
        debugPrint('✅ Mapbox inicializado');
      } else {
        debugPrint('⚠️ Mapbox token no disponible');
      }
    } catch (e) {
      debugPrint('⚠️ Error inicializando Mapbox: $e');
      mapError = true;
      error = 'Error de configuración del mapa';
      onStateChanged();
    }
  }

  Future<void> _configureMapOrnaments() async {
    final map = mapboxMap;
    if (map == null || isDisposed) return;
    try {
      // Los controles nativos quedan sobre el borde real del panel.
      final visibleBottom = math.max(
        _viewportHeight * _renderedPanelExtent(DateTime.now()), _safeBottom,
      ) + 8;
      // En iOS los márgenes nativos parten del área segura del mapa.
      final bottom = defaultTargetPlatform == TargetPlatform.iOS
          ? math.max(0.0, visibleBottom - _safeBottom)
          : visibleBottom;
      await Future.wait([
        map.logo.updateSettings(LogoSettings(
          position: OrnamentPosition.BOTTOM_LEFT, marginLeft: 12, marginBottom: bottom,
        )),
        map.attribution.updateSettings(AttributionSettings(
          position: OrnamentPosition.BOTTOM_RIGHT, marginRight: 12, marginBottom: bottom,
        )),
      ]);
    } catch (e) {
      debugPrint('Error configurando controles del mapa: $e');
    }
  }

  Future<void> onStyleLoaded() async {
    if (isDisposed) return;
    final styleToken = ++_styleLoadToken;

    mapReady = true;
    await _preferenceReady;
    await _configureStandardStyle();
    if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;
    onStateChanged();

    await _wakeRenderer();
    if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;

    await Future.delayed(const Duration(milliseconds: 100));
    if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;

    // Ejecutar tareas de inicialización
    await _quickFocusOnDriver();
    if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;

    await _enableLocationPuck();
    final previousRenderer = _routeRenderer;
    _routeRenderer = null;
    if (previousRenderer != null) await previousRenderer.dispose();
    if (isDisposed || styleToken != _styleLoadToken || mapboxMap == null) return;
    final renderer = DriverRouteRenderer(mapboxMap!.style);
    _routeRenderer = renderer;
    renderer.showTraffic = navigationPreferences.traffic;
    await renderer.initialize(dark: _darkMap);
    if (isDisposed || styleToken != _styleLoadToken) return;
    await renderer.setRoute(_visualRoute, _routeProgress);
    _refreshRouteVisuals();

    if (!_locationTrackingStarted) {
      _locationTrackingStarted = true;
      startLocationTracking();
    }
  }

  Future<void> _wakeRenderer() async {
    if (mapboxMap == null || isDisposed) return;

    try {
      await Future.delayed(const Duration(milliseconds: 50));
      if (mapboxMap == null || isDisposed || !_camera.follows) return;
      _scheduleCameraFrame();
    } catch (e) {
      debugPrint('Renderer warm-up omitido: $e');
    }
  }

  void onMapLoadError(MapLoadingErrorEventData eventData) {
    if (isDisposed) return;
    debugPrint(
      'Error cargando mapa: ${eventData.type} -> ${eventData.message}',
    );

    // Errores de tiles por red/DNS suelen ser transitorios (emulador o conexión).
    // No debemos romper toda la vista de mapa por esto.
    if (eventData.type == MapLoadErrorType.TILE) {
      error = 'Conexión inestable: algunos tiles no cargaron';
      onStateChanged();
      return;
    }

    if (navigationMode == DriverNavigationMode.super3D && mapReady) {
      navigationMode = DriverNavigationMode.navigation;
      error = 'Super 3D no está disponible. Se activó la vista 2.5D.';
      onStateChanged();
      unawaited(_configureStandardStyle().then((_) => _applyNavigationCamera()));
      return;
    }

    mapError = true;
    error = 'Error al cargar el mapa';
    onStateChanged();
  }

  // =========================================================================
  // MAPA - MARCADORES
  // =========================================================================

  void _refreshRouteVisuals() {
    final location = driverLocation;
    unawaited(_routeRenderer?.update(
      pickup: ll.LatLng(pickup.coordinates.lat.toDouble(), pickup.coordinates.lng.toDouble()),
      destination: ll.LatLng(dropoff.coordinates.lat.toDouble(), dropoff.coordinates.lng.toDouble()),
      showingPickup: toPickup || arrivedAtPickup,
      driver: location == null ? null : ll.LatLng(
        location.coordinates.lat.toDouble(), location.coordinates.lng.toDouble()),
      nextIndex: arrivedAtPickup || location == null ? null : _routeProgress?.nextManeuverIndex,
      nextMeters: arrivedAtPickup || location == null ? null : _routeProgress?.nextManeuverMeters,
    ));
  }

  Future<void> retryLocation() async {
    if (isDisposed || _startingLocation || _navigationSuspended) return;
    _gpsRetryTimer?.cancel();
    await _stopLocationTracking();
    if (isDisposed || _navigationSuspended) return;
    _locationTrackingStarted = true;
    await startLocationTracking();
  }

  Future<void> startLocationTracking() async {
    if (isDisposed || _startingLocation || _navigationSuspended) return;
    _startingLocation = true;
    try {
      final serviceEnabled = await geo.Geolocator.isLocationServiceEnabled();
      if (isDisposed) return;

      if (!serviceEnabled) {
        _setDefaultLocation('Activa el GPS para navegación');
        return;
      }

      var permission = await geo.Geolocator.checkPermission();
      if (isDisposed) return;

      if (permission == geo.LocationPermission.denied) {
        permission = await geo.Geolocator.requestPermission();
        if (isDisposed) return;
      }

      if (permission == geo.LocationPermission.deniedForever ||
          permission == geo.LocationPermission.denied) {
        _setDefaultLocation('Permisos de ubicación requeridos');
        return;
      }

      // Obtener posición actual
      final pos = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      if (isDisposed || _navigationSuspended) return;

      _updateDriverPosition(pos);
      // Enfocar antes de esperar Directions y mantener el GPS activo durante la consulta.
      await _quickFocusOnDriver();
      if (isDisposed || _navigationSuspended) return;

      // Iniciar stream de posición
      positionStream =
          geo.Geolocator.getPositionStream(
            locationSettings: trackingLocationSettings(
              accuracy: geo.LocationAccuracy.bestForNavigation,
              distanceFilter: 5,
              navigation: true,
            ),
          ).listen(
            _onPositionUpdate,
            onError: (Object e) {
              debugPrint('Se perdió la ubicación del conductor: $e');
              if (isDisposed) return;
              _setDefaultLocation('Se perdió la señal GPS. Reintentando.');
              _gpsRetryTimer?.cancel();
              _gpsRetryTimer = Timer(const Duration(seconds: 10), retryLocation);
            },
            cancelOnError: true,
          );
      unawaited(loadRoute());
    } catch (e) {
      if (isDisposed) return;
      _setDefaultLocation('No se pudo obtener tu ubicación');
      _gpsRetryTimer?.cancel();
      _gpsRetryTimer = Timer(const Duration(seconds: 10), retryLocation);
    } finally {
      _startingLocation = false;
    }
  }

  void _setDefaultLocation(String errorMessage) {
    // Conservar la última posición visible hasta recuperar una señal válida.
    _lastFix = null;
    _camera.locationUnavailable();
    _stopCameraFrames();
    currentSpeed = 0;
    _refreshRouteVisuals();
    error = errorMessage;
    onStateChanged();
  }

  void _updateDriverPosition(geo.Position pos) {
    if (!pos.latitude.isFinite || !pos.longitude.isFinite ||
        pos.latitude.abs() > 90 || pos.longitude.abs() > 180) {
      return;
    }
    if (_lastFix != null && !pos.timestamp.isAfter(_lastFix!.timestamp)) return;
    if (!pos.accuracy.isFinite || pos.accuracy <= 0 || pos.accuracy > 50) {
      if (_lastFix != null || error != 'Buscando señal GPS confiable') {
        _setDefaultLocation('Buscando señal GPS confiable');
      }
      return;
    }
    _lastFix = pos;
    driverLocation = Point(coordinates: Position(pos.longitude, pos.latitude));
    if (error == 'Se perdió la señal GPS. Reintentando.' ||
        error == 'No se pudo obtener tu ubicación' ||
        error == 'Activa el GPS para navegación' ||
        error == 'Permisos de ubicación requeridos' ||
        error == 'Buscando señal GPS confiable') {
      error = null;
    }
    currentSpeed = pos.speed.isFinite && pos.speed > 0 ? pos.speed * 3.6 : 0;
    final raw = ll.LatLng(pos.latitude, pos.longitude);
    _routeProgress?.update(raw, pos.accuracy, heading: pos.heading, speed: pos.speed);
    final maneuver = nextManeuver;
    final meters = nextManeuverMeters;
    final index = _routeProgress?.nextManeuverIndex;
    if (navigationPreferences.voice && !arrivedAtPickup &&
        _routeProgress?.matchedSegment != null && maneuver != null &&
        meters != null && index != null) {
      _voice.maneuver(_routeRequestId, index, meters, maneuver.instruction);
    }
    _refreshRouteVisuals();
    _checkOffRoute(pos);
    final progress = _routeProgress;
    final snapped = progress?.snappedPosition;
    final routeBearing = _routeBearing;
    final accepted = _camera.update(
      position: raw,
      accuracy: pos.accuracy,
      speed: pos.speed,
      timestamp: pos.timestamp,
      now: DateTime.now(),
      gpsBearing: pos.heading,
      bearingAccuracy: pos.headingAccuracy,
      routeBearing: routeBearing,
      matchedPosition: snapped,
    );
    if (accepted) {
      currentBearing = _camera.course;
      _cameraWriteFailures = 0;
      _configureCamera();
      _scheduleCameraFrame();
      if (_resumeAfterExplore && _resumeFollowingTimer == null &&
          _camera.mode == DriverCameraMode.freeExplore) {
        unawaited(centerOnDriver());
      }
      if (_camera.hasCourse) {
        _stopInitialCompass();
      } else {
        _startInitialCompass();
      }
    }
    onStateChanged();
  }

  void _startInitialCompass() {
    // En iOS el complemento entrega norte verdadero. En Android puede ser magnético.
    if (_compassAttempted || kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return;
    _compassAttempted = true;
    final events = FlutterCompass.events;
    if (events == null) return;
    _compassSubscription = events.listen((event) {
      final heading = event.heading;
      final accuracy = event.accuracy;
      if (isDisposed || heading == null || accuracy == null) return;
      if (_camera.seedFromCompass(heading, accuracy, DateTime.now())) {
        currentBearing = _camera.course;
        _scheduleCameraFrame();
        _stopInitialCompass();
      }
    }, onError: (Object _) => _stopInitialCompass());
    _compassTimeout = Timer(const Duration(seconds: 10), _stopInitialCompass);
  }

  void _stopInitialCompass() {
    _compassTimeout?.cancel();
    _compassTimeout = null;
    unawaited(_compassSubscription?.cancel());
    _compassSubscription = null;
  }

  /// Usa la tangente de una coincidencia cercana incluso al iniciar detenido.
  double? get _routeBearing {
    final progress = _routeProgress;
    final fix = _lastFix;
    if (fix == null || fix.accuracy > 12 ||
        (fix.speed.isFinite && fix.speed >= 2 && progress?.reliableSegment == null) ||
        progress == null || progress.matchedSegment == null ||
        progress.lengthMeters <= 0 || (progress.distanceToRoute ?? double.infinity) > 8) {
      return null;
    }
    final here = progress.pointAt(progress.progressMeters);
    final ahead = progress.pointAt(progress.progressMeters + 8);
    if (const ll.Distance().as(ll.LengthUnit.Meter, here, ahead) < 2) return null;
    return const ll.Distance().bearing(here, ahead);
  }

  // Confirmar varios puntos precisos antes de solicitar un recálculo.
  void _checkOffRoute(geo.Position position) {
    final distance = _routeProgress?.distanceToRoute;
    if (arrivedAtPickup || loadingRoute ||
        !position.accuracy.isFinite || position.accuracy <= 0 || position.accuracy > 25 ||
        distance == null || distance < math.max(45, position.accuracy * 2) ||
        ((!position.speed.isFinite || position.speed < 1) && distance < 80)) {
      _offRouteFixes = 0;
      return;
    }
    // Si una vía no es accesible desde el GPS, evitar recalcular sin desplazamiento.
    final origin = _lastRerouteOrigin;
    final current = driverLocation;
    if (origin != null && current != null && _rerouteFailures == 0 &&
        calculateDistance(origin, current) < 30) {
      _offRouteFixes = 0;
      return;
    }
    _offRouteFixes++;
    final now = DateTime.now();
    final retryDelay = Duration(seconds: math.min(300, 45 * (1 << math.min(_rerouteFailures, 3))));
    if (_offRouteFixes < 3 ||
        (_lastReroute != null && now.difference(_lastReroute!) < retryDelay)) {
      return;
    }
    _offRouteFixes = 0;
    _lastReroute = now;
    _lastRerouteOrigin = current;
    unawaited(loadRoute(forceRefresh: true));
  }

  void _onPositionUpdate(geo.Position pos) async {
    if (isDisposed) return;

    _updateDriverPosition(pos);

    final now = DateTime.now();

    // --- LÓGICA DE ACUMULACIÓN GPS (Durante el viaje) ---
    if (!toPickup && !arrivedAtPickup) {
      _processGpsAccumulation(pos, now);
    }

  }


  void _processGpsAccumulation(geo.Position pos, DateTime now) {
    // Si es la primera vez
    if (_lastSavedLocation == null) {
      _lastSavedLocation = Point(
        coordinates: Position(pos.longitude, pos.latitude),
      );
      return;
    }

    if (_lastSavedLocation == null) return;

    // Calcular distancia desde último punto guardado
    final currentPoint = Point(
      coordinates: Position(pos.longitude, pos.latitude),
    );
    final dist = calculateDistance(_lastSavedLocation!, currentPoint);

    // Filtrar jitter: Solo acumular si se movió > 30 metros
    if (dist > 30) {
      _accumulatedDistance += (dist / 1000.0); // Convertir a KM
      _lastSavedLocation = currentPoint;

      // Actualizar UI
      distanceKm = _accumulatedDistance;

      // Persistir progreso
      TripPersistenceService().updateTripProgress(
        distanceKm: _accumulatedDistance,
      );

      onStateChanged();
    }
  }

  // Mapbox renderiza el modelo sobre la ubicación geográfica y anima el rumbo.
  Future<void> _enableLocationPuck() async {
    final map = mapboxMap;
    if (map == null || isDisposed) return;
    final previous = _puckRenderer;
    _puckRenderer = null;
    if (previous != null) await previous.dispose();
    if (isDisposed || !identical(map, mapboxMap)) return;
    final renderer = DriverNavigationPuckRenderer(map.style);
    try {
      await renderer.initialize();
      if (isDisposed || !identical(map, mapboxMap)) {
        await renderer.dispose();
        return;
      }
      await map.location.updateSettings(LocationComponentSettings(enabled: false));
      _puckRenderer = renderer;
      _scheduleCameraFrame();
    } catch (_) {
      await renderer.dispose();
      // Mantener un indicador visible si el estilo no admite la capa de modelos.
      await _enableNativeLocationPuck();
    }
  }

  Future<void> _enableNativeLocationPuck() async {
    final map = mapboxMap;
    if (map == null || isDisposed) return;
    try {
      await map.location.updateSettings(LocationComponentSettings(
        enabled: true,
        pulsingEnabled: false,
        showAccuracyRing: false,
        puckBearingEnabled: true,
        puckBearing: PuckBearing.COURSE,
        locationPuck: LocationPuck(locationPuck3D: LocationPuck3D(
          modelUri: 'asset://assets/models/driver_navigation_puck_contact.glb',
          // Escala en pantalla independiente del nivel de zoom.
          modelScaleMode: ModelScaleMode.VIEWPORT,
          modelScale: DriverNavigationPuckRenderer.viewportScale,
          // La capa y el respaldo comparten la orientación del frente del GLB.
          modelRotation: DriverNavigationPuckRenderer.nativeRotation,
          // Separar la base del modelo de las líneas apoyadas en el suelo.
          modelTranslation: [0.0, 0.0, 0.5],
          modelElevationReference: ModelElevationReference.GROUND,
          modelCastShadows: false,
          // Mantener los colores del indicador bajo la luz nocturna de Mapbox.
          modelReceiveShadows: false,
          modelEmissiveStrength: 1.0,
        )),
      ));
    } catch (e) {
      debugPrint('No se pudo habilitar el indicador 3D: $e');
    }
  }


  // =========================================================================
  // CÁMARA
  // =========================================================================

  MbxEdgeInsets _navigationPadding(DateTime now) {
    final padding = DriverNavigationFraming.padding(
      _viewportHeight, _renderedPanelExtent(now),
      overlayTop: _topOverlayHeight > 0 ? _topOverlayHeight + 8 : null,
    );
    return MbxEdgeInsets(top: padding.top, bottom: padding.bottom, left: 0, right: 0);
  }

  void _configureCamera({bool? headingUp}) {
    _camera.configure(
      zoom: navigationMode.navigationZoom(currentSpeed, nextManeuverMeters),
      pitch: navigationMode.navigationPitch(nextManeuverMeters),
      now: DateTime.now(),
      headingUp: headingUp,
    );
  }

  Future<void> setHeadingUp(bool value) async {
    if (isDisposed || value == _camera.headingUp) return;
    _configureCamera(headingUp: value);
    if (_camera.follows) {
      _scheduleCameraFrame();
    } else {
      final map = mapboxMap;
      if (map != null && mapReady) {
        try {
          await _cameraWrite;
          if (!isDisposed && identical(map, mapboxMap) && !_camera.follows) {
            await map.cancelCameraAnimation();
            await map.setCamera(CameraOptions(bearing: value ? _camera.course : 0));
          }
        } catch (_) {}
      }
    }
    if (isDisposed) return;
    onStateChanged();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('driver_heading_up', value);
    } catch (_) {}
  }

  void _stopCameraFrames() {
    _cameraRetryTimer?.cancel();
    _cameraRetryTimer = null;
    _pendingCamera = null;
    if (_cameraTicker?.isActive ?? false) _cameraTicker!.stop();
  }

  void _scheduleCameraFrame() {
    if (isDisposed || !mapReady || !_camera.hasTarget) return;
    _cameraTicker ??= Ticker(_onCameraTick, debugLabel: 'Cámara de navegación');
    if (!_cameraTicker!.isActive) _cameraTicker!.start();
  }

  void _onCameraTick(Duration elapsed) {
    if (isDisposed || !mapReady) {
      _stopCameraFrames();
      return;
    }
    final now = DateTime.now();
    final reducedMotion = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (reducedMotion) {
      _camera.finish();
      _panelAnimationStart = null;
    }
    final pose = _camera.follows ? _camera.sample(now) : null;
    final puck = _camera.puckSample(now);
    final panelWasAnimating = _panelAnimationStart != null;
    _renderedPanelExtent(now);
    final panelAnimating = _panelAnimationStart != null;
    if (panelWasAnimating) _scheduleOrnaments();
    if (puck != null && (_lastCameraFrame == null ||
        now.difference(_lastCameraFrame!) >= const Duration(milliseconds: 33))) {
      _lastCameraFrame = now;
      _pendingCamera = (
        camera: pose == null ? null : CameraOptions(
          center: Point(coordinates: Position(pose.position.longitude, pose.position.latitude)),
          bearing: pose.bearing, zoom: pose.zoom, pitch: pose.pitch,
          padding: _navigationPadding(now),
        ),
        puck: puck,
      );
      _drainCameraWrites();
    }
    if ((!_camera.animating(now) && !_camera.puckAnimating(now) && !panelAnimating) ||
        reducedMotion || _camera.mode == DriverCameraMode.locationUnavailable) {
      // Publicar el último fotograma aunque se haya limitado su frecuencia.
      if (puck != null && _camera.mode != DriverCameraMode.locationUnavailable) {
        _pendingCamera = (
          camera: pose == null ? null : CameraOptions(
            center: Point(coordinates: Position(pose.position.longitude, pose.position.latitude)),
            bearing: pose.bearing, zoom: pose.zoom, pitch: pose.pitch,
            padding: _navigationPadding(now),
          ),
          puck: puck,
        );
        _drainCameraWrites();
      }
      _cameraTicker?.stop();
    }
  }

  void _drainCameraWrites() {
    if (_cameraWrite != null) return;
    final map = mapboxMap;
    if (map == null || !mapReady || isDisposed) return;
    _cameraWrite = _writeCameraFrames(map).whenComplete(() {
      _cameraWrite = null;
      if (_pendingCamera != null && !isDisposed) _drainCameraWrites();
    });
  }

  Future<void> _writeCameraFrames(MapboxMap map) async {
    while (!isDisposed && identical(map, mapboxMap)) {
      final next = _pendingCamera;
      if (next == null) return;
      _pendingCamera = null;
      try {
        if (next.camera != null && _camera.follows) {
          await map.setCamera(next.camera!);
          _cameraWriteFailures = 0;
          _cameraRetryTimer?.cancel();
          _cameraRetryTimer = null;
        }
      } catch (e) {
        if (!isDisposed && _camera.follows) {
          debugPrint('No se pudo actualizar la cámara: $e');
          _cameraWriteFailures++;
          if (_cameraWriteFailures <= 3 && _cameraRetryTimer == null) {
            // Reintentar la última pose si Mapbox aún está preparando el mapa.
            _cameraRetryTimer = Timer(const Duration(milliseconds: 400), () {
              _cameraRetryTimer = null;
              if (!isDisposed && _camera.follows) _scheduleCameraFrame();
            });
          }
        }
      }
      final renderer = _puckRenderer;
      try {
        await renderer?.update(next.puck);
      } catch (_) {
        if (identical(renderer, _puckRenderer) && renderer != null) {
          _puckRenderer = null;
          await renderer.dispose();
          await _enableNativeLocationPuck();
        }
      }
    }
  }

  Future<void> _applyNavigationCamera() async {
    _configureCamera();
    if (_camera.follows) {
      _scheduleCameraFrame();
      return;
    }
    final map = mapboxMap;
    final requestId = _overviewRequestId;
    if (map == null || !mapReady) return;
    try {
      await _cameraWrite;
      if (isDisposed || !identical(map, mapboxMap) ||
          requestId != _overviewRequestId || _camera.follows) {
        return;
      }
      await map.cancelCameraAnimation();
      await map.setCamera(CameraOptions(pitch: navigationMode.pitch));
    } catch (_) {}
  }

  Future<void> _quickFocusOnDriver() async {
    _configureCamera();
    if (_camera.follows) _scheduleCameraFrame();
  }

  Future<void> moveCameraToDriver() async {
    if (!_camera.follows) return;
    _configureCamera();
    _scheduleCameraFrame();
  }

  void suspendNavigationCamera() {
    _cancelAutomaticResume();
    _navigationSuspended = true;
    _gpsRetryTimer?.cancel();
    _stopInitialCompass();
    if (!_camera.hasCourse) _compassAttempted = false;
    unawaited(_stopLocationTracking());
    _lastFix = null;
    currentSpeed = 0;
    _camera.locationUnavailable();
    _stopCameraFrames();
    if (!isDisposed) onStateChanged();
  }

  Future<void> resumeNavigationCamera() async {
    _navigationSuspended = false;
    if (isDisposed || !_locationTrackingStarted) return;
    await retryLocation();
  }

  Future<void> fitRouteInView() async {
    final map = mapboxMap;
    final location = driverLocation;
    if (map == null || location == null || isDisposed || !mapReady ||
        _viewportHeight <= 0) {
      return;
    }

    _cancelAutomaticResume();
    final requestId = ++_overviewRequestId;
    final wasFollowing = _camera.follows;
    _camera.overview();
    _stopCameraFrames();
    onStateChanged();

    bool isCurrentRequest() =>
        !isDisposed && mapReady && identical(map, mapboxMap) &&
        requestId == _overviewRequestId;

    try {
      await _cameraWrite;
      await map.cancelCameraAnimation();
      if (!isCurrentRequest()) return;

      final target = toPickup || arrivedAtPickup ? pickup : dropoff;
      final bounds = _calculateBounds(location, target);
      final cameraPadding = MbxEdgeInsets(top: 0, bottom: 0, left: 0, right: 0);
      // El margen de la cámara de navegación no debe sumarse al de la ruta.
      final camera = await map.cameraForCoordinatesPadding(
        [bounds.southwest, bounds.northeast],
        CameraOptions(padding: cameraPadding, bearing: 0, pitch: 0),
        MbxEdgeInsets(
          top: (_topOverlayHeight > 0 ? _topOverlayHeight + 8 : _viewportHeight * 0.25)
              .clamp(0.0, _viewportHeight * 0.55).toDouble(),
          left: 32,
          bottom: (_viewportHeight * _panelExtent + 44).clamp(0.0, _viewportHeight * 0.65).toDouble(),
          right: 32,
        ),
        18.0,
        null,
      );
      if (!isCurrentRequest()) return;
      if (camera.center == null || camera.zoom == null) {
        throw StateError('Mapbox no pudo calcular la vista de la ruta');
      }

      camera.padding = cameraPadding;
      if (WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
        await map.setCamera(camera);
      } else {
        await map.easeTo(camera, MapAnimationOptions(duration: 1200, startDelay: 0));
      }
    } catch (e) {
      debugPrint('Error ajustando vista: $e');
      if (isCurrentRequest() && wasFollowing) {
        await centerOnDriver();
      }
    }
  }

  CoordinateBounds _calculateBounds(Point p1, Point p2) {
    // Incluir las curvas de la ruta para que la vista general no las recorte.
    var west = math.min(p1.coordinates.lng.toDouble(), p2.coordinates.lng.toDouble());
    var east = math.max(p1.coordinates.lng.toDouble(), p2.coordinates.lng.toDouble());
    var south = math.min(p1.coordinates.lat.toDouble(), p2.coordinates.lat.toDouble());
    var north = math.max(p1.coordinates.lat.toDouble(), p2.coordinates.lat.toDouble());
    final geometry = _routeGeometry ?? const <ll.LatLng>[];
    final firstSegment = _routeProgress?.matchedSegment ?? 0;
    for (var i = firstSegment.clamp(0, geometry.length); i < geometry.length; i++) {
      final point = geometry[i];
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
    }
    return CoordinateBounds(
      southwest: Point(
        coordinates: Position(west, south),
      ),
      northeast: Point(
        coordinates: Position(east, north),
      ),
      infiniteBounds: false,
    );
  }

  // =========================================================================
  // RUTA
  // =========================================================================

  // La actualización periódica es opcional y conserva la geometría original.
  void _scheduleTrafficRefresh() {
    _trafficTimer?.cancel();
    _trafficTimer = null;
    if (isDisposed || toPickup || arrivedAtPickup ||
        !navigationPreferences.traffic || !navigationPreferences.liveTraffic ||
        _visualRoute == null || _routeWaypoints == null) {
      return;
    }
    final minutes = _trafficRefreshFailures == 0
        ? 10 : math.min(60, 10 * (1 << math.min(_trafficRefreshFailures, 3)));
    _trafficTimer = Timer(Duration(minutes: minutes), () {
      _trafficTimer = null;
      unawaited(_refreshTraffic());
    });
  }

  Future<void> _refreshTraffic() async {
    final waypoints = _routeWaypoints;
    final original = _visualRoute;
    final request = _routeRequestId;
    if (isDisposed || toPickup || arrivedAtPickup || loadingRoute ||
        !navigationPreferences.traffic || !navigationPreferences.liveTraffic ||
        waypoints == null || original == null) {
      return;
    }
    trafficRefreshAttempts++;
    try {
      final updated = await _trafficProvider.refreshTraffic(waypoints);
      if (isDisposed || request != _routeRequestId ||
          !identical(original, _visualRoute) ||
          !navigationPreferences.traffic || !navigationPreferences.liveTraffic) {
        return;
      }
      // Solo aceptar datos de segmentos que correspondan a la misma geometría.
      final sameGeometry = updated != null &&
          updated.geometry.length == original.geometry.length &&
          updated.geometry.asMap().entries.every((entry) =>
            const ll.Distance().as(ll.LengthUnit.Meter, entry.value,
                original.geometry[entry.key]) <= 1);
      if (!sameGeometry || updated.congestion == null) {
        _trafficRefreshFailures++;
        return;
      }
      _trafficRefreshFailures = 0;
      _visualRoute = updated;
      etaMinutes = updated.durationMinutes.ceil();
      _remainingSecondsFromSegment = null;
      final durations = updated.segmentDurations;
      if (durations != null && durations.length == updated.geometry.length - 1) {
        final remaining = List<double>.filled(durations.length, 0);
        var total = 0.0;
        for (var i = durations.length - 1; i >= 0; i--) {
          total += durations[i];
          remaining[i] = total;
        }
        _remainingSecondsFromSegment = total > 0 ? remaining : null;
      }
      await _routeRenderer?.setRoute(updated, _routeProgress);
      _refreshRouteVisuals();
      if (!isDisposed) onStateChanged();
    } catch (_) {
      _trafficRefreshFailures++;
    } finally {
      if (!isDisposed && request == _routeRequestId) _scheduleTrafficRefresh();
    }
  }

  // Recuperar una ruta inicial fallida aun cuando el conductor esté detenido.
  void _scheduleInitialRouteRetry(int requestId) {
    if (isDisposed || requestId != _routeRequestId ||
        _visualRoute != null || arrivedAtPickup || _initialRouteFailures >= 3) {
      return;
    }
    _routeRetryTimer?.cancel();
    final delay = Duration(seconds: 10 * (1 << _initialRouteFailures));
    _initialRouteFailures++;
    _routeRetryTimer = Timer(delay, () {
      _routeRetryTimer = null;
      if (!isDisposed && requestId == _routeRequestId &&
          _visualRoute == null && !arrivedAtPickup) {
        unawaited(loadRoute());
      }
    });
  }

  Future<void> retryRoute() async {
    if (isDisposed || loadingRoute || driverLocation == null) return;
    _initialRouteFailures = 0;
    await loadRoute();
  }

  Future<void> loadRoute({bool forceRefresh = false}) async {
    if (driverLocation == null || isDisposed) return;

    _routeRetryTimer?.cancel();
    _trafficTimer?.cancel();
    final requestId = ++_routeRequestId;
    loadingRoute = true;
    error = null;
    onStateChanged();

    final target = toPickup || arrivedAtPickup ? pickup : dropoff;
    final waypoints = [
      ll.LatLng(
        driverLocation!.coordinates.lat.toDouble(),
        driverLocation!.coordinates.lng.toDouble(),
      ),
      ll.LatLng(
        target.coordinates.lat.toDouble(),
        target.coordinates.lng.toDouble(),
      ),
    ];

    try {
      // Una solicitud por ruta o recálculo, sin consultas por cada posición GPS.
      final route = await _navigationProvider.route(
        waypoints,
        refresh: forceRefresh || _visualRoute == null,
        isCurrent: () => !isDisposed && requestId == _routeRequestId,
      );
      if (isDisposed || requestId != _routeRequestId) return;

      if (route == null || route.geometry.length < 2) {
        if (forceRefresh) _rerouteFailures++;
        loadingRoute = false;
        error = 'No se pudo calcular la ruta';
        _scheduleInitialRouteRetry(requestId);
        _scheduleTrafficRefresh();
        onStateChanged();
        return;
      }

      _rerouteFailures = 0;
      _initialRouteFailures = 0;
      distanceKm = route.distanceKm;
      etaMinutes = route.durationMinutes.ceil();
      _routeGeometry = route.geometry;
      _routeSteps = route.steps;
      _routeProgress = DriverRouteProgress(
        route.geometry, (route.steps ?? const <MapboxStep>[]).map((step) => step.location).toList(),
      );
      final fix = _lastFix;
      if (fix != null) {
        _routeProgress!.update(ll.LatLng(fix.latitude, fix.longitude), fix.accuracy,
            heading: fix.heading, speed: fix.speed);
        final bearing = _routeBearing;
        if (bearing != null) {
          _camera.alignToRouteIfUnknown(bearing, DateTime.now());
          currentBearing = _camera.course;
          _scheduleCameraFrame();
        }
      }
      _visualRoute = route;
      _routeWaypoints = List.of(waypoints);
      _trafficRefreshFailures = 0;
      _scheduleTrafficRefresh();
      final durations = route.segmentDurations;
      _remainingSecondsFromSegment = null;
      if (durations != null) {
        final remaining = List<double>.filled(durations.length, 0);
        var total = 0.0;
        for (var i = durations.length - 1; i >= 0; i--) {
          total += durations[i];
          remaining[i] = total;
        }
        if (total > 0) _remainingSecondsFromSegment = remaining;
      }
      if (forceRefresh && navigationPreferences.voice) {
        _voice.message('Ruta recalculada');
      }
      loadingRoute = false;
      onStateChanged();

      await _routeRenderer?.setRoute(route, _routeProgress);
      _refreshRouteVisuals();
    } catch (e) {
      if (isDisposed || requestId != _routeRequestId) return;
      loadingRoute = false;
      if (forceRefresh) _rerouteFailures++;
      error = 'Error al calcular la ruta';
      _scheduleInitialRouteRetry(requestId);
      _scheduleTrafficRefresh();
      onStateChanged();
    }
  }

  Future<void> centerOnDriver() async {
    final map = mapboxMap;
    if (map == null || !mapReady || isDisposed) return;
    if (!_camera.hasTarget || !hasCurrentLocation) {
      unawaited(retryLocation());
      return;
    }
    _cancelAutomaticResume();
    final requestId = ++_overviewRequestId;
    _camera.explore();
    _stopCameraFrames();
    try {
      await _cameraWrite;
      await map.cancelCameraAnimation();
      final state = await map.getCameraState();
      if (isDisposed || !identical(map, mapboxMap) || requestId != _overviewRequestId) return;
      _configureCamera();
      final from = DriverCameraPose(
        ll.LatLng(state.center.coordinates.lat.toDouble(), state.center.coordinates.lng.toDouble()),
        state.bearing, state.zoom, state.pitch,
      );
      _camera.recenter(DateTime.now(), from: from);
      onStateChanged();
      _scheduleCameraFrame();
    } catch (_) {
      if (!isDisposed && requestId == _overviewRequestId) {
        _camera.recenter(DateTime.now());
        onStateChanged();
        _scheduleCameraFrame();
      }
    }
  }

  /// Marca que el conductor llegó al punto de recogida.
  /// Ahora espera que el cliente se suba antes de iniciar el viaje.
  Future<void> onArrivedPickup() async {
    if (!toPickup || isDisposed) return;

    // Cambiar estado: llegó al punto, espera al cliente
    _trafficTimer?.cancel();
    _routeRequestId++;
    loadingRoute = false;
    toPickup = false;
    arrivedAtPickup = true;
    if (navigationPreferences.voice) _voice.message('Has llegado al punto de recogida');
    onStateChanged();

    // Mantener el marcador de recogida y seguir al conductor durante la espera.
    _refreshRouteVisuals();
    if (_camera.follows) await _applyNavigationCamera();
  }

  /// Inicia el viaje una vez que el cliente se subió.
  /// Recalcula la ruta hacia el destino e inicia tracking en tiempo real.
  Future<void> onStartTrip() async {
    if (!arrivedAtPickup || isDisposed) return;

    // Cambiar estado: viaje en curso hacia destino
    arrivedAtPickup = false;
    onStateChanged();

    // La ruta anterior corresponde a la recogida.
    _initialRouteFailures = 0;
    _lastRerouteOrigin = null;
    _lastReroute = null;
    _rerouteFailures = 0;
    _visualRoute = null;
    _routeGeometry = null;
    _routeProgress = null;
    await _routeRenderer?.setRoute(null, null);
    _refreshRouteVisuals();
    // Recalcular la ruta hacia el destino.
    await loadRoute();
    if (_camera.follows) await moveCameraToDriver();

    // INICIAR PERSISTENCIA LOCAL
    _startTime = DateTime.now();
    _accumulatedDistance = 0.0;
    _lastSavedLocation = driverLocation;
  }

  /// Inicia el tracking en tiempo real hacia el servidor
  /// Llamar desde la pantalla con los IDs del viaje
  /// [startTime] - Tiempo de inicio del viaje (para sincronizar cronómetro)
  Future<void> startRealTimeTracking({
    required int solicitudId,
    required int conductorId,
    DateTime? startTime,
  }) async {
    debugPrint(
      '🚀 [Controller] Iniciando tracking en tiempo real para viaje $solicitudId',
    );

    // Usar el tiempo proporcionado o crear uno nuevo
    _startTime = startTime ?? DateTime.now();
    trackingActivo = true;

    // Configurar callbacks del servicio de tracking
    _trackingService.onTrackingUpdate = (data) {
      distanciaRecorridaKm = data.distanciaKm; // Distancia REAL recorrida
      tiempoTranscurridoSeg = data.tiempoSegundos;
      precioActual = data.precioActual;
      // La velocidad del mapa se conserva desde el GPS local más reciente.
      onStateChanged();
    };

    _trackingService.onError = (error) {
      debugPrint('⚠️ [Controller] Error de tracking: $error');
    };

    // Iniciar tracking con el servicio - SINCRONIZADO con el tiempo de la pantalla
    await _trackingService.startTracking(
      solicitudId: solicitudId,
      conductorId: conductorId,
      faseViaje: 'hacia_destino',
      startTime: _startTime,
    );

    // También guardar en persistencia local
    await TripPersistenceService().saveActiveTrip(
      tripId: solicitudId,
      role: 'conductor',
      startTime: _startTime!,
      initialDistance: 0.0,
    );

    onStateChanged();
  }

  /// Finaliza el tracking y obtiene el precio final
  /// [tiempoRealSegundos] - Tiempo real medido desde inicio hasta fin del viaje
  Future<TrackingFinalResult?> finalizeTracking({
    int? tiempoRealSegundos,
  }) async {
    if (!trackingActivo) {
      debugPrint('⚠️ [Controller] Tracking no estaba activo al finalizar');
      // Retornar resultado con la distancia acumulada local
      final tiempoFinal = tiempoRealSegundos ?? tiempoTranscurridoSeg;
      return TrackingFinalResult(
        success: true,
        precioFinal: precioActual,
        distanciaRealKm: distanciaRecorridaKm,
        tiempoRealMin: (tiempoFinal / 60).ceil(),
        tiempoRealSeg: tiempoFinal,
        diferenciaPrecio: 0,
        mensaje: 'Datos locales (tracking no activo)',
      );
    }

    debugPrint(
      '📊 [Controller] Finalizando tracking con tiempo real: ${tiempoRealSegundos}s',
    );

    final result = await _trackingService.finalizeTracking(
      tiempoRealSegundos: tiempoRealSegundos,
    );

    if (result != null && result.success) {
      precioActual = result.precioFinal;
      distanciaRecorridaKm = result.distanciaRealKm;
      trackingActivo = false;
      onStateChanged();

      // Limpiar persistencia local
      await TripPersistenceService().clearActiveTrip();
    }

    return result;
  }

  /// Detiene el tracking sin finalizar (para cancelaciones)
  Future<void> stopTracking() async {
    await _trackingService.stopTracking();
    trackingActivo = false;
    await TripPersistenceService().clearActiveTrip();
    onStateChanged();
  }

  /// Inicia el rastreo persistente (llamado desde la pantalla con los IDs)
  /// @deprecated Usar startRealTimeTracking en su lugar
  Future<void> startPersistentTracking({
    required int tripId,
    required String role,
  }) async {
    _startTime = DateTime.now();
    await TripPersistenceService().saveActiveTrip(
      tripId: tripId,
      role: role,
      startTime: _startTime!,
      initialDistance: 0.0,
    );
  }

  /// Restaura estado desde persistencia
  void restoreState(double restoredDistance) {
    _accumulatedDistance = restoredDistance;
    distanceKm = restoredDistance;
    onStateChanged();
  }

  // =========================================================================
  // UTILIDADES
  // =========================================================================

  double calculateDistance(Point p1, Point p2) {
    const r = 6371000.0;
    final lat1 = p1.coordinates.lat.toDouble() * math.pi / 180;
    final lat2 = p2.coordinates.lat.toDouble() * math.pi / 180;
    final dLat =
        (p2.coordinates.lat.toDouble() - p1.coordinates.lat.toDouble()) *
        math.pi /
        180;
    final dLng =
        (p2.coordinates.lng.toDouble() - p1.coordinates.lng.toDouble()) *
        math.pi /
        180;

    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);

    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}
