import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'dart:async';
import 'dart:ui';
import '../../../../global/services/mapbox_service.dart';
import '../../../../global/services/flutter_map_tile_provider_service.dart';
import '../../../../global/services/route_preview_cache.dart';
import '../../../../global/models/simple_location.dart';
import '../../../../global/widgets/map_focus_button.dart';
import '../../../../global/widgets/map_retry_wrapper.dart';
import '../../../../routes/route_names.dart';
import '../../../../theme/app_colors.dart';
import '../../domain/models/trip_models.dart';
import '../../domain/models/company_vehicle_models.dart';
import '../../data/services/company_vehicle_service.dart';
import '../widgets/trip_preview/trip_preview_map_badge.dart';
import '../widgets/trip_preview/trip_preview_top_overlay.dart';
import '../widgets/trip_preview/trip_vehicle_bottom_sheet.dart';
import '../widgets/trip_preview/company_picker_sheet.dart';
import '../widgets/trip_preview/trip_vehicle_detail_sheet.dart';
import '../temporary/boat/temporary_boat_navigation_screen.dart';
import '../temporary/boat/temporary_boat_river_route_service.dart';
import 'pickup_selection_screen.dart';

class TripPreviewEditTarget {
  static const origin = 'origin';
  static const destination = 'destination';

  const TripPreviewEditTarget._();
}

/// Segunda pantalla - Preview del viaje con mapa y cotización
/// Muestra el mapa con la ruta, información del viaje y precio calculado
class TripPreviewScreen extends StatefulWidget {
  final SimpleLocation origin;
  final SimpleLocation destination;
  final List<SimpleLocation> stops;
  final String vehicleType;
  final MapboxRoute? preloadedRoute;
  final bool temporaryBoatMode;

  const TripPreviewScreen({
    super.key,
    required this.origin,
    required this.destination,
    this.stops = const [],
    required this.vehicleType,
    this.preloadedRoute,
    this.temporaryBoatMode = false,
  });

  @override
  State<TripPreviewScreen> createState() => _TripPreviewScreenState();
}

class _TripPreviewScreenState extends State<TripPreviewScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final MapController _mapController = MapController();
  final TemporaryBoatRiverRouteService _temporaryBoatRiverRouteService =
      TemporaryBoatRiverRouteService();

  MapboxRoute? _route;
  TripQuote? _quote;
  bool _isLoadingRoute = true;
  bool _isLoadingQuote = true;
  String? _errorMessage;

  // Estado de carga y datos
  bool _companyVehiclesLoaded = false;
  bool _isLoadingCompanyVehicles = false;
  bool _isRefreshingVehicleOptions = false;

  // Estado para indicar que no hay vehículos disponibles
  bool _noVehiclesAvailable = false;
  String? _noVehiclesMessage;
  int _nearbyDriversInLargeRadius = 0;

  // Vehículo seleccionado
  String? _selectedVehicleType;

  // Lista de vehículos disponibles (cargada del backend)
  List<VehicleInfo> _vehicles = [];

  // Mapa para rastrear la empresa seleccionada por tipo de vehículo.
  // Clave: vehicleType, valor: empresaId.
  final Map<String, int> _selectedCompanyPerVehicle = {};

  // Mapa de empresas disponibles por tipo de vehículo
  Map<String, List<CompanyVehicleOption>> _companiesPerVehicle = {};

  // Cotizaciones calculadas por tipo para mostrar precios.
  final Map<String, TripQuote> _vehicleQuotes = {};
  bool _mapReady = false;
  bool _shouldRenderMap = false;
  bool _mapActivationQueued = false;

  static const Duration _deferredMapActivationDelay = Duration(
    milliseconds: 140,
  );
  static const double _mapRevealActivationThreshold =
      TripVehicleBottomSheet.collapsedSheetSize + 0.08;
  static const double _routeShadowStrokeWidth = 8;
  static const double _routeLineStrokeWidth = 4.5;
  static const double _mapBadgeMinHorizontalPadding = 58;
  static const double _mapBadgeMaxHorizontalPadding = 92;

  late AnimationController _slideAnimationController;
  late Animation<Offset> _slideAnimation;

  late AnimationController _routeAnimationController;
  late Animation<double> _routeAnimation;

  late AnimationController _topPanelAnimationController;
  late Animation<Offset> _topPanelSlideAnimation;
  late Animation<double> _topPanelFadeAnimation;

  late AnimationController _markerAnimationController;
  late Animation<double> _markerScaleAnimation;
  late Animation<double> _markerBounceAnimation;

  late AnimationController _pulseAnimationController;
  late Animation<double> _pulseAnimation;

  // Animación para el precio
  late AnimationController _priceAnimationController;
  late Animation<double> _priceAnimation;

  final DraggableScrollableController _draggableController =
      DraggableScrollableController();
  final ValueNotifier<int> _mapViewportVersion = ValueNotifier<int>(0);
  final ValueNotifier<double> _sheetSizeListenable = ValueNotifier<double>(
    TripVehicleBottomSheet.middleSheetSize,
  );

  Timer? _sheetViewportDebounceTimer;
  Timer? _sheetCameraAnimationTimer;
  Timer? _pricingWindowTimer;
  bool _sheetListenerAttached = false;
  double _currentSheetSize = TripVehicleBottomSheet.middleSheetSize;
  double? _lastAppliedSheetSnapSize = TripVehicleBottomSheet.middleSheetSize;
  bool _followRouteViewport = true;
  bool _showRouteFocusButton = false;
  String _lastPricingWindowKey = '';

  List<LatLng> _animatedRoutePoints = [];
  String? _lastRouteGeometryHash;
  int _lastAnimatedRouteCount = -1;
  LatLng? _temporaryBoatFinalOrigin;
  LatLng? _temporaryBoatFinalDestination;
  String _temporaryBoatRouteFailureReason = 'not_started';

  // Valores animados del precio
  double _animatedPrice = 0;
  double _targetPrice = 0;
  double _startPrice = 0;
  bool _priceListenerAttached = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedVehicleType = widget.vehicleType;
    _lastPricingWindowKey = _buildPricingWindowKey();
    _startVehicleRefreshWatcher();

    try {
      _setupAnimations();
    } catch (e) {
      debugPrint('Error setting up animations: $e');
    }

    // Posponer el registro del listener y la carga de ruta hasta despues del primer frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      debugPrint('🔍 TripPreviewScreen: initState started');

      // Intentar cerrar teclado inmediatamente para evitar loop de foco IME
      debugPrint('🔍 TripPreviewScreen: Forcing unfocus in initState');
      FocusManager.instance.primaryFocus?.unfocus();

      try {
        if (_draggableController.isAttached && !_sheetListenerAttached) {
          _draggableController.addListener(_handleSheetSizeChange);
          _sheetListenerAttached = true;
        }
      } catch (e) {
        debugPrint('Error adding sheet listener: $e');
      }

      // Validación de seguridad: origen y destino no pueden ser prácticamente iguales.
      final distanceBetween = const Distance().as(
        LengthUnit.Meter,
        LatLng(widget.origin.latitude, widget.origin.longitude),
        LatLng(widget.destination.latitude, widget.destination.longitude),
      );

      debugPrint(
        '🚨 TripPreview: Distancia entre origen/destino: ${distanceBetween}m',
      );

      if (distanceBetween < 50) {
        debugPrint(
          '🚨 Seguridad: origen y destino son prácticamente el mismo lugar',
        );
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Ubicaciones inválidas'),
            content: const Text(
              'El punto de origen y destino son prácticamente el mismo lugar. Por favor selecciona ubicaciones diferentes.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx); // Cerrar dialogo
                  Navigator.pop(context); // Volver a la pantalla de solicitud
                },
                child: const Text('Volver'),
              ),
            ],
          ),
        );
        return; // No cargar ruta
      }

      final waypoints = _buildWaypoints();
      final routeMode = widget.temporaryBoatMode ? 'fluvial' : 'navigation';
      final cacheKey = _routePreviewCacheKey(waypoints, routeMode: routeMode);
      if (widget.temporaryBoatMode) {
        debugPrint(
          '[RoutePreview] mode=fluvial origin_source=raw_gps_or_water_snap',
        );
        debugPrint(
          '[RoutePreview] mode=fluvial destination_source=selected_place_or_water_snap',
        );
      }
      debugPrint('[RoutePreview] mode=$routeMode cache_key=$cacheKey');
      debugPrint(
        '[BoatRoute] mode=fluvial blocked_navigation_fallback=${widget.temporaryBoatMode}',
      );
      final cached = widget.temporaryBoatMode
          ? null
          : RoutePreviewCache.instance.getCachedRoute(
              waypoints: waypoints,
              routeMode: routeMode,
            );
      final preloaded = widget.temporaryBoatMode
          ? null
          : widget.preloadedRoute ?? cached?.route;

      if (preloaded != null) {
        debugPrint(
          '[RoutePreview] cache_hit source=${widget.preloadedRoute != null ? 'navigation' : 'memory'}',
        );
        unawaited(() async {
          final watch = Stopwatch()..start();
          await _prepareRouteForRendering(preloaded);
          await _loadQuoteForRoute(preloaded, watch);
          debugPrint('[RoutePreview] done ms=${watch.elapsedMilliseconds}');
          watch.stop();
        }());
      } else {
        _loadRouteAndQuote();
      }
    });
  }

  List<LatLng> _buildWaypoints() {
    return [
      widget.origin.toLatLng(),
      ...widget.stops.map((s) => s.toLatLng()),
      widget.destination.toLatLng(),
    ];
  }

  String _routePreviewCacheKey(
    List<LatLng> waypoints, {
    required String routeMode,
  }) {
    final pointsKey = waypoints
        .map(
          (point) =>
              '${point.latitude.toStringAsFixed(5)},${point.longitude.toStringAsFixed(5)}',
        )
        .join('|');
    return '$routeMode|$pointsKey';
  }

  Future<MapboxRoute?> _buildTemporaryBoatRoute(MapboxRoute baseRoute) async {
    debugPrint('[BoatRoute] mode=fluvial');
    debugPrint('[BoatRoute] blocked_navigation_fallback=true');
    final waypoints = _buildWaypoints();
    if (waypoints.length < 2) return null;

    final riverResult = await _temporaryBoatRiverRouteService
        .buildRiverRouteResult(
          waypoints,
          originDisplayAddress: widget.origin.address,
          destinationDisplayAddress: widget.destination.address,
        )
        .timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            _temporaryBoatRouteFailureReason = 'overpass_temporary_error';
            return null;
          },
        );

    if (riverResult != null && riverResult.route.length > 1) {
      final riverRoute = riverResult.route;
      final distanceMeters = _measureRouteDistance(riverRoute);
      _temporaryBoatFinalOrigin = riverResult.originSnap.snapped;
      _temporaryBoatFinalDestination = riverResult.destinationSnap.snapped;
      _temporaryBoatRouteFailureReason = 'ok';
      final finalCacheKey = _routePreviewCacheKey(
        riverResult.finalWaypoints,
        routeMode: 'fluvial',
      );
      debugPrint(
        '[RoutePreview] mode=fluvial cache_key=$finalCacheKey source=temporary_boat_osm_waterway',
      );
      debugPrint(
        '[RoutePreview] mode=fluvial origin_source=raw_gps_or_water_snap',
      );
      debugPrint(
        '[RoutePreview] mode=fluvial destination_source=selected_place_or_water_snap',
      );
      debugPrint('[BoatRoute] source=temporary_boat_osm_waterway');
      debugPrint('[BoatRoute] points=${riverRoute.length}');
      return baseRoute.copyWith(
        distance: distanceMeters,
        duration: distanceMeters / 4.2,
        geometry: riverRoute,
        routeSummary: 'Ruta fluvial temporal OSM',
      );
    }

    debugPrint('[BoatRoute] source=none');
    debugPrint('[BoatRoute] points=0');
    _temporaryBoatRouteFailureReason =
        _temporaryBoatRiverRouteService.lastFinalFailReason;
    return null;
  }

  double _measureRouteDistance(List<LatLng> points) {
    const distance = Distance();
    var total = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      total += distance.as(LengthUnit.Meter, points[i], points[i + 1]);
    }
    return total;
  }

  void _openTemporaryBoatNavigation() {
    final route = _route;
    if (!widget.temporaryBoatMode ||
        route == null ||
        route.geometry.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Primero se necesita una ruta fluvial disponible.'),
        ),
      );
      return;
    }

    debugPrint(
      '[BoatRoute] open_navigation points=${route.geometry.length} source=temporary_boat_osm_waterway',
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TemporaryBoatNavigationScreen(
          origin: widget.origin,
          destination: widget.destination,
          routePoints: List<LatLng>.from(route.geometry),
        ),
      ),
    );
  }

  Future<void> _prepareRouteForRendering(MapboxRoute route) async {
    if (!mounted) return;

    final presentationRoute = widget.temporaryBoatMode
        ? route.routeSummary == 'Ruta fluvial temporal OSM'
              ? route
              : await _buildTemporaryBoatRoute(route)
        : route;
    if (presentationRoute == null) {
      _setStateSafe(() {
        _route = null;
        _isLoadingRoute = false;
        _animatedRoutePoints = const [];
        _lastAnimatedRouteCount = 0;
        _errorMessage = _temporaryBoatErrorMessage();
      });
      _scheduleMapActivation();
      if (!_slideAnimationController.isCompleted) {
        _slideAnimationController.forward();
      }
      return;
    }
    final routeHash = _hashRouteGeometry(presentationRoute.geometry);
    final shouldRefreshGeometry = routeHash != _lastRouteGeometryHash;
    _lastRouteGeometryHash = routeHash;

    _setStateSafe(() {
      _route = presentationRoute;
      _isLoadingRoute = false;
      if (shouldRefreshGeometry) {
        _animatedRoutePoints = List<LatLng>.from(presentationRoute.geometry);
        _lastAnimatedRouteCount = _animatedRoutePoints.length;
      }
      _errorMessage = null;
    });

    debugPrint(
      '[RoutePreview] route_rendered points=${presentationRoute.geometry.length} temporary_boat=${widget.temporaryBoatMode}',
    );

    // Priorizar la ruta y la cotización antes de montar el mapa completo hace
    // que la entrada al preview se sienta inmediata incluso con rutas nuevas.
    _scheduleMapActivation();
    if (!_slideAnimationController.isCompleted) {
      _slideAnimationController.forward();
    }

    if (_mapReady) {
      await _fitMapToRouteAnimated(force: true);
    } else {
      debugPrint('[RoutePreview] fit_deferred map_ready=false');
    }
    if (!mounted) return;

    _topPanelAnimationController.forward();
    _startMapOverlayAnimationsIfNeeded();
  }

  Future<void> _loadQuoteForRoute(
    MapboxRoute route,
    Stopwatch loadWatch,
  ) async {
    await _loadCompanyVehicles(route);

    debugPrint(
      '[RoutePreview] quotes_ready ms=${loadWatch.elapsedMilliseconds}',
    );

    if (!mounted) {
      debugPrint(
        '🔍 TripPreviewScreen: Widget no longer mounted after _loadCompanyVehicles',
      );
      return;
    }

    _setStateSafe(() {
      _isLoadingQuote = false;
      _applySelectedQuote();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sheetViewportDebounceTimer?.cancel();
    _sheetCameraAnimationTimer?.cancel();
    _pricingWindowTimer?.cancel();
    if (_sheetListenerAttached) {
      _draggableController.removeListener(_handleSheetSizeChange);
    }
    if (_priceListenerAttached) {
      _priceAnimationController.removeListener(_onPriceAnimationTick);
    }
    _draggableController.dispose();
    _slideAnimationController.dispose();
    _routeAnimationController.dispose();
    _topPanelAnimationController.dispose();
    _markerAnimationController.dispose();
    _pulseAnimationController.dispose();
    _priceAnimationController.dispose();
    _mapViewportVersion.dispose();
    _sheetSizeListenable.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      return;
    }

    final nextKey = _buildPricingWindowKey();
    if (nextKey == _lastPricingWindowKey) {
      return;
    }

    _lastPricingWindowKey = nextKey;
    unawaited(_refreshVehicleOptions(trigger: 'resume'));
  }

  void _setupAnimations() {
    // Animación del panel inferior
    _slideAnimationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _slideAnimation = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _slideAnimationController,
            curve: Curves.easeOutCubic,
          ),
        );

    // Acortar esta animacion reduce la espera inicial y el numero de
    // rebuilds consecutivos mientras se revela la ruta.
    _routeAnimationController = AnimationController(
      duration: const Duration(milliseconds: 1100),
      vsync: this,
    );

    _routeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _routeAnimationController,
        curve: Curves.easeInOutCubic,
      ),
    );
    _routeAnimation = _routeAnimation
      ..addListener(() {
        if (!mounted) return;
        if (_route != null) {
          final totalPoints = _route!.geometry.length;
          final animatedCount = (totalPoints * _routeAnimation.value)
              .round()
              .clamp(0, totalPoints);
          final batchSize = _routeAnimationBatchSize(totalPoints);

          if (animatedCount != totalPoints &&
              _lastAnimatedRouteCount >= 0 &&
              (animatedCount - _lastAnimatedRouteCount).abs() < batchSize) {
            return;
          }

          if (animatedCount == _lastAnimatedRouteCount) {
            return;
          }
          _setStateSafe(() {
            _animatedRoutePoints = _route!.geometry.sublist(0, animatedCount);
            _lastAnimatedRouteCount = animatedCount;
          });
        }
      });

    // Animación del panel superior
    _topPanelAnimationController = AnimationController(
      duration: const Duration(milliseconds: 700),
      vsync: this,
    );

    _topPanelSlideAnimation =
        Tween<Offset>(begin: const Offset(0, -1), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _topPanelAnimationController,
            curve: Curves.easeOutBack,
          ),
        );

    _topPanelFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _topPanelAnimationController,
        curve: Curves.easeOut,
      ),
    );

    // Animación de marcadores
    _markerAnimationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _markerScaleAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _markerAnimationController,
        curve: Curves.elasticOut,
      ),
    );

    _markerBounceAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _markerAnimationController,
        curve: Curves.bounceOut,
      ),
    );

    // Animación de pulso para marcadores
    _pulseAnimationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(
        parent: _pulseAnimationController,
        curve: Curves.easeInOut,
      ),
    );

    // Animación para el precio
    _priceAnimationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _priceAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _priceAnimationController,
        curve: Curves.easeOutCubic,
      ),
    );

    // Listener único para animación de precio
    _priceAnimationController.addListener(_onPriceAnimationTick);
    _priceListenerAttached = true;
  }

  void _startVehicleRefreshWatcher() {
    _pricingWindowTimer?.cancel();
    _pricingWindowTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      final nextKey = _buildPricingWindowKey();
      if (nextKey == _lastPricingWindowKey) {
        return;
      }

      _lastPricingWindowKey = nextKey;
      unawaited(_refreshVehicleOptions(trigger: 'pricing_window'));
    });
  }

  String _buildPricingWindowKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}-${now.hour}-${now.minute ~/ 5}';
  }

  Future<void> _refreshVehicleOptions({required String trigger}) async {
    if (!mounted ||
        _route == null ||
        _isLoadingRoute ||
        _isLoadingQuote ||
        _isRefreshingVehicleOptions ||
        _isLoadingCompanyVehicles) {
      return;
    }

    _setStateSafe(() {
      _isRefreshingVehicleOptions = true;
    });

    final previousPrice = _quote?.totalPrice;

    try {
      await _loadCompanyVehicles(_route!, forceRefresh: true);
      if (!mounted) return;

      _setStateSafe(() {
        _isRefreshingVehicleOptions = false;
        _applySelectedQuote(
          animatePrice:
              previousPrice != null &&
              (_vehicleQuotes[_selectedVehicleType]?.totalPrice !=
                  previousPrice),
        );
      });
      debugPrint('[RoutePreview] vehicle_refresh trigger=$trigger');
    } catch (e) {
      debugPrint('Error refreshing vehicle options: $e');
      if (!mounted) return;
      _setStateSafe(() {
        _isRefreshingVehicleOptions = false;
      });
    }
  }

  Future<void> _loadRouteAndQuote() async {
    final loadWatch = Stopwatch()..start();
    debugPrint('[RoutePreview] start waypoints=${2 + widget.stops.length}');
    // Asegurar que el teclado esté cerrado antes de iniciar cálculos pesados
    FocusManager.instance.primaryFocus?.unfocus();

    setState(() {
      _isLoadingRoute = true;
      _isLoadingQuote = true;
      _errorMessage = null;
    });

    try {
      final waypoints = _buildWaypoints();
      if (widget.temporaryBoatMode) {
        await _loadTemporaryBoatRouteAndQuote(waypoints, loadWatch);
        return;
      }

      final route = await RoutePreviewCache.instance
          .getOrFetchRoute(waypoints: waypoints, routeMode: 'navigation')
          .timeout(
            const Duration(seconds: 12),
            onTimeout: () {
              debugPrint('Mapbox routing timeout after 12s');
              return null;
            },
          );

      if (route == null) {
        throw Exception('No se pudo calcular la ruta');
      }

      if (!mounted) {
        debugPrint('🔍 TripPreviewScreen: aborted - not mounted after routing');
        return;
      }
      debugPrint(
        '[RoutePreview] route_ready ms=${loadWatch.elapsedMilliseconds} points=${route.geometry.length} km=${route.distanceKm.toStringAsFixed(2)}',
      );
      await _prepareRouteForRendering(route);
      await _loadQuoteForRoute(route, loadWatch);
      debugPrint('[RoutePreview] done ms=${loadWatch.elapsedMilliseconds}');
    } on TimeoutException catch (e, stackTrace) {
      debugPrint('Timeout loading route/quote: $e');
      debugPrint('Stack trace: $stackTrace');
      debugPrint('[RoutePreview] timeout ms=${loadWatch.elapsedMilliseconds}');
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'No se pudo calcular la ruta (timeout). Intenta de nuevo.';
        _isLoadingRoute = false;
        _isLoadingQuote = false;
      });
    } catch (e, stackTrace) {
      debugPrint('Error loading route and quote: $e');
      debugPrint('Stack trace: $stackTrace');
      debugPrint(
        '[RoutePreview] error ms=${loadWatch.elapsedMilliseconds} error=$e',
      );
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Error: ${e.toString()}';
        _isLoadingRoute = false;
        _isLoadingQuote = false;
      });
    } finally {
      loadWatch.stop();
    }
  }

  Future<void> _loadTemporaryBoatRouteAndQuote(
    List<LatLng> waypoints,
    Stopwatch loadWatch,
  ) async {
    debugPrint(
      '[RoutePreview] mode=fluvial raw_waypoints=${waypoints.length} source=temporary_boat_osm_waterway',
    );

    final baseRoute = MapboxRoute(
      distance: _measureRouteDistance(waypoints),
      duration: _measureRouteDistance(waypoints) / 4.2,
      geometry: const [],
      routeSummary: 'Ruta fluvial temporal',
    );
    final route = await _buildTemporaryBoatRoute(baseRoute);

    if (route == null) {
      if (!mounted) return;
      _setStateSafe(() {
        _route = null;
        _isLoadingRoute = false;
        _isLoadingQuote = false;
        _animatedRoutePoints = const [];
        _lastAnimatedRouteCount = 0;
        _errorMessage = _temporaryBoatErrorMessage();
      });
      _scheduleMapActivation();
      if (!_slideAnimationController.isCompleted) {
        _slideAnimationController.forward();
      }
      return;
    }

    if (!mounted) return;
    debugPrint(
      '[RoutePreview] route_ready ms=${loadWatch.elapsedMilliseconds} points=${route.geometry.length} km=${route.distanceKm.toStringAsFixed(2)}',
    );

    await _prepareRouteForRendering(route);
    await _loadQuoteForRoute(route, loadWatch);
    debugPrint('[RoutePreview] done ms=${loadWatch.elapsedMilliseconds}');
  }

  String _temporaryBoatErrorMessage() {
    return switch (_temporaryBoatRouteFailureReason) {
      'origin_far_from_water' =>
        'Tu punto de origen no esta cerca de una ruta fluvial.',
      'destination_far_from_water' =>
        'El destino no esta cerca de una ruta fluvial.',
      'overpass_temporary_error' ||
      'overpass_status_504' ||
      'overpass_status_503' ||
      'overpass_status_502' ||
      'overpass_status_500' =>
        'No se pudo consultar la red fluvial en este momento.',
      'no_path' || 'segment_0_no_path' || 'single_geometry_no_candidate' =>
        'No encontramos un camino fluvial confiable entre esos puntos.',
      _ => 'Sin ruta fluvial disponible en esta zona.',
    };
  }

  Future<void> _loadCompanyVehicles(
    MapboxRoute route, {
    bool forceRefresh = false,
  }) async {
    // Evitar cargas duplicadas mientras una petición sigue en vuelo.
    if ((!forceRefresh && _companyVehiclesLoaded) ||
        _isLoadingCompanyVehicles) {
      debugPrint(
        '🔍 TripPreviewScreen: se omitió _loadCompanyVehicles duplicado',
      );
      return;
    }

    if (!forceRefresh) {
      _companyVehiclesLoaded = true;
    }
    _isLoadingCompanyVehicles = true;

    try {
      final start = widget.origin;
      final double distanciaKm = route.distanceKm;
      final int duracionMin = route.durationMinutes.ceil();
      final municipio =
          widget.origin.municipality ??
          widget.destination.municipality ??
          CompanyVehicleService.extractMunicipalityFromAddress(
            widget.origin.address,
          ) ??
          CompanyVehicleService.findNearestMunicipality(
            start.latitude,
            start.longitude,
          );

      if (municipio == null || municipio.trim().isEmpty) {
        if (mounted) {
          setState(() {
            _nearbyDriversInLargeRadius = 0;
            _noVehiclesAvailable = true;
            _noVehiclesMessage =
                'No hay empresas disponibles cerca de tu punto de origen';
            _vehicles = [];
            _vehicleQuotes.clear();
          });
        }
        return;
      }

      debugPrint('🔍 TripPreviewScreen: _loadCompanyVehicles started');
      debugPrint('🏘️ Municipio resuelto para cotización: $municipio');

      final response = await CompanyVehicleService.getCompaniesByMunicipality(
        latitud: start.latitude,
        longitud: start.longitude,
        municipio: municipio,
        distanciaKm: distanciaKm,
        duracionMinutos: duracionMin,
      );

      _nearbyDriversInLargeRadius = response.totalConductoresCerca;

      if (!mounted) return;

      if (response.success && response.vehiculosDisponibles.isNotEmpty) {
        debugPrint('🔍 TripPreviewScreen: Got valid vehicle response');

        // Normalizar texto para comparación robusta (sin tildes, minúsculas)
        String normalize(String? text) {
          if (text == null) return '';
          return text
              .toLowerCase()
              .replaceAll(RegExp(r'[áàäâ]'), 'a')
              .replaceAll(RegExp(r'[éèëê]'), 'e')
              .replaceAll(RegExp(r'[íìïî]'), 'i')
              .replaceAll(RegExp(r'[óòöô]'), 'o')
              .replaceAll(RegExp(r'[úùüû]'), 'u')
              .replaceAll('ñ', 'n');
        }

        final normalizedMunicipio = normalize(municipio);
        const maxDriverDistanceKm = 35.0;

        // Resolver detalles de empresa una sola vez evita repetir búsquedas por ID.
        final companyDetailsMap = {for (var e in response.empresas) e.id: e};

        // Filtrar por municipio y distancia mantiene la lista alineada con la
        // zona real donde se encuentra el usuario.
        final filteredVehicles = <AvailableVehicleType>[];
        for (var v in response.vehiculosDisponibles) {
          final exactMunicipioCompanies = <CompanyVehicleOption>[];

          for (final e in v.empresas) {
            final details = companyDetailsMap[e.id];
            final companyMunicipio = details?.municipio;

            final driverDistanceKm = e.distanciaConductorKm;
            if (driverDistanceKm != null &&
                driverDistanceKm > maxDriverDistanceKm) {
              continue;
            }

            if (companyMunicipio == null || companyMunicipio.trim().isEmpty) {
              if (driverDistanceKm != null &&
                  driverDistanceKm <= maxDriverDistanceKm) {
                exactMunicipioCompanies.add(e);
              }
              continue;
            }

            final companyMun = normalize(companyMunicipio);
            if (companyMun == normalizedMunicipio) {
              exactMunicipioCompanies.add(e);
            }
          }
          final availableCompanies = exactMunicipioCompanies;

          if (availableCompanies.isNotEmpty) {
            if (v.empresaRecomendada != null &&
                availableCompanies.contains(v.empresaRecomendada)) {
              availableCompanies.remove(v.empresaRecomendada);
              availableCompanies.insert(0, v.empresaRecomendada!);
            }

            filteredVehicles.add(
              AvailableVehicleType(
                tipo: v.tipo,
                nombre: v.nombre,
                empresas: availableCompanies,
              ),
            );
          }
        }

        String normalizeVehicleType(String type) {
          final t = type.trim().toLowerCase();
          if (t == 'moto_taxi' || t == 'moto taxi') return 'mototaxi';
          return t;
        }

        int vehiclePriority(String type) {
          switch (normalizeVehicleType(type)) {
            case 'moto':
              return 0;
            case 'mototaxi':
              return 1;
            case 'taxi':
              return 2;
            case 'carro':
            case 'auto':
              return 3;
            default:
              return 10;
          }
        }

        final effectiveVehicles = List<AvailableVehicleType>.from(
          filteredVehicles,
        );

        final hasMototaxi = effectiveVehicles.any(
          (v) => normalizeVehicleType(v.tipo) == 'mototaxi',
        );

        if (!hasMototaxi) {
          AvailableVehicleType? motoSource;
          for (final v in effectiveVehicles) {
            if (normalizeVehicleType(v.tipo) == 'moto' &&
                v.empresas.isNotEmpty) {
              motoSource = v;
              break;
            }
          }

          if (motoSource != null) {
            effectiveVehicles.add(
              AvailableVehicleType(
                tipo: 'mototaxi',
                nombre: 'Mototaxi',
                empresas: List<CompanyVehicleOption>.from(motoSource.empresas),
              ),
            );
            debugPrint(
              '🛠️ Fallback UI: se agrega mototaxi usando empresas de moto para mantener visibilidad en el drag',
            );
          }
        }

        effectiveVehicles.sort(
          (a, b) => vehiclePriority(a.tipo).compareTo(vehiclePriority(b.tipo)),
        );

        if (effectiveVehicles.isEmpty) {
          setState(() {
            _noVehiclesAvailable = true;
            _noVehiclesMessage =
                'No hay conductores disponibles cerca de tu ubicación';
            _vehicles = [];
            _vehicleQuotes.clear();
          });
          return;
        }

        _vehicles = _mapToVehicleInfo(effectiveVehicles);

        debugPrint(
          '🚗 Vehículos mapeados (con conductores): ${_vehicles.length}',
        );
        for (var v in _vehicles) {
          debugPrint('   - ${v.type}: ${v.name}');
        }

        _companiesPerVehicle = {};

        _vehicleQuotes.clear();

        for (var v in effectiveVehicles) {
          _companiesPerVehicle[v.tipo] = v.empresas;

          _selectedCompanyPerVehicle.remove(v.tipo);
          if (v.empresas.isNotEmpty) {
            _buildRandomQuoteForVehicle(v.tipo, v.empresas);
            debugPrint(
              '💰 Quote promedio (azar) para ${v.tipo}: \$${_vehicleQuotes[v.tipo]?.totalPrice ?? 0}',
            );
          }
        }

        debugPrint(
          '📊 VehicleQuotes generados: ${_vehicleQuotes.keys.toList()}',
        );
        debugPrint(
          '👥 Total conductores cerca: ${response.totalConductoresCerca}',
        );

        if (_vehicles.isNotEmpty &&
            !_vehicles.any((v) => v.type == _selectedVehicleType)) {
          debugPrint(
            '⚠️ Vehículo seleccionado $_selectedVehicleType no disponible, cambiando a ${_vehicles.first.type}',
          );
          _selectedVehicleType = _vehicles.first.type;
        }

        setState(() {
          _noVehiclesAvailable = false;
          _noVehiclesMessage = null;
        });
      } else {
        String message;
        if (!response.hasEmpresas) {
          message = 'No hay empresas de transporte en esta zona';
        } else if (!response.hasVehicles) {
          message = 'No hay vehículos disponibles en esta zona';
        } else {
          message =
              response.message ?? 'No hay conductores disponibles en esta zona';
        }

        setState(() {
          _noVehiclesAvailable = true;
          _nearbyDriversInLargeRadius = response.totalConductoresCerca;
          _noVehiclesMessage = message;
          _vehicles = [];
          _vehicleQuotes.clear();
        });
      }
    } catch (e) {
      debugPrint('Error loading company vehicles: $e');
      setState(() {
        _nearbyDriversInLargeRadius = 0;
        _noVehiclesAvailable = true;
        _noVehiclesMessage = 'Error al buscar vehículos disponibles';
        _vehicles = [];
      });
    } finally {
      _isLoadingCompanyVehicles = false;
    }
  }

  void _applySelectedQuote({bool animatePrice = false}) {
    final nextQuote = _vehicleQuotes[_selectedVehicleType];
    _quote = nextQuote;

    if (nextQuote == null) {
      return;
    }

    final nextPrice = nextQuote.totalPrice;
    _targetPrice = nextPrice;

    if (animatePrice && (_animatedPrice - nextPrice).abs() >= 1) {
      _animatePriceChange();
      return;
    }

    _startPrice = nextPrice;
    _animatedPrice = nextPrice;
  }

  List<VehicleInfo> _mapToVehicleInfo(List<AvailableVehicleType> types) {
    return types.map((t) {
      IconData icon;
      String imagePath;
      String desc;
      String? pinPath;

      switch (t.tipo.trim().toLowerCase()) {
        case 'moto':
          icon = Icons.two_wheeler;
          imagePath = 'assets/images/vehicles/moto3d.png';
          desc = 'Rápido y económico';
          break;
        case 'carro':
        case 'auto':
          icon = Icons.directions_car;
          imagePath = 'assets/images/vehicles/auto3d.png';
          desc = 'Cómodo y seguro';
          break;
        case 'moto_taxi':
        case 'moto taxi':
        case 'mototaxi':
          icon = Icons.electric_moped;
          imagePath = 'assets/images/vehicles/mototaxi3d.png';
          desc = 'Ideal para cargas';
          break;
        case 'taxi':
          icon = Icons.local_taxi;
          imagePath = 'assets/images/vehicles/taxi3d.png';
          desc = 'Tradicional y confiable';
          pinPath = 'assets/images/vehicles/iconvehicles/taxiicon.png';
          break;
        default:
          icon = Icons.directions_car;
          imagePath = 'assets/images/vehicles/auto3d.png';
          desc = 'Servicio de transporte';
      }

      return VehicleInfo(
        type: t.tipo,
        name: t.nombre,
        description: desc,
        icon: icon,
        imagePath: imagePath,
        pinIconPath: pinPath,
        config: {},
      );
    }).toList();
  }

  void _updateQuoteForVehicle(
    String type,
    CompanyVehicleOption option, {
    bool isRandomEstimate = false,
    int randomCompanyCount = 0,
  }) {
    // Usar datos de la ruta si está disponible, con validaciones de seguridad.
    double distKm = _route?.distanceKm ?? 0;
    double durMinRaw = _route?.durationMinutes ?? 0;

    // Validación de seguridad: asegurar valores finitos antes de usar.
    if (!distKm.isFinite) distKm = 0;
    if (!durMinRaw.isFinite) durMinRaw = 0;

    final durMin = durMinRaw.ceil();
    final totalPriceCopApprox = _normalizeCopApprox(option.tarifaTotal);

    _vehicleQuotes[type] = TripQuote(
      distanceKm: distKm,
      durationMinutes: durMin,
      basePrice: option.tarifaBase,
      distancePrice: option.costoDistancia,
      timePrice: option.costoTiempo,
      surchargePrice: option.recargoPrecio,
      totalPrice: totalPriceCopApprox,
      periodType: option.periodo,
      surchargePercentage: option.recargoPorcentaje,
      surgeMultiplier: option.surgeMultiplier,
      pickupEtaMinutes: option.pickupEtaMinutes,
      driverDistanceKm: option.distanciaConductorKm,
      companyId: isRandomEstimate ? null : option.id,
      companyName: isRandomEstimate ? 'Al azar' : option.nombre,
      companyLogoUrl: isRandomEstimate ? null : option.logoUrl,
      isRandomEstimate: isRandomEstimate,
      randomCompanyCount: randomCompanyCount,
    );
  }

  void _buildRandomQuoteForVehicle(
    String type,
    List<CompanyVehicleOption> companies,
  ) {
    if (companies.isEmpty) return;

    final count = companies.length;
    double avgTarifaBase = 0;
    double avgCostoDistancia = 0;
    double avgCostoTiempo = 0;
    double avgRecargo = 0;
    double avgTarifaTotal = 0;
    double avgSurge = 0;

    double etaSum = 0;
    int etaCount = 0;
    double driverDistSum = 0;
    int driverDistCount = 0;

    for (final company in companies) {
      avgTarifaBase += company.tarifaBase;
      avgCostoDistancia += company.costoDistancia;
      avgCostoTiempo += company.costoTiempo;
      avgRecargo += company.recargoPrecio;
      avgTarifaTotal += company.tarifaTotal;
      avgSurge += company.surgeMultiplier;

      if (company.pickupEtaMinutes != null) {
        etaSum += company.pickupEtaMinutes!;
        etaCount++;
      }
      if (company.distanciaConductorKm != null) {
        driverDistSum += company.distanciaConductorKm!;
        driverDistCount++;
      }
    }

    final base = avgTarifaBase / count;
    final dist = avgCostoDistancia / count;
    final time = avgCostoTiempo / count;
    final surcharge = avgRecargo / count;
    final total = _normalizeCopApprox(avgTarifaTotal / count);
    final surge = avgSurge / count;

    final first = companies.first;
    final randomOption = CompanyVehicleOption(
      id: 0,
      nombre: 'Al azar',
      conductores: companies.fold<int>(0, (acc, e) => acc + e.conductores),
      tarifaTotal: total,
      tarifaBase: base,
      costoDistancia: dist,
      costoTiempo: time,
      recargoPrecio: surcharge,
      periodo: first.periodo,
      recargoPorcentaje: first.recargoPorcentaje,
      surgeMultiplier: surge,
      pickupEtaMinutes: etaCount > 0 ? (etaSum / etaCount) : null,
      distanciaConductorKm: driverDistCount > 0
          ? (driverDistSum / driverDistCount)
          : null,
    );

    _updateQuoteForVehicle(
      type,
      randomOption,
      isRandomEstimate: true,
      randomCompanyCount: count,
    );
  }

  void _onCompanyChanged(String vehicleType, int? newCompanyId) {
    final companies =
        _companiesPerVehicle[vehicleType] ?? const <CompanyVehicleOption>[];
    if (companies.isEmpty) {
      debugPrint('⚠️ _onCompanyChanged sin empresas para tipo: $vehicleType');
      return;
    }

    final defaultOption = companies.first;

    CompanyVehicleOption? newOption;
    if (newCompanyId == null) {
      _buildRandomQuoteForVehicle(vehicleType, companies);
    } else {
      for (final company in companies) {
        if (company.id == newCompanyId) {
          newOption = company;
          break;
        }
      }

      if (newOption == null) {
        debugPrint(
          '⚠️ Empresa $newCompanyId no encontrada para $vehicleType, usando opción por defecto',
        );
        newOption = defaultOption;
      }

      _updateQuoteForVehicle(vehicleType, newOption);
    }

    setState(() {
      final existsInCurrentList =
          newCompanyId != null && companies.any((c) => c.id == newCompanyId);

      if (!existsInCurrentList) {
        _selectedCompanyPerVehicle.remove(vehicleType);
      } else {
        _selectedCompanyPerVehicle[vehicleType] = newCompanyId;
      }

      if (_selectedVehicleType == vehicleType) {
        _quote = _vehicleQuotes[vehicleType];
        if (_quote != null) {
          _targetPrice = _quote!.totalPrice;
          _animatePriceChange();
        }
      }
    });
  }

  double _normalizeCopApprox(double amount) {
    if (!amount.isFinite || amount <= 0) return 0;
    return (amount / 100).round() * 100.0;
  }

  /// Cambia el vehículo seleccionado con animación
  void _selectVehicle(String vehicleType) {
    if (vehicleType == _selectedVehicleType) return;

    // Verificar que el precio actual sea válido antes de usarlo como inicio.
    if (_quote != null) {
      _startPrice = _animatedPrice;
    }

    setState(() {
      _selectedVehicleType = vehicleType;
      _quote = _vehicleQuotes[vehicleType];
      if (_quote != null) {
        _targetPrice = _quote!.totalPrice;
      }
    });

    // Animar el precio
    _animatePriceChange();
  }

  /// Muestra el selector de empresas en una hoja inferior.
  void _showCompanyPicker(
    BuildContext context,
    String vehicleType,
    List<CompanyVehicleOption> companies,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => CompanyPickerSheet(
        companies: companies,
        selectedCompanyId: _selectedCompanyPerVehicle[vehicleType],
        isDark: Theme.of(context).brightness == Brightness.dark,
        onCompanySelected: (newId) {
          _onCompanyChanged(vehicleType, newId);
        },
      ),
    );
  }

  /// Anima el cambio de precio
  void _animatePriceChange() {
    _startPrice = _animatedPrice;
    _priceAnimationController.reset();
    _priceAnimationController.forward();
  }

  /// Callback para la animación de precio (listener único)
  void _onPriceAnimationTick() {
    if (!mounted) return;
    setState(() {
      _animatedPrice =
          _startPrice + (_targetPrice - _startPrice) * _priceAnimation.value;
    });
  }

  Future<void> _fitMapToRouteAnimated({bool force = false}) async {
    if (_route == null || !_mapReady || (!_followRouteViewport && !force)) {
      return;
    }

    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _route == null || !_mapReady) return;

    // Encontrar los límites de la ruta
    double minLat = double.infinity;
    double maxLat = double.negativeInfinity;
    double minLng = double.infinity;
    double maxLng = double.negativeInfinity;

    for (var point in _route!.geometry) {
      if (point.latitude < minLat) minLat = point.latitude;
      if (point.latitude > maxLat) maxLat = point.latitude;
      if (point.longitude < minLng) minLng = point.longitude;
      if (point.longitude > maxLng) maxLng = point.longitude;
    }

    final bounds = LatLngBounds(LatLng(minLat, minLng), LatLng(maxLat, maxLng));
    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final safePadding = mediaQuery.padding;
    final effectiveSheetSize = TripVehicleBottomSheet.nearestSheetAnchor(
      _currentSheetSize,
    );
    final normalizedSheet =
        ((effectiveSheetSize - TripVehicleBottomSheet.collapsedSheetSize) /
                (TripVehicleBottomSheet.expandedSheetSize -
                    TripVehicleBottomSheet.collapsedSheetSize))
            .clamp(0.0, 1.0);
    final easedSheet = Curves.easeOutCubic.transform(normalizedSheet);
    final horizontalPadding =
        lerpDouble(
              screenSize.width * 0.15,
              screenSize.width * 0.23,
              easedSheet,
            )!
            .clamp(_mapBadgeMinHorizontalPadding, _mapBadgeMaxHorizontalPadding)
            .toDouble();
    final topPadding =
        lerpDouble(
          screenSize.height * 0.18,
          screenSize.height * 0.16,
          easedSheet,
        )!.clamp(104.0, 152.0).toDouble() +
        safePadding.top;
    final bottomPadding =
        lerpDouble(
          screenSize.height * 0.20,
          screenSize.height * 0.62,
          easedSheet,
        )!.clamp(148.0, 520.0).toDouble() +
        safePadding.bottom;

    // Reservar mas aire lateral evita que los badges se recorten cuando el
    // origen o destino quedan muy cerca de los bordes del mapa.
    final cameraFit = CameraFit.bounds(
      bounds: bounds,
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        topPadding,
        horizontalPadding,
        bottomPadding,
      ),
    );

    final fittedCamera = cameraFit.fit(_mapController.camera);
    _animateRouteViewport(
      center: fittedCamera.center,
      zoom: fittedCamera.zoom,
      duration: force
          ? const Duration(milliseconds: 220)
          : const Duration(milliseconds: 180),
    );
  }

  void _animateRouteViewport({
    required LatLng center,
    required double zoom,
    required Duration duration,
  }) {
    if (!_mapReady) return;

    _sheetCameraAnimationTimer?.cancel();

    final startCenter = _mapController.camera.center;
    final startZoom = _mapController.camera.zoom;
    final deltaLat = (startCenter.latitude - center.latitude).abs();
    final deltaLng = (startCenter.longitude - center.longitude).abs();
    final deltaZoom = (startZoom - zoom).abs();

    if (deltaLat < 0.00005 && deltaLng < 0.00005 && deltaZoom < 0.02) {
      _mapController.move(center, zoom);
      return;
    }

    // El mapa se reajusta al caer en cada snap del panel, así que la animación
    // puede ser corta pero algo más estable para mantener la ruta completa.
    final totalSteps = duration.inMilliseconds <= 180 ? 6 : 8;
    final stepDuration = duration ~/ totalSteps;
    var currentStep = 0;

    _sheetCameraAnimationTimer = Timer.periodic(stepDuration, (timer) {
      if (!mounted || !_mapReady) {
        timer.cancel();
        return;
      }

      currentStep += 1;
      final progress = Curves.easeOutQuart.transform(currentStep / totalSteps);
      final nextCenter = LatLng(
        lerpDouble(startCenter.latitude, center.latitude, progress)!,
        lerpDouble(startCenter.longitude, center.longitude, progress)!,
      );
      final nextZoom = lerpDouble(startZoom, zoom, progress)!;

      try {
        _mapController.move(nextCenter, nextZoom);
      } catch (_) {
        timer.cancel();
        return;
      }

      if (currentStep >= totalSteps) {
        timer.cancel();
        _sheetCameraAnimationTimer = null;
        try {
          _mapController.move(center, zoom);
        } catch (_) {
          // Ignorado: si el mapa deja de estar listo durante el cierre,
          // el siguiente refit volverá a sincronizar la cámara.
        }
      }
    });
  }

  void _scheduleMapActivation({bool immediate = false}) {
    if (_shouldRenderMap) {
      return;
    }

    if (immediate) {
      _mapActivationQueued = false;
      _setStateSafe(() {
        _shouldRenderMap = true;
      });
      return;
    }

    if (_mapActivationQueued) {
      return;
    }

    _mapActivationQueued = true;
    Future<void>.delayed(_deferredMapActivationDelay, () {
      _mapActivationQueued = false;
      if (!mounted || _shouldRenderMap) {
        return;
      }
      _setStateSafe(() {
        _shouldRenderMap = true;
      });
    });
  }

  Widget _buildDeferredMapPlaceholder(bool isDark) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Mientras el mapa termina de montarse mantenemos un fondo neutro, sin
    // añadir mensajes extra que interrumpan la experiencia del cliente.
    return Container(
      key: const ValueKey<String>('trip-preview-map-placeholder'),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            isDark
                ? colorScheme.surfaceContainerHighest
                : colorScheme.surfaceContainerLow,
            isDark ? colorScheme.surface : colorScheme.surfaceContainerLowest,
          ],
        ),
      ),
      child: const SizedBox.expand(),
    );
  }

  String _getVehicleName(String type) {
    if (_vehicles.isEmpty) return _vehicleNameFromType(type);

    final vehicle = _vehicles.firstWhere(
      (v) => v.type == type,
      orElse: () => VehicleInfo(
        type: type,
        name: _vehicleNameFromType(type),
        description: '',
        icon: Icons.directions_car,
        imagePath: 'assets/images/vehicles/auto3d.png',
        config: const {},
      ),
    );
    return vehicle.name;
  }

  String _vehicleNameFromType(String type) {
    switch (type.trim().toLowerCase()) {
      case 'moto':
        return 'Moto';
      case 'moto_taxi':
      case 'moto taxi':
      case 'mototaxi':
        return 'Mototaxi';
      case 'taxi':
        return 'Taxi';
      case 'carro':
      case 'auto':
        return 'Carro';
      default:
        return type;
    }
  }

  double _routeFocusButtonBottomOffset(
    BuildContext context,
    double currentSheetSize,
  ) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final safeBottom = MediaQuery.of(context).padding.bottom;
    return (screenHeight * currentSheetSize + safeBottom + 20)
        .clamp(140.0, screenHeight * 0.76)
        .toDouble();
  }

  bool get _shouldShowTripTimeBadges {
    if (widget.temporaryBoatMode) return false;
    return _nearbyDriversInLargeRadius > 0 && _quote?.pickupEtaMinutes != null;
  }

  String _bestLocationLabel(SimpleLocation location) {
    final display = location.displayName.trim();
    if (display.isNotEmpty) {
      return display;
    }

    final address = location.address.trim();
    if (address.isEmpty) {
      return 'Ubicación';
    }

    final firstSegment = address.split(',').first.trim();
    return firstSegment.isEmpty ? address : firstSegment;
  }

  String _buildOriginBadgeLabel() {
    if (!_shouldShowTripTimeBadges) {
      return _bestLocationLabel(widget.origin);
    }

    final rawMinutes = _quote?.pickupEtaMinutes?.ceil() ?? 0;
    final pickupMinutes = rawMinutes <= 0 ? 1 : rawMinutes;
    return 'En $pickupMinutes min';
  }

  LatLng get _previewOriginPoint {
    if (widget.temporaryBoatMode && _temporaryBoatFinalOrigin != null) {
      return _temporaryBoatFinalOrigin!;
    }
    return widget.origin.toLatLng();
  }

  LatLng get _previewDestinationPoint {
    if (widget.temporaryBoatMode && _temporaryBoatFinalDestination != null) {
      return _temporaryBoatFinalDestination!;
    }
    return widget.destination.toLatLng();
  }

  String _buildDestinationBadgeLabel() {
    if (!_shouldShowTripTimeBadges || _route == null) {
      return _bestLocationLabel(widget.destination);
    }

    final pickupMinutes = _quote?.pickupEtaMinutes?.ceil() ?? 0;
    final routeMinutes = _route!.durationMinutes.ceil();
    final arrivalTime = DateTime.now().add(
      Duration(minutes: pickupMinutes + routeMinutes),
    );

    return 'Llegada: ${_formatArrivalTime(arrivalTime)}';
  }

  String _formatArrivalTime(DateTime dateTime) {
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final period = dateTime.hour >= 12 ? 'p. m.' : 'a. m.';
    return '$hour:$minute $period';
  }

  Widget _buildMapBadgeOverlays(bool showTripTimeBadges) {
    return Positioned.fill(
      child: IgnorePointer(
        child: ValueListenableBuilder<int>(
          valueListenable: _mapViewportVersion,
          builder: (context, _, child) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final overlaySize = Size(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );

                return Stack(
                  children: [
                    _buildMapBadgeOverlay(
                      context: context,
                      overlaySize: overlaySize,
                      point: _previewOriginPoint,
                      label: _buildOriginBadgeLabel(),
                      emphasized: showTripTimeBadges,
                      preferRightSide: true,
                      sideGap: 14,
                      verticalGap: 14,
                      anchorOffset: Offset.zero,
                    ),
                    _buildMapBadgeOverlay(
                      context: context,
                      overlaySize: overlaySize,
                      point: _previewDestinationPoint,
                      label: _buildDestinationBadgeLabel(),
                      emphasized: showTripTimeBadges,
                      preferRightSide: false,
                      // El pin de destino ocupa más volumen visual que el
                      // origen, así que el badge usa un sesgo extra para no
                      // quedar pegado al marcador.
                      sideGap: 40,
                      verticalGap: 28,
                      anchorOffset: const Offset(-10, -12),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildMapBadgeOverlay({
    required BuildContext context,
    required Size overlaySize,
    required LatLng point,
    required String label,
    required bool emphasized,
    required bool preferRightSide,
    required double sideGap,
    required double verticalGap,
    required Offset anchorOffset,
  }) {
    const badgeWidth = 156.0;
    const badgeHeight = 42.0;
    final safePadding = MediaQuery.of(context).padding;
    final pointOffset =
        _mapController.camera.latLngToScreenOffset(point) + anchorOffset;
    final preferRight = preferRightSide
        ? pointOffset.dx <= overlaySize.width * 0.62
        : pointOffset.dx < overlaySize.width * 0.38;
    final preferredLeft = preferRight
        ? pointOffset.dx + sideGap
        : pointOffset.dx - badgeWidth - sideGap;
    final minLeft = 10.0;
    final maxLeft = overlaySize.width - badgeWidth - 10.0;
    final sheetTop =
        overlaySize.height -
        (overlaySize.height * _currentSheetSize) -
        safePadding.bottom;
    final minTop = safePadding.top + 82.0;
    final maxTop = (sheetTop - badgeHeight - 14).clamp(minTop, double.infinity);
    final preferredTop = pointOffset.dy - badgeHeight - verticalGap;
    final fallbackTop = pointOffset.dy + verticalGap;
    final top = preferredTop >= minTop ? preferredTop : fallbackTop;

    return Positioned(
      left: preferredLeft.clamp(minLeft, maxLeft),
      top: top.clamp(minTop, maxTop),
      width: badgeWidth,
      child: Align(
        alignment: preferRight ? Alignment.centerLeft : Alignment.centerRight,
        child: TripPreviewAnimatedMapBadge(
          animation: _markerAnimationController,
          entryOffset: Offset(preferRight ? 10 : -10, 10),
          label: label,
          emphasized: emphasized,
        ),
      ),
    );
  }

  int _routeAnimationBatchSize(int totalPoints) {
    if (totalPoints > 220) {
      return 6;
    }
    if (totalPoints > 140) {
      return 4;
    }
    return 2;
  }

  void _startMapOverlayAnimationsIfNeeded() {
    if (_route == null || !_mapReady) {
      return;
    }

    if (_markerAnimationController.value == 0) {
      _markerAnimationController.forward();
    }

    if (_routeAnimationController.value == 0) {
      _routeAnimationController.forward();
    }

    _notifyMapViewportChanged();
  }

  void _notifyMapViewportChanged() {
    if (!_mapReady) {
      return;
    }

    _mapViewportVersion.value = _mapViewportVersion.value + 1;
  }

  void _returnToHomePreservingMap() {
    if (!mounted) {
      return;
    }

    final navigator = Navigator.of(context);

    // Reutilizar el home existente evita reinstanciar su mapa al salir del
    // preview y mantiene viva la caché visual del tab principal.
    if (navigator.canPop()) {
      navigator.popUntil(
        (route) => route.settings.name == RouteNames.home || route.isFirst,
      );
      return;
    }

    navigator.pushNamedAndRemoveUntil(RouteNames.home, (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    // Debounce de logs para evitar saturar la consola en cada frame.
    // debugPrint('🔍 TripPreviewScreen: build called');

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.darkBackground
          : AppColors.lightBackground,
      body: Stack(
        children: [
          // Montar el mapa unos milisegundos después permite mostrar la ruta y
          // la cotización primero, y reutilizar mejor el caché de tiles.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _shouldRenderMap
                ? _buildMap(isDark)
                : _buildDeferredMapPlaceholder(isDark),
          ),

          // El botón de regreso queda centrado respecto al resumen y ahora
          // siempre devuelve al home principal del usuario.
          TripPreviewTopOverlay(
            slideAnimation: _topPanelSlideAnimation,
            fadeAnimation: _topPanelFadeAnimation,
            isDark: isDark,
            origin: widget.origin,
            destination: widget.destination,
            onBack: () {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _returnToHomePreservingMap();
              });
            },
            // Un solo CTA devuelve al selector con el destino listo para editar.
            onChangeTap: () {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (Navigator.canPop(context)) {
                  Navigator.pop(context, TripPreviewEditTarget.destination);
                }
              });
            },
          ),

          // Mantener el panel visible en su tamaño mínimo evita que el drag se
          // convierta en un pill suelto y conserva el contexto del viaje.
          if (!_isLoadingRoute && _errorMessage == null)
            Builder(
              builder: (context) {
                if (_draggableController.isAttached &&
                    !_sheetListenerAttached) {
                  _draggableController.addListener(_handleSheetSizeChange);
                  _sheetListenerAttached = true;
                }

                // Escuchar el tamaño del sheet por separado mantiene el drag
                // suelto y evita reconstruir todo el preview en cada frame.
                return ValueListenableBuilder<double>(
                  valueListenable: _sheetSizeListenable,
                  builder: (context, currentSheetSize, child) {
                    return TripVehicleBottomSheet(
                      controller: _draggableController,
                      slideAnimation: _slideAnimation,
                      isDark: isDark,
                      vehicles: _vehicles,
                      vehicleQuotes: _vehicleQuotes,
                      selectedVehicleType: _selectedVehicleType ?? '',
                      selectedQuote: _quote,
                      selectedVehicleName: _selectedVehicleType != null
                          ? _getVehicleName(_selectedVehicleType!)
                          : '',
                      onVehicleTap: (vehicle, quote, isSelected) {
                        if (!isSelected) {
                          _selectVehicle(vehicle.type);
                          return;
                        }
                        if (quote != null) {
                          showTripVehicleDetailSheet(
                            context: context,
                            vehicle: vehicle,
                            quote: quote,
                            isDark: isDark,
                          );
                        }
                      },
                      onConfirm: _confirmTrip,
                      companiesPerVehicle: _companiesPerVehicle,
                      selectedCompanyIds: _selectedCompanyPerVehicle,
                      onCompanyChanged: _onCompanyChanged,
                      onOpenCompanyPicker: (type, companies) =>
                          _showCompanyPicker(context, type, companies),
                      currentSheetSize: currentSheetSize,
                      noVehiclesAvailable: _noVehiclesAvailable,
                      noVehiclesMessage: _noVehiclesMessage,
                      isLoading: _isLoadingQuote || _isRefreshingVehicleOptions,
                      lockDrag: widget.temporaryBoatMode,
                      modeLabel: widget.temporaryBoatMode
                          ? 'Modo fluvial'
                          : null,
                      navigationActionLabel: widget.temporaryBoatMode
                          ? 'Navegar'
                          : null,
                      onNavigationTap:
                          widget.temporaryBoatMode && _route != null
                          ? _openTemporaryBoatNavigation
                          : null,
                    );
                  },
                );
              },
            ),

          // Cuando el usuario mueve el mapa, el botón le devuelve el encuadre
          // natural de la ruta sin pelear con el gesto manual.
          if (_route != null)
            ValueListenableBuilder<double>(
              valueListenable: _sheetSizeListenable,
              builder: (context, currentSheetSize, child) {
                return AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  right: 16,
                  bottom: _routeFocusButtonBottomOffset(
                    context,
                    currentSheetSize,
                  ),
                  child: IgnorePointer(
                    ignoring: !_showRouteFocusButton,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: _showRouteFocusButton ? 1 : 0,
                      child: AnimatedScale(
                        duration: const Duration(milliseconds: 220),
                        scale: _showRouteFocusButton ? 1 : 0.88,
                        curve: Curves.easeOutBack,
                        child: MapFocusButton(
                          icon: Icons.center_focus_strong_rounded,
                          tooltip: 'Volver a enfocar la ruta',
                          onTap: () {
                            _setStateSafe(() {
                              _followRouteViewport = true;
                              _showRouteFocusButton = false;
                            });
                            unawaited(_fitMapToRouteAnimated(force: true));
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          // Mensaje de error
          if (_errorMessage != null) _buildErrorOverlay(isDark),
        ],
      ),
    );
  }

  Widget _buildMap(bool isDark) {
    final showTripTimeBadges = _shouldShowTripTimeBadges;
    final routeColor = widget.temporaryBoatMode
        ? const Color(0xFF00B7D8)
        : AppColors.primary;
    final routeGradientColors = widget.temporaryBoatMode
        ? const [Color(0xFF45E0FF), Color(0xFF00B7D8), Color(0xFF0077B6)]
        : [AppColors.primaryLight, AppColors.primary, AppColors.primaryDark];

    return MapRetryWrapper(
      key: const ValueKey<String>('trip-preview-live-map'),
      isDark: isDark,
      builder: ({required mapKey, required onMapReady, required onTileError}) =>
          Stack(
            fit: StackFit.expand,
            children: [
              FlutterMap(
                key: mapKey,
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _previewOriginPoint,
                  initialZoom: 14,
                  minZoom: 4,
                  maxZoom: 18,
                  onMapReady: () {
                    _mapReady = true;
                    onMapReady();
                    _notifyMapViewportChanged();
                    if (_route != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (!mounted) return;
                        unawaited(_fitMapToRouteAnimated(force: true));
                        _startMapOverlayAnimationsIfNeeded();
                      });
                    }
                  },
                  onPositionChanged: (position, hasGesture) {
                    if (!mounted) return;
                    _notifyMapViewportChanged();
                    if (!hasGesture) return;
                    if (_showRouteFocusButton && !_followRouteViewport) {
                      return;
                    }

                    _setStateSafe(() {
                      _followRouteViewport = false;
                      _showRouteFocusButton = true;
                    });
                  },
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                  ),
                ),
                children: [
                  // Tiles de Mapbox con estilo según el tema
                  TileLayer(
                    urlTemplate: MapboxService.getTileUrl(isDarkMode: isDark),
                    userAgentPackageName:
                        FlutterMapTileProviderService.userAgentPackageName,
                    tileProvider: FlutterMapTileProviderService.provider,
                    errorTileCallback: (tile, error, stackTrace) =>
                        onTileError(error, stackTrace),
                  ),

                  // Sombra de la ruta (efecto de profundidad)
                  if (_animatedRoutePoints.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _animatedRoutePoints,
                          strokeWidth: _routeShadowStrokeWidth,
                          color: Colors.black.withValues(alpha: 0.3),
                          borderStrokeWidth: 0,
                        ),
                      ],
                    ),

                  // Línea de ruta principal con tema azul
                  if (_animatedRoutePoints.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: _animatedRoutePoints,
                          strokeWidth: _routeLineStrokeWidth,
                          color: routeColor,
                          borderStrokeWidth: 0,
                          gradientColors: routeGradientColors,
                        ),
                      ],
                    ),

                  // Marcadores de origen, destino y paradas
                  MarkerLayer(
                    markers: [
                      // Origen
                      Marker(
                        point: _previewOriginPoint,
                        width: 80,
                        height: 80,
                        child: AnimatedBuilder(
                          animation: _markerScaleAnimation,
                          builder: (context, child) {
                            return Transform.scale(
                              scale: _markerScaleAnimation.value,
                              child: child,
                            );
                          },
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Pulso animado de fondo
                              AnimatedBuilder(
                                animation: _pulseAnimation,
                                builder: (context, child) {
                                  return Container(
                                    width: 60 * _pulseAnimation.value,
                                    height: 60 * _pulseAnimation.value,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppColors.primaryLight.withValues(
                                        alpha: 0.3 / _pulseAnimation.value,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              // Círculo exterior
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.primary,
                                    width: 3,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.primary.withValues(
                                        alpha: 0.4,
                                      ),
                                      blurRadius: 12,
                                      spreadRadius: 2,
                                    ),
                                  ],
                                ),
                              ),
                              // Punto interior
                              Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      // Paradas intermedias
                      ...widget.stops.asMap().entries.map((entry) {
                        final index = entry.key;
                        final stop = entry.value;
                        return Marker(
                          point: stop.toLatLng(),
                          width: 50,
                          height: 50,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Sombra suave
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.3,
                                      ),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                              ),
                              // Círculo principal naranja
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: Colors.orangeAccent,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2,
                                  ),
                                ),
                                child: Center(
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                      // Destino con pin moderno
                      Marker(
                        point: _previewDestinationPoint,
                        width: 50,
                        height: 70,
                        alignment: Alignment.topCenter,
                        child: AnimatedBuilder(
                          animation: _markerBounceAnimation,
                          builder: (context, child) {
                            return Transform.translate(
                              offset: Offset(
                                0,
                                -15 * (1 - _markerBounceAnimation.value),
                              ),
                              child: Transform.scale(
                                scale:
                                    0.3 + (_markerBounceAnimation.value * 0.7),
                                child: child,
                              ),
                            );
                          },
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Pin de destino
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  // Sombra del pin
                                  Container(
                                    width: 50,
                                    height: 50,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.4,
                                          ),
                                          blurRadius: 15,
                                          spreadRadius: 3,
                                          offset: const Offset(0, 5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  // Círculo exterior
                                  Container(
                                    width: 50,
                                    height: 50,
                                    decoration: const BoxDecoration(
                                      color: AppColors.primaryDark,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  // Círculo azul claro interior
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: AppColors.primaryDark,
                                        width: 3,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.location_on,
                                      color: AppColors.primaryDark,
                                      size: 24,
                                    ),
                                  ),
                                ],
                              ),
                              // Sombra proyectada en el suelo
                              Container(
                                margin: const EdgeInsets.only(top: 4),
                                width: 30,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.3),
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              // Los badges se renderizan como overlay de pantalla para poder
              // clampearlos siempre dentro del viewport visible del mapa.
              _buildMapBadgeOverlays(showTripTimeBadges),
            ],
          ),
    );
  }

  Widget _buildErrorOverlay(bool isDark) {
    return Container(
      color: Colors.black.withValues(alpha: 0.5),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) {
              return Transform.scale(
                scale: 0.8 + (0.2 * value),
                child: Opacity(opacity: value, child: child),
              );
            },
            child: Container(
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.black.withValues(alpha: 0.85)
                    : Colors.white.withValues(alpha: 0.95),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: Colors.red.withValues(alpha: 0.3),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.red.withValues(alpha: 0.15),
                    blurRadius: 30,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.error_outline_rounded,
                      color: Colors.red,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Error al calcular ruta',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : AppColors.lightTextPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage ?? 'Ocurrió un error inesperado',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isDark
                          ? Colors.white60
                          : AppColors.lightTextSecondary,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.withValues(alpha: 0.15),
                        foregroundColor: Colors.red,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: Colors.red.withValues(alpha: 0.3),
                          ),
                        ),
                      ),
                      child: const Text(
                        'Volver',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmTrip() async {
    if (_quote == null) return;

    // Obtener empresa seleccionada para el vehículo actual
    final empresaId = _selectedVehicleType != null
        ? _selectedCompanyPerVehicle[_selectedVehicleType!]
        : null;

    final vehicleType = _selectedVehicleType ?? '';
    final companies =
        _companiesPerVehicle[vehicleType] ?? const <CompanyVehicleOption>[];
    final selectedCompany = (empresaId != null && companies.isNotEmpty)
        ? companies.firstWhere(
            (c) => c.id == empresaId,
            orElse: () => companies.first,
          )
        : null;

    final companyCandidates = companies
        .map(
          (company) => {
            'id': company.id,
            'nombre': company.nombre,
            'logo_url': company.logoUrl,
            'distancia_conductor_km': company.distanciaConductorKm,
            'conductores': company.conductores,
          },
        )
        .toList();

    // Navegar a pantalla de selección de punto de encuentro con el vehículo seleccionado
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            PickupSelectionScreen(
              origin: widget.origin,
              destination: widget.destination,
              stops: widget.stops,
              vehicleType: vehicleType,
              quote: _quote!,
              empresaId: empresaId,
              selectedCompanyName: selectedCompany?.nombre,
              selectedCompanyLogoUrl: selectedCompany?.logoUrl,
              companyCandidates: companyCandidates,
            ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = Offset(1.0, 0.0);
          const end = Offset.zero;
          const curve = Curves.easeOutCubic;
          var tween = Tween(
            begin: begin,
            end: end,
          ).chain(CurveTween(curve: curve));
          var offsetAnimation = animation.drive(tween);
          return SlideTransition(position: offsetAnimation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 400),
      ),
    );
  }

  void _handleSheetSizeChange() {
    if (!mounted || !_draggableController.isAttached) return;

    try {
      final currentSize = _draggableController.size;
      final sizeChanged = (currentSize - _currentSheetSize).abs() >= 0.0015;

      if (currentSize <= _mapRevealActivationThreshold) {
        _scheduleMapActivation(immediate: true);
      }

      if (!sizeChanged) {
        return;
      }

      _currentSheetSize = currentSize;
      _sheetSizeListenable.value = currentSize;
      _notifyMapViewportChanged();

      final settledSheetSize = _resolvedSettledSheetSnapSize(currentSize);
      final needsViewportRecovery =
          !_followRouteViewport || _showRouteFocusButton;

      if (settledSheetSize == null) {
        return;
      }

      final snapChanged =
          _lastAppliedSheetSnapSize == null ||
          (settledSheetSize - _lastAppliedSheetSnapSize!).abs() >= 0.001;

      if (!snapChanged && !needsViewportRecovery) {
        return;
      }

      _lastAppliedSheetSnapSize = settledSheetSize;

      if (needsViewportRecovery) {
        _setStateSafe(() {
          _followRouteViewport = true;
          _showRouteFocusButton = false;
        });
      }

      _sheetViewportDebounceTimer?.cancel();
      _sheetViewportDebounceTimer = Timer(const Duration(milliseconds: 18), () {
        if (!mounted) return;
        unawaited(_fitMapToRouteAnimated(force: true));
      });
    } catch (e) {
      // Ignorar errores si el controlador aun no esta listo.
      debugPrint('Sheet size change error: $e');
    }
  }

  double? _resolvedSettledSheetSnapSize(double currentSize) {
    final nearestSnap = TripVehicleBottomSheet.nearestSheetAnchor(currentSize);
    return (currentSize - nearestSnap).abs() <= 0.012 ? nearestSnap : null;
  }

  void _setStateSafe(VoidCallback fn) {
    if (!mounted) return;
    setState(fn);
  }

  String _hashRouteGeometry(List<LatLng> points) {
    if (points.isEmpty) return 'empty';
    final first = points.first;
    final last = points.last;
    return '${points.length}|${first.latitude.toStringAsFixed(5)},${first.longitude.toStringAsFixed(5)}|${last.latitude.toStringAsFixed(5)},${last.longitude.toStringAsFixed(5)}';
  }
}

class _RouteLoader extends StatefulWidget {
  final bool isDark;
  const _RouteLoader({required this.isDark});

  @override
  State<_RouteLoader> createState() => _RouteLoaderState();
}

class _RouteLoaderState extends State<_RouteLoader>
    with TickerProviderStateMixin {
  late AnimationController _rippleController;
  late AnimationController _carController;

  @override
  void initState() {
    super.initState();
    _rippleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat();

    _carController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _rippleController.dispose();
    _carController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = AppColors.primary;
    final backgroundColor = widget.isDark
        ? const Color(0xFF1E1E1E)
        : Colors.white;
    final textColor = widget.isDark ? Colors.white : AppColors.lightTextPrimary;
    final subtextColor = widget.isDark
        ? Colors.white.withValues(alpha: 0.6)
        : AppColors.lightTextSecondary;

    return Container(
      color: Colors.black.withValues(alpha: 0.4),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Center(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 32),
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
            decoration: BoxDecoration(
              color: backgroundColor.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(32),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 30,
                  spreadRadius: 5,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: primaryColor.withValues(alpha: 0.1),
                  blurRadius: 20,
                  spreadRadius: 0,
                  offset: const Offset(0, 0),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Área animada del icono
                SizedBox(
                  width: 120,
                  height: 120,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Ondas
                      AnimatedBuilder(
                        animation: _rippleController,
                        builder: (context, child) {
                          return CustomPaint(
                            painter: _RipplePainter(
                              animationValue: _rippleController.value,
                              color: primaryColor,
                            ),
                            size: const Size(120, 120),
                          );
                        },
                      ),

                      // Icono de carro con efecto flotante/rebote.
                      AnimatedBuilder(
                        animation: _carController,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(0, -4 * _carController.value),
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: primaryColor,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: primaryColor.withValues(alpha: 0.4),
                                    blurRadius: 15,
                                    spreadRadius: 2,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.directions_car_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                // Titulos
                Text(
                  'Preparando viaje...',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Buscando las mejores opciones',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: subtextColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                // Opcional: barra o puntos de carga (se mantiene limpio por ahora).
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  final double animationValue;
  final Color color;

  _RipplePainter({required this.animationValue, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = size.width / 2;

    // Dibujar 3 ondas
    for (int i = 0; i < 3; i++) {
      final delay = i * 0.35;
      double value = (animationValue - delay) % 1.0;
      if (value < 0) value += 1.0;

      final radius = maxRadius * value;
      final opacity = (1.0 - value).clamp(0.0, 1.0);

      final paint = Paint()
        ..color = color.withValues(alpha: opacity * 0.3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2; // Líneas delgadas y limpias

      canvas.drawCircle(center, radius, paint);

      // Relleno
      final fillPaint = Paint()
        ..color = color.withValues(alpha: opacity * 0.05)
        ..style = PaintingStyle.fill;

      canvas.drawCircle(center, radius, fillPaint);
    }
  }

  @override
  bool shouldRepaint(_RipplePainter oldDelegate) {
    return oldDelegate.animationValue != animationValue ||
        oldDelegate.color != color;
  }
}
