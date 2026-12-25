import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart';

import '../../../../global/services/mapbox_service.dart';
import '../../../../global/services/pending_search_recovery_service.dart';
import '../../../../global/services/route_preview_cache.dart';
import '../../../../global/widgets/map_retry_wrapper.dart';
import '../../../../routes/route_names.dart';
import '../../../../theme/app_colors.dart';
import '../widgets/pickup/pickup_walking_guide.dart';
import 'searching_driver/searching_driver_controller.dart';
import 'searching_driver/searching_driver_state.dart';
import 'searching_driver/widgets/dynamic_status_header.dart';
import 'searching_driver/widgets/search_flow_sheet.dart';
import 'searching_driver/widgets/matching_activity_indicator.dart';

class SearchingDriverScreen extends StatefulWidget {
  final dynamic solicitudId;
  final int clienteId;
  final double latitudOrigen;
  final double longitudOrigen;
  final String direccionOrigen;
  final double latitudDestino;
  final double longitudDestino;
  final String direccionDestino;
  final String tipoVehiculo;
  final int? initialEmpresaId;
  final String? initialCompanyName;
  final String? initialCompanyLogoUrl;
  final List<Map<String, dynamic>> companyCandidates;
  final SearchFlowState initialFlowState;
  final String? estimatedPriceLabel;
  final String paymentLabel;

  const SearchingDriverScreen({
    super.key,
    required this.solicitudId,
    required this.clienteId,
    required this.latitudOrigen,
    required this.longitudOrigen,
    required this.direccionOrigen,
    required this.latitudDestino,
    required this.longitudDestino,
    required this.direccionDestino,
    required this.tipoVehiculo,
    this.initialEmpresaId,
    this.initialCompanyName,
    this.initialCompanyLogoUrl,
    this.companyCandidates = const [],
    this.initialFlowState = SearchFlowState.searchingDriver,
    this.estimatedPriceLabel,
    this.paymentLabel = 'Efectivo',
  });

  int get solicitudIdAsInt {
    if (solicitudId is int) return solicitudId;
    if (solicitudId is String) return int.tryParse(solicitudId) ?? 0;
    return 0;
  }

  @override
  State<SearchingDriverScreen> createState() => _SearchingDriverScreenState();
}

class _SearchingDriverScreenState extends State<SearchingDriverScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  final MapController _mapController = MapController();
  late final AnimationController _cameraAnimation;
  MapCamera? _cameraStart;
  MapCamera? _cameraTarget;
  StreamSubscription<geo.Position>? _searchPositionSubscription;
  LatLng? _searchClientLocation;
  double? _searchClientAccuracy;
  LatLng? _lastSearchCenter;
  double? _lastSearchRadius;
  bool _startingSearchLocation = false;
  int _locationGeneration = 0;
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  late final SearchingDriverController _controller;
  StreamSubscription<SearchingDriverEvent>? _eventSubscription;
  MapboxRoute? _plannedRoute;
  String _lastRouteGeometrySignature = '';
  String _lastViewportRouteSignature = '';
  bool _isLoadingPlannedRoute = false;

  bool _cancelDialogOpen = false;
  SearchingDriverEvent? _pendingDialogEvent;

  bool _didSyncInitialViewport = false;
  SearchFlowState? _lastFlowState;
  String _lastFocusedDriverName = '';

  LatLng get _origin => LatLng(widget.latitudOrigen, widget.longitudOrigen);
  LatLng get _destination =>
      LatLng(widget.latitudDestino, widget.longitudDestino);
  List<LatLng> get _routeWaypoints => <LatLng>[_origin, _destination];

  @override
  void initState() {
    super.initState();
    _cameraAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..addListener(_animateSearchCamera);
    WidgetsBinding.instance.addObserver(this);

    final cachedRoute = RoutePreviewCache.instance.getCachedRoute(
      waypoints: _routeWaypoints,
    );
    if (cachedRoute != null) {
      _plannedRoute = cachedRoute.route;
      _lastRouteGeometrySignature = _hashRouteGeometry(
        cachedRoute.route.geometry,
      );
    }

    _controller = SearchingDriverController(
      solicitudId: widget.solicitudIdAsInt,
      clienteId: widget.clienteId,
      tipoVehiculo: widget.tipoVehiculo,
      companyCandidates: widget.companyCandidates,
      initialEmpresaId: widget.initialEmpresaId,
      initialCompanyName: widget.initialCompanyName,
      initialCompanyLogoUrl: widget.initialCompanyLogoUrl,
      initialFlowState: widget.initialFlowState,
    );

    _eventSubscription = _controller.events.listen(_handleControllerEvent);
    _controller.start();

    if (_plannedRoute == null || _plannedRoute!.geometry.length < 2) {
      unawaited(_ensurePlannedRouteLoaded());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver, consultar la solicitud vigente sin cancelar al abrir otra app.
    if (state == AppLifecycleState.resumed) {
      _controller.start();
      if (_lastFlowState == SearchFlowState.searchingDriver) {
        unawaited(_startSearchLocation());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _eventSubscription?.cancel();
    _stopSearchLocation();
    _cameraAnimation.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleControllerEvent(SearchingDriverEvent event) {
    if (!mounted) return;
    if (event.type == 'navigate' || event.type == 'go_home' ||
        event.type == 'cancelled_by_system') {
      unawaited(PendingSearchRecoveryService.clear(widget.solicitudIdAsInt));
    }

    // La navegación recibida durante la confirmación conserva prioridad.
    if (_cancelDialogOpen && event.type != 'error') {
      if (_pendingDialogEvent == null) {
        _pendingDialogEvent = event;
        Navigator.of(context, rootNavigator: true).pop();
      }
      return;
    }

    switch (event.type) {
      case 'navigate':
        final decision = event.navigationDecision;
        if (decision == null) return;

        final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
        if (!isCurrentRoute) return;

        if (decision.routeName == RouteNames.userTripAccepted &&
            !MediaQuery.disableAnimationsOf(context)) {
          unawaited(Future<void>.delayed(const Duration(milliseconds: 650), () {
            if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
            Navigator.pushReplacementNamed(context, decision.routeName, arguments: decision.arguments);
          }));
        } else {
          Navigator.pushReplacementNamed(context, decision.routeName, arguments: decision.arguments);
        }
        break;

      case 'cancelled_by_system':
        _showCancelledDialog();
        break;

      case 'search_timed_out':
        _showSearchTimedOutDialog(
          (event.message ?? 'No encontramos conductor disponible').trim(),
        );
        break;

      case 'go_home':
        Navigator.of(
          context,
        ).pushNamedAndRemoveUntil(RouteNames.home, (route) => false);
        break;

      case 'error':
        final message = (event.message ?? '').trim();
        if (message.isEmpty) return;
        GlobalOverlayMessage.showSnackBar(SnackBar(content: Text(message)));
        break;
    }
  }

  void _showCancelledDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_rounded, color: AppColors.warning),
              SizedBox(width: 10),
              Expanded(child: Text('Busqueda finalizada')),
            ],
          ),
          content: const Text(
            'Tu solicitud ya no esta activa. Puedes volver al inicio e intentarlo de nuevo.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(
                  context,
                ).pushNamedAndRemoveUntil(RouteNames.home, (route) => false);
              },
              child: const Text('Volver al inicio'),
            ),
          ],
        );
      },
    );
  }

  void _showSearchTimedOutDialog(String message) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: const Row(
            children: [
              Icon(Icons.search_off_rounded, color: AppColors.warning),
              SizedBox(width: 10),
              Expanded(child: Text('No encontramos conductor disponible')),
            ],
          ),
          content: Text(
            '$message. Cancelamos la busqueda automaticamente para que puedas intentarlo de nuevo.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(
                  context,
                ).pushNamedAndRemoveUntil(RouteNames.home, (route) => false);
              },
              child: const Text('Volver al inicio'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showCancelDialog() async {
    if (_cancelDialogOpen || _controller.state.isCancelling) return;
    final closeOnly = _controller.state.noDriverTerminal;
    _cancelDialogOpen = true;
    bool? shouldCancel;
    try {
      shouldCancel = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          constraints: const BoxConstraints(minWidth: 280, maxWidth: 400),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          icon: Icon(
            closeOnly ? Icons.home_rounded : Icons.warning_amber_rounded,
            color: AppColors.error,
            size: 32,
          ),
          title: Text(closeOnly ? 'Cerrar búsqueda' : '¿Cancelar el viaje?'),
          content: Text(
            closeOnly
                ? 'No hay conductores disponibles en este momento. Puedes volver al inicio.'
                : 'Si sales de esta pantalla, se cancelará la búsqueda de conductor.',
          ),
          actions: [_buildCancelDialogActions(ctx, closeOnly)],
        ),
      );
    } finally {
      _cancelDialogOpen = false;
    }

    if (!mounted) return;
    final pending = _pendingDialogEvent;
    _pendingDialogEvent = null;
    if (pending != null) {
      _handleControllerEvent(pending);
      return;
    }
    if (shouldCancel == true) {
      HapticFeedback.mediumImpact();
      await _controller.cancelSearch();
    }
  }

  Widget _buildCancelDialogActions(BuildContext context, bool closeOnly) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    const padding = EdgeInsets.symmetric(horizontal: 8, vertical: 12);
    final secondary = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: padding,
        shape: shape,
      ),
      onPressed: () => Navigator.pop(context, false),
      child: const Text('Seguir buscando', textAlign: TextAlign.center),
    );
    final primary = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.error,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: padding,
        shape: shape,
      ),
      onPressed: () => Navigator.pop(context, true),
      child: Text(
        closeOnly ? 'Volver al inicio' : 'Cancelar viaje',
        textAlign: TextAlign.center,
      ),
    );

    // Con texto muy ampliado o poco ancho, cada acción ocupa una fila completa.
    final narrow =
        MediaQuery.sizeOf(context).width < 288 ||
        MediaQuery.textScalerOf(context).scale(14) >= 20;
    if (narrow) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [primary, const SizedBox(height: 12), secondary],
      );
    }

    // Las dos acciones comparten ancho y altura aunque una etiqueta use dos líneas.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: primary),
          const SizedBox(width: 12),
          Expanded(child: secondary),
        ],
      ),
    );
  }

  void _handleFareSelected() {
    HapticFeedback.selectionClick();
    _controller.setFlowState(SearchFlowState.searchingDriver);
  }

  Future<void> _ensurePlannedRouteLoaded() async {
    if (_isLoadingPlannedRoute) {
      return;
    }

    _isLoadingPlannedRoute = true;
    try {
      final route = await RoutePreviewCache.instance
          .getOrFetchRoute(waypoints: _routeWaypoints)
          .timeout(const Duration(seconds: 12), onTimeout: () => null);

      if (!mounted || route == null || route.geometry.length < 2) {
        return;
      }

      final nextSignature = _hashRouteGeometry(route.geometry);
      if (nextSignature == _lastRouteGeometrySignature) {
        return;
      }

      setState(() {
        _plannedRoute = route;
        _lastRouteGeometrySignature = nextSignature;
      });
    } catch (_) {
      // Ignorado: si la ruta no carga, evitamos la linea recta para no degradar la UI.
    } finally {
      _isLoadingPlannedRoute = false;
    }
  }

  String _vehicleLabel() {
    final normalized = widget.tipoVehiculo.toLowerCase().trim().replaceAll(
      RegExp(r'[\s_-]+'),
      '',
    );
    switch (normalized) {
      case 'moto':
        return 'Moto';
      case 'mototaxi':
        return 'Mototaxi';
      case 'taxi':
        return 'Taxi';
      case 'carro':
      case 'auto':
      case 'sedan':
        return 'Carro';
      default:
        return widget.tipoVehiculo;
    }
  }

  IconData _vehicleIcon() {
    switch (_vehicleLabel()) {
      case 'Moto':
        return Icons.two_wheeler_rounded;
      case 'Mototaxi':
        return Icons.electric_rickshaw_rounded;
      case 'Taxi':
        return Icons.local_taxi_rounded;
      case 'Carro':
        return Icons.directions_car_rounded;
      default:
        return Icons.directions_rounded;
    }
  }

  String _formatTimer(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final restSeconds = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$restSeconds';
  }

  String _hashRouteGeometry(List<LatLng> points) {
    if (points.isEmpty) return 'empty';
    final first = points.first;
    final last = points.last;
    return '${points.length}|${first.latitude.toStringAsFixed(5)},${first.longitude.toStringAsFixed(5)}|${last.latitude.toStringAsFixed(5)},${last.longitude.toStringAsFixed(5)}';
  }

  List<FlowHeaderMessage> _buildHeaderMessages(SearchingDriverState state) {
    switch (state.flowState) {
      case SearchFlowState.confirmingDestination:
        return const [FlowHeaderMessage(title: 'Confirma tu destino', subtitle: 'Revisa la ruta antes de solicitar conductor')];
      case SearchFlowState.selectingFare:
        return const [FlowHeaderMessage(title: 'Elige tu tarifa', subtitle: 'Compara servicio, pago y tiempo estimado')];
      case SearchFlowState.driverFound:
        return const [FlowHeaderMessage(title: '¡Encontramos tu conductor!', subtitle: 'Tu viaje ha sido asignado')];
      case SearchFlowState.searchingDriver:
        final experience = state.experience;
        if (state.noDriverTerminal) {
          return const [FlowHeaderMessage(title: 'No encontramos conductores por ahora', subtitle: 'La búsqueda ha finalizado')];
        }
        if (state.isReconnecting) {
          return const [FlowHeaderMessage(title: 'Reconectando', subtitle: 'Consultando el estado de tu solicitud')];
        }
        final activeViewers = experience?.activeViewers ?? 0;
        final viewers = experience?.viewersCount ?? 0;
        if (activeViewers > 0) {
          return [FlowHeaderMessage(
            title: activeViewers == 1
                ? 'Un conductor está viendo tu solicitud'
                : '$activeViewers conductores están viendo tu solicitud',
            subtitle: 'Esperando respuesta',
          )];
        }
        if (experience?.phase == 'expanding_search' && viewers > 0) {
          return [FlowHeaderMessage(
            title: 'Buscando en una zona más amplia',
            subtitle: viewers == 1
                ? 'Un conductor ha visto tu solicitud'
                : '$viewers conductores han visto tu solicitud',
          )];
        }
        if (viewers > 0) {
          return [FlowHeaderMessage(
            title: viewers == 1
                ? 'Un conductor ha visto tu solicitud'
                : '$viewers conductores han visto tu solicitud',
            subtitle: experience?.phase == 'offers_dispatched'
                ? 'Esperando una respuesta'
                : 'Seguimos buscando para ti',
          )];
        }
        if ((experience?.offersViewed ?? 0) > 0) {
          return const [FlowHeaderMessage(
            title: 'Tu solicitud ya fue vista',
            subtitle: 'Seguimos buscando para ti',
          )];
        }
        switch (experience?.phase) {
          case 'offers_viewed':
            return const [FlowHeaderMessage(title: 'Tu solicitud ya fue vista', subtitle: 'Esperando una respuesta')];
          case 'offers_dispatched':
            return const [FlowHeaderMessage(title: 'Solicitud enviada', subtitle: 'Esperando respuesta de un conductor')];
          case 'candidates_found':
            return const [FlowHeaderMessage(title: 'Encontramos conductores cerca', subtitle: 'Preparando tu solicitud')];
          case 'expanding_search':
            return const [FlowHeaderMessage(title: 'Buscando en una zona más amplia', subtitle: 'Consultando disponibilidad')];
          case 'limited_availability':
            return const [FlowHeaderMessage(title: 'Disponibilidad limitada', subtitle: 'Seguimos buscando para ti')];
          default:
            return const [FlowHeaderMessage(title: 'Buscando tu conductor', subtitle: 'Consultando disponibilidad cerca de ti')];
        }
    }
  }

  /// La búsqueda comparte el GPS con la guía y mantiene al cliente en el mapa.
  Future<void> _startSearchLocation() async {
    if (_searchPositionSubscription != null || _startingSearchLocation) return;
    _startingSearchLocation = true;
    final generation = ++_locationGeneration;
    try {
      final permission = await geo.Geolocator.checkPermission();
      if (!mounted || generation != _locationGeneration ||
          _lastFlowState != SearchFlowState.searchingDriver ||
          permission == geo.LocationPermission.denied ||
          permission == geo.LocationPermission.deniedForever) {
        return;
      }
      _searchPositionSubscription = geo.Geolocator.getPositionStream(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
          distanceFilter: 20,
        ),
      ).listen((position) {
        if (!mounted || generation != _locationGeneration) return;
        final next = LatLng(position.latitude, position.longitude);
        final previous = _searchClientLocation;
        if (previous != null &&
            const Distance().as(LengthUnit.Meter, previous, next) < 15) {
          return;
        }
        setState(() {
          _searchClientLocation = next;
          _searchClientAccuracy = position.accuracy;
        });
      }, onError: (Object _) {
        // Se conserva el punto de encuentro si el GPS no está disponible.
      });
    } catch (_) {
      // No se solicitan permisos desde la pantalla de búsqueda.
    } finally {
      if (generation == _locationGeneration) _startingSearchLocation = false;
    }
  }

  void _stopSearchLocation() {
    _locationGeneration++;
    _startingSearchLocation = false;
    unawaited(_searchPositionSubscription?.cancel());
    _searchPositionSubscription = null;
  }

  void _animateSearchCamera() {
    final from = _cameraStart;
    final to = _cameraTarget;
    if (from == null || to == null) return;
    final t = Curves.easeInOutCubic.transform(_cameraAnimation.value);
    try {
      _mapController.move(
        LatLng(
          lerpDouble(from.center.latitude, to.center.latitude, t)!,
          lerpDouble(from.center.longitude, to.center.longitude, t)!,
        ),
        lerpDouble(from.zoom, to.zoom, t)!,
      );
    } catch (_) {
      // El mapa puede desmontarse durante la animación.
    }
  }

  /// Ajusta el zoom al radio comunicado por el servidor alrededor del cliente.
  void _focusSearchClient(SearchingDriverState state) {
    if (!mounted || _lastFlowState != SearchFlowState.searchingDriver) return;
    final center = _searchClientLocation ?? _origin;
    final rawRadius = state.experience?.radiusKm;
    final radius = rawRadius != null && rawRadius.isFinite && rawRadius > 0
        ? rawRadius.clamp(0.25, 100.0).toDouble()
        : 1.0;
    try {
      final camera = _mapController.camera;
      const distance = Distance();
      final bounds = LatLngBounds.fromPoints([
        for (final bearing in [0, 90, 180, 270])
          distance.offset(center, radius * 1000, bearing),
      ]);
      final target = CameraFit.bounds(
        bounds: bounds,
        padding: _cameraPaddingForState(state),
        minZoom: 3,
        maxZoom: 16,
      ).fit(camera);
      _cameraAnimation.stop();
      _cameraStart = camera;
      _cameraTarget = target;
      final reduceMotion = MediaQuery.disableAnimationsOf(context) ||
          WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.reduceMotion;
      if (reduceMotion) {
        _cameraAnimation.value = 1;
        _animateSearchCamera();
      } else {
        _cameraAnimation.forward(from: 0);
      }
    } catch (_) {
      // El mapa puede no estar listo durante el primer fotograma.
    }
  }

  void _syncMapViewport(SearchingDriverState state) {
    final flowChanged = _lastFlowState != state.flowState;
    final driverFocusChanged =
        state.flowState == SearchFlowState.driverFound &&
        (state.visibleDriver?.name ?? '') != _lastFocusedDriverName;
    final routeGeometryChanged =
        _lastViewportRouteSignature != _lastRouteGeometrySignature;
    final searching = state.flowState == SearchFlowState.searchingDriver;
    final center = _searchClientLocation ?? _origin;
    final radius = state.experience?.radiusKm;
    final searchAreaChanged = searching &&
        (center != _lastSearchCenter || radius != _lastSearchRadius);

    if (_didSyncInitialViewport && !flowChanged && !driverFocusChanged &&
        !routeGeometryChanged && !searchAreaChanged) {
      return;
    }

    _didSyncInitialViewport = true;
    _lastFlowState = state.flowState;
    _lastFocusedDriverName = state.visibleDriver?.name ?? '';
    _lastViewportRouteSignature = _lastRouteGeometrySignature;
    _lastSearchCenter = searching ? center : null;
    _lastSearchRadius = searching ? radius : null;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _lastFlowState != state.flowState) return;
      if (searching) {
        unawaited(_startSearchLocation());
        _focusSearchClient(state);
      } else {
        _stopSearchLocation();
        _cameraAnimation.stop();
        try {
          _mapController.fitCamera(
            CameraFit.bounds(
              bounds: _boundsForState(state),
              padding: _cameraPaddingForState(state),
            ),
          );
        } catch (_) {
          // El mapa puede no estar listo todavía.
        }
      }

      if (flowChanged) {
        await _snapSheetToCompact();
      }
    });
  }

  Future<void> _snapSheetToCompact() async {
    try {
      if (!_sheetController.isAttached) return;
      await _sheetController.animateTo(
        SearchSheetExtent.compactFor(context),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {
      // Ignorado: el sheet puede no estar listo aún.
    }
  }

  EdgeInsets _cameraPaddingForState(SearchingDriverState state) {
    final sheetSize = _sheetController.isAttached
        ? _sheetController.size
        : SearchSheetExtent.compactFor(context);
    final compactSize = SearchSheetExtent.compactFor(context);
    final normalizedSheet =
        ((sheetSize - compactSize) / (SearchSheetExtent.expanded - compactSize))
            .clamp(0.0, 1.0);
    final bottom = lerpDouble(165, 430, normalizedSheet)!;
    final top = state.flowState == SearchFlowState.driverFound ? 128.0 : 144.0;
    return EdgeInsets.fromLTRB(56, top, 56, bottom);
  }

  LatLngBounds _boundsForState(SearchingDriverState state) {
    final routePoints = _plannedRoute?.geometry ?? const <LatLng>[];
    final points = routePoints.length > 1
        ? List<LatLng>.from(routePoints)
        : <LatLng>[_origin, _destination];
    return LatLngBounds.fromPoints(points);
  }

  LatLng _initialCenter() {
    if (_controller.state.flowState == SearchFlowState.searchingDriver) {
      return _searchClientLocation ?? _origin;
    }
    return LatLng(
      (_origin.latitude + _destination.latitude) / 2,
      (_origin.longitude + _destination.longitude) / 2,
    );
  }

  List<Polyline> _buildPolylines(SearchingDriverState state, double zoom) {
    final searching = state.flowState == SearchFlowState.searchingDriver;
    final routeWidth = searching
        ? (6.0 + (zoom - 10) * 0.5).clamp(6.0, 9.0).toDouble()
        : (2.0 + (zoom - 10) * 0.35).clamp(1.8, 5.0).toDouble();
    final polylines = <Polyline>[];
    final routePoints = _plannedRoute?.geometry ?? const <LatLng>[];

    if (routePoints.length > 1) {
      polylines.add(
        Polyline(
          points: routePoints,
          strokeWidth: routeWidth + (searching ? 3 : 2),
          color: Colors.black.withValues(alpha: 0.20),
          borderStrokeWidth: 0,
        ),
      );
      polylines.add(
        Polyline(
          points: routePoints,
          strokeWidth: routeWidth,
          color: AppColors.primary,
          borderStrokeWidth: 0,
          gradientColors: searching
              ? null
              : const [
                  AppColors.primaryLight,
                  AppColors.primary,
                  AppColors.primaryDark,
                ],
          strokeCap: StrokeCap.round,
          strokeJoin: StrokeJoin.round,
        ),
      );
    }

    return polylines;
  }

  Widget _buildCircleLayer(SearchingDriverState state) {
    final radius = state.experience?.radiusKm;
    return CircleLayer(circles: [
      if (state.flowState == SearchFlowState.searchingDriver && radius != null && radius > 0)
        CircleMarker(
          point: _origin,
          radius: radius * 1000,
          useRadiusInMeter: true,
          color: AppColors.primary.withValues(alpha: 0.025),
          borderColor: AppColors.primary.withValues(alpha: 0.20),
          borderStrokeWidth: 1.5,
        ),
    ]);
  }

  List<Marker> _buildMarkers(SearchingDriverState state) {
    final markers = <Marker>[
      Marker(
        point: _origin,
        width: 80,
        height: 80,
        child: const _OriginMapMarker(),
      ),
      Marker(
        point: _destination,
        width: 50,
        height: 70,
        alignment: Alignment.topCenter,
        child: const _DestinationMapMarker(),
      ),
    ];

    if (state.flowState == SearchFlowState.searchingDriver &&
        _searchClientLocation != null &&
        const Distance().as(LengthUnit.Meter, _origin, _searchClientLocation!) > 20) {
      markers.add(
        Marker(
          point: _searchClientLocation!,
          width: 24,
          height: 24,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
            ),
          ),
        ),
      );
    }
    return markers;
  }

  Widget _buildFlowLeadingIcon(SearchFlowState flowState) {
    switch (flowState) {
      case SearchFlowState.confirmingDestination:
        return const _FlowLeadingIcon(
          icon: Icons.place_rounded,
          color: Color(0xFFFF9B3D),
          backgroundColor: Color(0xFFFFF2E4),
        );
      case SearchFlowState.selectingFare:
        return const _FlowLeadingIcon(
          icon: Icons.sell_rounded,
          color: AppColors.primary,
          backgroundColor: Color(0xFFEAF2FF),
        );
      case SearchFlowState.driverFound:
        return const _FlowLeadingIcon(
          icon: Icons.verified_rounded,
          color: Color(0xFF1FAA6D),
          backgroundColor: Color(0xFFEAF9F1),
        );
      case SearchFlowState.searchingDriver:
        return const _FlowLeadingIcon(
          icon: Icons.route_rounded,
          color: AppColors.primary,
          backgroundColor: Color(0xFFEAF2FF),
        );
    }
  }

  Widget _buildTrailingStatus(SearchingDriverState state) {
    switch (state.flowState) {
      case SearchFlowState.confirmingDestination:
        return const _PulsingPinIcon();
      case SearchFlowState.selectingFare:
        return const _StaticStatusIcon(
          icon: Icons.local_offer_rounded,
          color: AppColors.primary,
        );
      case SearchFlowState.driverFound:
        return _DriverAssignedStatusAvatar(driver: state.visibleDriver);
      case SearchFlowState.searchingDriver:
        return state.noDriverTerminal
            ? const _StaticStatusIcon(icon: Icons.search_off_rounded, color: AppColors.primary)
            : MatchingActivityIndicator(candidates: state.experience?.viewersCount);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_showCancelDialog());
      },
      child: _buildSearchView(context),
    );
  }

  Widget _buildSearchView(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final horizontalPadding = MediaQuery.sizeOf(context).width < 360
            ? 12.0
            : 16.0;
        final state = _controller.state;
        _syncMapViewport(state);

        final overlayStyle = isDark
            ? const SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.light,
                statusBarBrightness: Brightness.dark,
                systemNavigationBarColor: AppColors.darkBackground,
                systemNavigationBarIconBrightness: Brightness.light,
              )
            : const SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.dark,
                statusBarBrightness: Brightness.light,
                systemNavigationBarColor: AppColors.lightBackground,
                systemNavigationBarIconBrightness: Brightness.dark,
              );

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            body: Stack(
              fit: StackFit.expand,
              children: [
                MapRetryWrapper(
                  isDark: isDark,
                  builder:
                      ({
                        required mapKey,
                        required onMapReady,
                        required onTileError,
                      }) {
                        return FlutterMap(
                          key: mapKey,
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: _initialCenter(),
                            initialZoom: 13.2,
                            onMapReady: () {
                              onMapReady();
                              if (state.flowState == SearchFlowState.searchingDriver) {
                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                  if (mounted) _focusSearchClient(state);
                                });
                              }
                            },
                            onPositionChanged: (_, hasGesture) {
                              if (hasGesture) _cameraAnimation.stop();
                            },
                            interactionOptions: const InteractionOptions(
                              flags:
                                  InteractiveFlag.drag |
                                  InteractiveFlag.pinchZoom,
                            ),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: MapboxService.getTileUrl(
                                isDarkMode: isDark,
                              ),
                              userAgentPackageName: 'com.viax.app',
                              errorTileCallback: (tile, error, stackTrace) {
                                onTileError(error, stackTrace);
                              },
                            ),
                            _buildCircleLayer(state),
                            Builder(builder: (context) => PolylineLayer(
                              polylines: _buildPolylines(state, MapCamera.of(context).zoom),
                            )),
                            if (state.flowState == SearchFlowState.searchingDriver ||
                                state.flowState == SearchFlowState.driverFound)
                              PickupWalkingGuide(
                                pickupLocation: _origin,
                                clientLocation: _searchClientLocation,
                                accuracy: _searchClientAccuracy,
                                trackLocation: state.flowState == SearchFlowState.driverFound,
                                isDark: isDark,
                              ),
                            MarkerLayer(markers: _buildMarkers(state)),
                          ],
                        );
                      },
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        12,
                        horizontalPadding,
                        0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          LayoutBuilder(
                            builder: (context, constraints) {
                              final backButton = Material(
                                color: theme.colorScheme.surface,
                                surfaceTintColor: Colors.transparent,
                                elevation: 3,
                                shadowColor: Colors.black.withValues(
                                  alpha: 0.18,
                                ),
                                shape: CircleBorder(
                                  side: BorderSide(
                                    color: theme.colorScheme.onSurface
                                        .withValues(alpha: 0.12),
                                  ),
                                ),
                                child: IconButton(
                                  tooltip: 'Salir de la búsqueda',
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 48,
                                  ),
                                  onPressed: _showCancelDialog,
                                  color: theme.colorScheme.onSurface,
                                  icon: const Icon(
                                    Icons.arrow_back_rounded,
                                    size: 22,
                                  ),
                                ),
                              );
                              final routePill = _RouteOverviewPill(
                                route: _plannedRoute,
                                isLoading: _isLoadingPlannedRoute,
                              );

                              // El ancho de la insignia se adapta al espacio disponible
                              // y su borde queda a una distancia estable de la flecha.
                              const buttonPillGap = 16.0;
                              const backButtonWidth = 48.0;
                              if (constraints.maxWidth < 280) {
                                return Column(
                                  children: [
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: backButton,
                                    ),
                                    const SizedBox(height: buttonPillGap),
                                    routePill,
                                  ],
                                );
                              }
                              final pillWidth = math.min(
                                320.0,
                                constraints.maxWidth -
                                    backButtonWidth -
                                    buttonPillGap,
                              );
                              return Row(
                                children: [
                                  SizedBox(
                                    width: backButtonWidth,
                                    child: backButton,
                                  ),
                                  const SizedBox(width: buttonPillGap),
                                  SizedBox(width: pillWidth, child: routePill),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.end,
                              children: [
                                _HeaderChip(
                                  icon: Icons.schedule_rounded,
                                  label: _formatTimer(
                                    state.totalSecondsElapsed,
                                  ),
                                ),
                                _HeaderChip(
                                  icon: _vehicleIcon(),
                                  label:
                                      '${_vehicleLabel()} · ${state.searchMode == 'azar' ? 'Al azar' : 'Empresa'}',
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                SearchFlowSheet(
                  state: state,
                  sheetController: _sheetController,
                  headerMessages: _buildHeaderMessages(state),
                  leading: _buildFlowLeadingIcon(state.flowState),
                  trailing: _buildTrailingStatus(state),
                  originLabel: widget.direccionOrigen,
                  destinationLabel: widget.direccionDestino,
                  vehicleLabel: _vehicleLabel(),
                  priceLabel: widget.estimatedPriceLabel,
                  paymentLabel: widget.paymentLabel,
                  onCancel: _showCancelDialog,
                  onFareSelected: _handleFareSelected,
                  onReviewServices: () {
                    unawaited(PendingSearchRecoveryService.clear(widget.solicitudIdAsInt));
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context).pushNamedAndRemoveUntil(RouteNames.home, (_) => false);
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RouteOverviewPill extends StatelessWidget {
  final MapboxRoute? route;
  final bool isLoading;

  const _RouteOverviewPill({required this.route, required this.isLoading});

  @override
  Widget build(BuildContext context) {
    if (route == null && !isLoading) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final labelStyle = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 16,
      fontWeight: FontWeight.w700,
      color: colorScheme.primary,
    );

    Widget metric(IconData icon, String label) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: colorScheme.primary),
          const SizedBox(width: 6),
          Flexible(child: Text(label, style: labelStyle)),
        ],
      );
    }

    final child = route == null
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    colorScheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(child: Text('Conectando ruta...', style: labelStyle)),
            ],
          )
        : Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 14,
            runSpacing: 6,
            children: [
              metric(
                Icons.access_time_filled_rounded,
                route!.formattedDuration,
              ),
              metric(
                Icons.directions_car_filled_rounded,
                route!.formattedDistance,
              ),
            ],
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: colorScheme.surface.withValues(alpha: isDark ? 0.90 : 0.92),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: colorScheme.primary.withValues(alpha: 0.16),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.12),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Center(widthFactor: 1, heightFactor: 1, child: child),
        ),
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: isDark ? 0.90 : 0.95),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colorScheme.onSurface.withValues(alpha: isDark ? 0.18 : 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.09),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 15,
            color: colorScheme.onSurface.withValues(alpha: 0.72),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelLarge?.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowLeadingIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color backgroundColor;

  const _FlowLeadingIcon({
    required this.icon,
    required this.color,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon, color: color, size: 22),
    );
  }
}

class _StaticStatusIcon extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _StaticStatusIcon({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: 24),
    );
  }
}

class _PulsingBroadcastIcon extends StatefulWidget {
  const _PulsingBroadcastIcon();

  @override
  State<_PulsingBroadcastIcon> createState() => _PulsingBroadcastIconState();
}

class _PulsingBroadcastIconState extends State<_PulsingBroadcastIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _scale = Tween<double>(
      begin: 0.92,
      end: 1.14,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.wifi_tethering_rounded,
          color: AppColors.primary,
          size: 25,
        ),
      ),
    );
  }
}

class _PulsingPinIcon extends StatefulWidget {
  const _PulsingPinIcon();

  @override
  State<_PulsingPinIcon> createState() => _PulsingPinIconState();
}

class _PulsingPinIconState extends State<_PulsingPinIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat(reverse: true);
    _scale = Tween<double>(
      begin: 0.94,
      end: 1.12,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 48,
        height: 48,
        decoration: const BoxDecoration(
          color: Color(0xFFFFF2E4),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.place_rounded,
          color: Color(0xFFFF9B3D),
          size: 25,
        ),
      ),
    );
  }
}

class _DriverAssignedStatusAvatar extends StatefulWidget {
  final DriverPreview? driver;

  const _DriverAssignedStatusAvatar({required this.driver});

  @override
  State<_DriverAssignedStatusAvatar> createState() =>
      _DriverAssignedStatusAvatarState();
}

class _DriverAssignedStatusAvatarState
    extends State<_DriverAssignedStatusAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat(reverse: true);
    _scale = Tween<double>(
      begin: 0.96,
      end: 1.08,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ScaleTransition(
      scale: _scale,
      child: Container(
        width: 48,
        height: 48,
        padding: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          color: const Color(0xFF1FAA6D).withValues(alpha: 0.18),
          shape: BoxShape.circle,
        ),
        child: CircleAvatar(
          backgroundColor: colorScheme.surface,
          backgroundImage: widget.driver?.photoUrl != null
              ? NetworkImage(widget.driver!.photoUrl!)
              : null,
          child: widget.driver?.photoUrl == null
              ? const Icon(Icons.person_rounded, color: Color(0xFF1FAA6D))
              : null,
        ),
      ),
    );
  }
}

class _OriginMapMarker extends StatefulWidget {
  const _OriginMapMarker();

  @override
  State<_OriginMapMarker> createState() => _OriginMapMarkerState();
}

class _OriginMapMarkerState extends State<_OriginMapMarker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _pulse = Tween<double>(
      begin: 1.0,
      end: 1.18,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _scale = Tween<double>(
      begin: 0.98,
      end: 1.04,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final pulseValue = _pulse.value;
        return Transform.scale(
          scale: _scale.value,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 60 * pulseValue,
                height: 60 * pulseValue,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryLight.withValues(
                    alpha: 0.30 / pulseValue,
                  ),
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.primary, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.38),
                      blurRadius: 12,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
              Container(
                width: 16,
                height: 16,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DestinationMapMarker extends StatelessWidget {
  const _DestinationMapMarker();

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 15,
                    spreadRadius: 3,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
            ),
            Container(
              width: 50,
              height: 50,
              decoration: const BoxDecoration(
                color: AppColors.primaryDark,
                shape: BoxShape.circle,
              ),
            ),
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colorScheme.surface,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.primaryDark, width: 3),
              ),
              child: const Icon(
                Icons.location_on,
                color: AppColors.primaryDark,
                size: 24,
              ),
            ),
          ],
        ),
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
    );
  }
}
