import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_marker.dart';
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
  static const Duration _cameraUpdateThrottle = Duration(milliseconds: 1500);
  static const String stableMapStyleUri = MapboxStyles.STANDARD;
  static const String _navigationModeKey = 'driver_navigation_mode';

  // IDs de capas del mapa
  static const String _routeSourceId = 'route-source';
  static const String _routeLayerId = 'route-layer';
  static const String _routeOutlineLayerId = 'route-outline-layer';

  // =========================================================================
  // ESTADO
  // =========================================================================

  bool isDisposed = false;
  bool mapReady = false;
  bool mapError = false;
  DriverNavigationMode navigationMode = DriverNavigationMode.navigation;
  late final Future<void> _preferenceReady;
  Future<void> get preferencesReady => _preferenceReady;
  DriverRouteProgress? _routeProgress;
  geo.Position? _lastFix;
  final DriverCameraPositionFilter _cameraFilter = DriverCameraPositionFilter();
  Point? _cameraCenter;
  List<MapboxStep>? _routeSteps;
  double? get nextManeuverMeters => driverLocation == null ? null : _routeProgress?.nextManeuverMeters;
  MapboxStep? get nextManeuver {
    final index = _routeProgress?.nextManeuverIndex;
    final steps = _routeSteps;
    return driverLocation != null && index != null && steps != null && index < steps.length ? steps[index] : null;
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
  bool _hasBearing = false;
  bool _followingDriver = true;
  bool _darkMap = false;
  double _viewportHeight = 0;
  double _panelExtent = 0.32;
  double _safeBottom = 0;
  Timer? _ornamentTimer;
  Timer? _gpsRetryTimer;
  Timer? _cameraInsetTimer;
  bool _startingLocation = false;
  bool _ornamentsUpdating = false;
  bool _ornamentsDirty = false;
  List<ll.LatLng>? _routeGeometry;
  int _routeRequestId = 0;
  Future<void> _routeDrawing = Future<void>.value();

  bool get isFollowingDriver => _followingDriver;
  bool get showCenteredArrow =>
      mapReady && _followingDriver && !arrivedAtPickup && driverLocation != null;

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

  // Managers separados para cada marcador (permite control individual)
  CircleAnnotationManager? _pickupAnnotationManager;
  CircleAnnotationManager? _dropoffAnnotationManager;

  // Persistencia y GPS acumulativo
  double _accumulatedDistance = 0.0;
  Point? _lastSavedLocation;
  DateTime? _startTime;

  // Servicio de tracking en tiempo real
  final TripTrackingService _trackingService = TripTrackingService();

  // Throttling
  DateTime _lastCameraUpdate = DateTime.now();
  bool _locationTrackingStarted = false;
  bool _isCameraAnimating = false;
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
    _styleLoadToken++;
    mapReady = false;
    _ornamentTimer?.cancel();
    _gpsRetryTimer?.cancel();
    _cameraInsetTimer?.cancel();
    _stopLocationTracking();
    _cleanupMapResources();
    _cleanupTrackingService();
    if (identical(MapPreloadService.mapInstance, mapboxMap)) {
      MapPreloadService.mapInstance = null;
    }
    mapboxMap = null;
  }

  void _stopLocationTracking() {
    positionStream?.pause();
    positionStream?.cancel();
    positionStream = null;
  }

  void _cleanupTrackingService() {
    _trackingService.onTrackingUpdate = null;
    _trackingService.onError = null;
    // No detenemos el tracking aquí porque puede ser que el usuario
    // esté navegando fuera temporalmente. El tracking se detiene
    // explícitamente al finalizar o cancelar el viaje.
  }

  void _cleanupMapResources() {
    try {
      _pickupAnnotationManager?.deleteAll();
      _pickupAnnotationManager = null;
    } catch (_) {}

    try {
      _dropoffAnnotationManager?.deleteAll();
      _dropoffAnnotationManager = null;
    } catch (_) {}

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
      onStateChanged();
    } catch (e) {
      debugPrint('No se pudo leer la preferencia de navegación: $e');
    }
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
  }

  Future<void> _configureStandardStyle() async {
    final map = mapboxMap;
    if (map == null || isDisposed || !mapReady) return;
    try {
      final showBuildings = navigationMode != DriverNavigationMode.twoD;
      final showDetails = navigationMode == DriverNavigationMode.super3D;
      await map.style.setStyleImportConfigProperty('basemap', 'show3dObjects', showBuildings);
      // La vista de navegación conserva edificios elevados con menos detalle.
      await map.style.setStyleImportConfigProperty('basemap', 'show3dFacades', showDetails);
      await map.style.setStyleImportConfigProperty('basemap', 'show3dLandmarks', showDetails);
      await map.style.setStyleImportConfigProperty('basemap', 'show3dTrees', showDetails);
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
          await map.style.setStyleImportConfigProperty('basemap', 'show3dObjects', true);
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
    if (mapReady && _followingDriver) unawaited(moveCameraToDriver());
  }

  void updatePanelExtent(double extent) {
    if ((extent - _panelExtent).abs() < 0.001) return;
    _panelExtent = extent;
    _scheduleOrnaments();
    // Actualizar el encuadre a intervalos breves mientras se desliza el panel.
    if (_followingDriver && _cameraInsetTimer == null) {
      _cameraInsetTimer = Timer(const Duration(milliseconds: 64), () {
        _cameraInsetTimer = null;
        final map = mapboxMap;
        final center = arrivedAtPickup ? pickup : _cameraCenter ?? driverLocation;
        if (!isDisposed && _followingDriver && mapReady && map != null && center != null) {
          unawaited(_updatePanelCamera(map, center));
        }
      });
    }
  }

  Future<void> _updatePanelCamera(MapboxMap map, Point center) async {
    try {
      await map.setCamera(CameraOptions(center: center, padding: _navigationPadding));
    } catch (e) {
      debugPrint('No se pudo ajustar el encuadre del panel: $e');
    }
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
    if (!_followingDriver || isDisposed) return;
    _followingDriver = false;
    unawaited(_syncPuckVisibility());
    onStateChanged();
  }

  // =========================================================================
  // MAPA - INICIALIZACIÓN
  // =========================================================================

  Future<void> onMapCreated(MapboxMap map) async {
    if (isDisposed) return;

    await _ensureMapboxInitialized();
    mapboxMap = map;
    MapPreloadService.mapInstance = map;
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
      final visibleBottom = math.max(_viewportHeight * _panelExtent, _safeBottom) + 8;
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
    await _resetAnnotationManagers();
    onStateChanged();

    await _wakeRenderer();
    if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;

    await Future.delayed(const Duration(milliseconds: 100));
    if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;

    // Ejecutar tareas de inicialización
    await _quickFocusOnDriver();
    if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;

    await _enableLocationPuck();
    await _addMarkers(styleToken: styleToken);
    if (_routeGeometry != null && !isDisposed && styleToken == _styleLoadToken) {
      await _drawRoute(_routeGeometry!);
    }

    if (!_locationTrackingStarted) {
      _locationTrackingStarted = true;
      startLocationTracking();
    }
  }

  Future<void> _wakeRenderer() async {
    if (mapboxMap == null || isDisposed) return;

    final center = driverLocation ?? pickup;

    try {
      await Future.delayed(const Duration(milliseconds: 50));
      if (mapboxMap == null || isDisposed) return;

      await mapboxMap!.setCamera(CameraOptions(
        center: center, zoom: 14, pitch: 0,
        padding: MbxEdgeInsets(top: 0, left: 0, bottom: 0, right: 0),
      ));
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

  Future<void> _addMarkers({required int styleToken}) async {
    if (mapboxMap == null || isDisposed || !mapReady) return;

    try {
      // =====================================================================
      // MARCADOR DE PICKUP (punto de recogida) - Estilo Pin Verde tipo Waze
      // Múltiples capas para crear efecto de pin con sombra
      // =====================================================================
      if (toPickup) {
        if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;
        _pickupAnnotationManager = await mapboxMap!.annotations
            .createCircleAnnotationManager();

        if (_pickupAnnotationManager != null && !isDisposed) {
          if (styleToken != _styleLoadToken || !mapReady) return;
          // Capa 1: Sombra/Glow exterior (efecto de profundidad)
          await _pickupAnnotationManager!.create(
            CircleAnnotationOptions(
              geometry: pickup,
              circleRadius: 28.0,
              circleColor: 0xFF1B5E20, // Verde muy oscuro para sombra
              circleOpacity: 0.25,
              circleStrokeWidth: 0,
            ),
          );

          // Capa 2: Halo medio
          await _pickupAnnotationManager!.create(
            CircleAnnotationOptions(
              geometry: pickup,
              circleRadius: 22.0,
              circleColor: 0xFF2E7D32, // Verde oscuro
              circleOpacity: 0.5,
              circleStrokeWidth: 0,
            ),
          );

          // Capa 3: Círculo principal (pin body)
          await _pickupAnnotationManager!.create(
            CircleAnnotationOptions(
              geometry: pickup,
              circleRadius: 16.0,
              circleColor: 0xFF4CAF50, // Verde brillante
              circleStrokeColor: 0xFFFFFFFF,
              circleStrokeWidth: 3.0,
              circleOpacity: 1.0,
              circleStrokeOpacity: 1.0,
            ),
          );

          // Capa 4: Punto central blanco (como Google Maps pin)
          await _pickupAnnotationManager!.create(
            CircleAnnotationOptions(
              geometry: pickup,
              circleRadius: 6.0,
              circleColor: 0xFFFFFFFF, // Blanco centro
              circleOpacity: 1.0,
              circleStrokeWidth: 0,
            ),
          );

          debugPrint('✅ Marcador PIN de pickup agregado');
        }
      }

      // =====================================================================
      // MARCADOR DE DESTINO - Estilo Pin Rojo tipo Google Maps
      // =====================================================================
      if (isDisposed || styleToken != _styleLoadToken || !mapReady) return;
      _dropoffAnnotationManager = await mapboxMap!.annotations
          .createCircleAnnotationManager();

      if (_dropoffAnnotationManager != null && !isDisposed) {
        if (styleToken != _styleLoadToken || !mapReady) return;
        // Capa 1: Sombra exterior
        await _dropoffAnnotationManager!.create(
          CircleAnnotationOptions(
            geometry: dropoff,
            circleRadius: 26.0,
            circleColor: 0xFFB71C1C, // Rojo muy oscuro para sombra
            circleOpacity: 0.25,
            circleStrokeWidth: 0,
          ),
        );

        // Capa 2: Halo medio
        await _dropoffAnnotationManager!.create(
          CircleAnnotationOptions(
            geometry: dropoff,
            circleRadius: 20.0,
            circleColor: 0xFFC62828, // Rojo oscuro
            circleOpacity: 0.5,
            circleStrokeWidth: 0,
          ),
        );

        // Capa 3: Círculo principal (pin body)
        await _dropoffAnnotationManager!.create(
          CircleAnnotationOptions(
            geometry: dropoff,
            circleRadius: 14.0,
            circleColor: 0xFFE53935, // Rojo brillante
            circleStrokeColor: 0xFFFFFFFF,
            circleStrokeWidth: 3.0,
            circleOpacity: 1.0,
            circleStrokeOpacity: 1.0,
          ),
        );

        // Capa 4: Punto central blanco
        await _dropoffAnnotationManager!.create(
          CircleAnnotationOptions(
            geometry: dropoff,
            circleRadius: 5.0,
            circleColor: 0xFFFFFFFF, // Blanco centro
            circleOpacity: 1.0,
            circleStrokeWidth: 0,
          ),
        );

        debugPrint('✅ Marcador PIN de destino agregado');
      }
    } catch (e) {
      debugPrint('⚠️ Error agregando marcadores: $e');
    }
  }

  Future<void> _resetAnnotationManagers() async {
    try {
      await _pickupAnnotationManager?.deleteAll();
    } catch (_) {}
    _pickupAnnotationManager = null;

    try {
      await _dropoffAnnotationManager?.deleteAll();
    } catch (_) {}
    _dropoffAnnotationManager = null;
  }

  /// Elimina el marcador del punto de recogida cuando el conductor llega
  Future<void> _removePickupMarker() async {
    if (_pickupAnnotationManager == null || isDisposed) return;

    try {
      await _pickupAnnotationManager!.deleteAll();
      _pickupAnnotationManager = null;
      debugPrint('✅ Marcador de pickup eliminado');
    } catch (e) {
      debugPrint('⚠️ Error eliminando marcador de pickup: $e');
    }
  }

  // =========================================================================
  // GEOLOCALIZACIÓN
  // =========================================================================

  Future<void> retryLocation() async {
    if (isDisposed || _startingLocation) return;
    _gpsRetryTimer?.cancel();
    _stopLocationTracking();
    _locationTrackingStarted = true;
    await startLocationTracking();
  }

  Future<void> startLocationTracking() async {
    if (isDisposed || _startingLocation) return;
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

      if (isDisposed) return;

      _updateDriverPosition(pos);
      await loadRoute();
      await moveCameraToDriver();

      if (isDisposed) return;

      // Iniciar stream de posición
      positionStream =
          geo.Geolocator.getPositionStream(
            locationSettings: trackingLocationSettings(
              accuracy: geo.LocationAccuracy.bestForNavigation,
              distanceFilter: 15,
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
    } catch (e) {
      if (isDisposed) return;
      _setDefaultLocation('No se pudo obtener tu ubicación');
    } finally {
      _startingLocation = false;
    }
  }

  void _setDefaultLocation(String errorMessage) {
    driverLocation = null;
    _lastFix = null;
    _cameraCenter = null;
    _cameraFilter.reset();
    currentSpeed = 0;
    _locationTrackingStarted = false;
    error = errorMessage;
    onStateChanged();
  }

  void _updateDriverPosition(geo.Position pos) {
    if (!pos.latitude.isFinite || !pos.longitude.isFinite ||
        pos.latitude.abs() > 90 || pos.longitude.abs() > 180) {
      return;
    }
    _lastFix = pos;
    final cameraPoint = _cameraFilter.update(
      ll.LatLng(pos.latitude, pos.longitude), pos.accuracy, pos.speed, pos.timestamp,
    );
    _cameraCenter = Point(coordinates: Position(cameraPoint.longitude, cameraPoint.latitude));
    driverLocation = Point(coordinates: Position(pos.longitude, pos.latitude));
    if (error == 'Se perdió la señal GPS. Reintentando.' ||
        error == 'No se pudo obtener tu ubicación' ||
        error == 'Activa el GPS para navegación' ||
        error == 'Permisos de ubicación requeridos') {
      error = null;
    }
    currentSpeed = pos.speed.isFinite && pos.speed > 0 ? pos.speed * 3.6 : 0;
    // Conservar el último rumbo válido cuando el vehículo está detenido.
    if (pos.heading.isFinite && pos.heading >= 0 && pos.heading <= 360 &&
        (pos.speed >= 1 || !_hasBearing)) {
      currentBearing = _hasBearing
          ? smoothDriverBearing(currentBearing, pos.heading % 360)
          : pos.heading % 360;
      _hasBearing = true;
    }
    final raw = ll.LatLng(pos.latitude, pos.longitude);
    _routeProgress?.update(raw, pos.accuracy, heading: pos.heading, speed: pos.speed);
    final snapped = _routeProgress?.snappedPosition;
    if (snapped != null && cameraPoint == raw) {
      _cameraCenter = Point(coordinates: Position(snapped.longitude, snapped.latitude));
    }
    onStateChanged();
  }

  void _onPositionUpdate(geo.Position pos) async {
    if (isDisposed) return;

    _updateDriverPosition(pos);

    final now = DateTime.now();

    // --- LÓGICA DE ACUMULACIÓN GPS (Durante el viaje) ---
    if (!toPickup && !arrivedAtPickup) {
      _processGpsAccumulation(pos, now);
    }

    if (now.difference(_lastCameraUpdate) < _cameraUpdateThrottle) return;

    if (_followingDriver && !arrivedAtPickup && mapboxMap != null && mapReady) {
      _lastCameraUpdate = now;
      await _updateFollowingCamera();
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

  Future<void> _enableLocationPuck() async {
    if (mapboxMap == null || isDisposed) return;

    try {
      final images = await DriverNavigationMarker.images();
      if (mapboxMap == null || isDisposed) return;
      await mapboxMap!.location.updateSettings(
        LocationComponentSettings(
          enabled: !_followingDriver || arrivedAtPickup,
          pulsingEnabled: false, // Desactivado para evitar artefactos
          showAccuracyRing: false,
          puckBearingEnabled: true, // Muestra dirección del conductor
          puckBearing: PuckBearing.COURSE,
          locationPuck: LocationPuck(locationPuck2D: DefaultLocationPuck2D(
            topImage: images.transparent,
            bearingImage: images.arrow,
            shadowImage: images.transparent,
            scaleExpression: '["literal", 1.0]',
          )),
        ),
      );
      debugPrint('✅ Location puck habilitado');
    } catch (e) {
      debugPrint('Error en location settings: $e');
    }
  }

  Future<void> _syncPuckVisibility() async {
    final map = mapboxMap;
    if (map == null || isDisposed) return;
    try {
      await map.location.updateSettings(LocationComponentSettings(
        enabled: !_followingDriver || arrivedAtPickup,
      ));
    } catch (e) {
      debugPrint('No se pudo actualizar el indicador de ubicación: $e');
    }
  }

  // =========================================================================
  // CÁMARA
  // =========================================================================

  // Situar al conductor dentro del mapa visible y dejar espacio para la vía.
  MbxEdgeInsets get _navigationPadding {
    final padding = DriverNavigationFraming.padding(_viewportHeight, _panelExtent);
    return MbxEdgeInsets(top: padding.top, bottom: padding.bottom, left: 0, right: 0);
  }

  CameraOptions _navigationCamera(Point center) => CameraOptions(
    center: center,
    padding: _navigationPadding,
    zoom: navigationMode.navigationZoom(currentSpeed, nextManeuverMeters),
    pitch: navigationMode.navigationPitch(nextManeuverMeters),
    bearing: navigationMode == DriverNavigationMode.twoD ? 0 : currentBearing,
  );

  Future<void> _applyNavigationCamera() async {
    final map = mapboxMap;
    if (map == null || !mapReady || isDisposed) return;
    try {
      final options = _followingDriver
          ? _navigationCamera(arrivedAtPickup ? pickup : _cameraCenter ?? driverLocation ?? pickup)
          : CameraOptions(
              pitch: navigationMode.pitch,
              bearing: navigationMode == DriverNavigationMode.twoD ? 0 : currentBearing,
            );
      final reducedMotion = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
      if (reducedMotion) {
        await map.setCamera(options);
      } else {
        await map.easeTo(options, MapAnimationOptions(duration: 600, startDelay: 0));
      }
    } catch (e) {
      debugPrint('Error cambiando la perspectiva: $e');
    }
  }

  Future<void> _quickFocusOnDriver() async {
    final map = mapboxMap;
    if (map == null || isDisposed || !_followingDriver) return;
    try {
      await map.setCamera(_navigationCamera(arrivedAtPickup ? pickup : _cameraCenter ?? driverLocation ?? pickup));
    } catch (e) {
      debugPrint('Error en enfoque rápido: $e');
    }
  }

  Future<void> _updateFollowingCamera() async {
    final map = mapboxMap;
    final center = _cameraCenter ?? driverLocation;
    if (map == null || center == null || isDisposed || !mapReady || !_followingDriver) return;
    try {
      if (WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
        await map.setCamera(_navigationCamera(_cameraCenter ?? center));
      } else {
        await map.easeTo(
          _navigationCamera(center),
          MapAnimationOptions(duration: 700, startDelay: 0),
        );
      }
    } catch (e) {
      debugPrint('Error actualizando la cámara de navegación: $e');
    }
  }

  Future<void> moveCameraToDriver() async {
    if (!_followingDriver || driverLocation == null || !mapReady) return;
    await _updateFollowingCamera();
  }

  Future<void> fitRouteInView() async {
    if (mapboxMap == null ||
        driverLocation == null ||
        isDisposed ||
        !mapReady) {
      return;
    }

    try {
      final target = toPickup || arrivedAtPickup ? pickup : dropoff;

      final bounds = _calculateBounds(driverLocation!, target);
      final camera = await mapboxMap!.cameraForCoordinateBounds(
        bounds,
        MbxEdgeInsets(
          top: (_viewportHeight * 0.25).clamp(0.0, 200.0).toDouble(),
          left: 32,
          bottom: (_viewportHeight * _panelExtent + 44).clamp(0.0, _viewportHeight * 0.65).toDouble(),
          right: 32,
        ),
        0,
        0,
        null,
        null,
      );

      if (!isDisposed && mapReady) {
        _followingDriver = false;
        unawaited(_syncPuckVisibility());
        onStateChanged();
        await _runCameraAnimation(() {
          return mapboxMap!.easeTo(
            camera,
            MapAnimationOptions(duration: 1200, startDelay: 0),
          );
        });
      }
    } catch (e) {
      debugPrint('Error ajustando vista: $e');
    }
  }

  Future<void> _runCameraAnimation(Future<void> Function() action) async {
    if (_isCameraAnimating || isDisposed || mapboxMap == null || !mapReady) {
      return;
    }

    _isCameraAnimating = true;
    try {
      await action();
    } finally {
      _isCameraAnimating = false;
    }
  }

  CoordinateBounds _calculateBounds(Point p1, Point p2) {
    // Incluir las curvas de la ruta para que la vista general no las recorte.
    var west = math.min(p1.coordinates.lng.toDouble(), p2.coordinates.lng.toDouble());
    var east = math.max(p1.coordinates.lng.toDouble(), p2.coordinates.lng.toDouble());
    var south = math.min(p1.coordinates.lat.toDouble(), p2.coordinates.lat.toDouble());
    var north = math.max(p1.coordinates.lat.toDouble(), p2.coordinates.lat.toDouble());
    for (final point in _routeGeometry ?? const <ll.LatLng>[]) {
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

  Future<void> loadRoute() async {
    if (driverLocation == null || isDisposed) return;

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
      final route = await MapboxService.getRoute(waypoints: waypoints, steps: true);
      if (isDisposed || requestId != _routeRequestId) return;

      if (route == null) {
        loadingRoute = false;
        error = 'No se pudo calcular la ruta';
        onStateChanged();
        return;
      }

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
      }
      loadingRoute = false;
      onStateChanged();

      await _drawRoute(route.geometry);
    } catch (e) {
      if (isDisposed || requestId != _routeRequestId) return;
      loadingRoute = false;
      error = 'Error al calcular la ruta';
      onStateChanged();
    }
  }

  Future<void> _drawRoute(List<ll.LatLng> geometry) {
    final drawing = _routeDrawing.then((_) => _drawRouteLayers(geometry));
    _routeDrawing = drawing;
    return drawing;
  }

  Future<void> _drawRouteLayers(List<ll.LatLng> geometry) async {
    if (mapboxMap == null || isDisposed || !mapReady) return;

    try {
      final style = mapboxMap!.style;

      // Limpiar capas anteriores
      await _safeRemoveLayer(style, _routeLayerId);
      await _safeRemoveLayer(style, _routeOutlineLayerId);
      await _safeRemoveSource(style, _routeSourceId);

      await Future.delayed(const Duration(milliseconds: 100));
      if (isDisposed || !mapReady) return;

      // Crear GeoJSON de la ruta
      final coordinates = geometry
          .map((p) => [p.longitude, p.latitude])
          .toList();
      final geoJsonData = jsonEncode({
        'type': 'Feature',
        'properties': <String, dynamic>{},
        'geometry': {'type': 'LineString', 'coordinates': coordinates},
      });

      // Agregar source y capas
      await style.addSource(
        GeoJsonSource(id: _routeSourceId, data: geoJsonData),
      );

      if (isDisposed) return;

      await style.addLayer(
        LineLayer(
          id: _routeOutlineLayerId,
          sourceId: _routeSourceId,
          slot: 'top',
          lineColor: 0xFF1565C0,
          lineEmissiveStrength: 1,
          lineWidth: 8.0,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
      );

      if (isDisposed) return;

      await style.addLayer(
        LineLayer(
          id: _routeLayerId,
          sourceId: _routeSourceId,
          slot: 'top',
          lineColor: 0xFF2196F3,
          lineEmissiveStrength: 1,
          lineWidth: 5.0,
          lineCap: LineCap.ROUND,
          lineJoin: LineJoin.ROUND,
        ),
      );
    } catch (e) {
      debugPrint('Error dibujando ruta: $e');
      error = 'No se pudo mostrar la ruta en el mapa';
      onStateChanged();
    }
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

  // =========================================================================
  // ACCIONES PÚBLICAS
  // =========================================================================

  Future<void> centerOnDriver() async {
    final map = mapboxMap;
    final center = driverLocation;
    if (map == null || center == null || !mapReady || isDisposed) return;
    _followingDriver = true;
    unawaited(_syncPuckVisibility());
    _lastCameraUpdate = DateTime.now();
    onStateChanged();
    try {
      await map.setCamera(_navigationCamera(arrivedAtPickup ? pickup : _cameraCenter ?? center));
    } catch (e) {
      debugPrint('Error centrando: $e');
    }
  }

  /// Marca que el conductor llegó al punto de recogida.
  /// Ahora espera que el cliente se suba antes de iniciar el viaje.
  Future<void> onArrivedPickup() async {
    if (!toPickup || isDisposed) return;

    // Cambiar estado: llegó al punto, espera al cliente
    _routeRequestId++;
    loadingRoute = false;
    toPickup = false;
    arrivedAtPickup = true;
    unawaited(_syncPuckVisibility());
    onStateChanged();

    // Eliminar el marcador del punto de recogida
    await _removePickupMarker();
    if (_followingDriver) await _applyNavigationCamera();
  }

  /// Inicia el viaje una vez que el cliente se subió.
  /// Recalcula la ruta hacia el destino e inicia tracking en tiempo real.
  Future<void> onStartTrip() async {
    if (!arrivedAtPickup || isDisposed) return;

    // Cambiar estado: viaje en curso hacia destino
    arrivedAtPickup = false;
    unawaited(_syncPuckVisibility());
    onStateChanged();

    // Recalcular ruta hacia el destino
    await loadRoute();
    if (_followingDriver) await moveCameraToDriver();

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
      currentSpeed = data.velocidadKmh;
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
