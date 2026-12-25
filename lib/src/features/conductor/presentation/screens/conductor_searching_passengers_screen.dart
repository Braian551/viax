import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../global/services/mapbox_service.dart';
import '../../../../global/services/route_preview_cache.dart';
import '../../../../global/services/sound_service.dart';
import '../../../../theme/app_colors.dart';
import '../../services/trip_request_search_service.dart';
import '../models/trip_request_view.dart';
import '../widgets/conductor_searching_map.dart';
import '../widgets/request_action_panel.dart';
import 'conductor_active_trip_screen.dart';

/// Implementación limpia y modular de la búsqueda de pasajeros.
class ConductorSearchingPassengersScreen extends StatefulWidget {
  const ConductorSearchingPassengersScreen({
    super.key,
    required this.conductorId,
    required this.conductorNombre,
    required this.tipoVehiculo,
    required this.solicitud,
    this.initialDriverLocation,
    this.preloadedRouteFuture,
  });

  final int conductorId;
  final String conductorNombre;
  final String tipoVehiculo;
  final Map<String, dynamic> solicitud;
  final LatLng? initialDriverLocation;
  final Future<MapboxRoute?>? preloadedRouteFuture;

  @override
  State<ConductorSearchingPassengersScreen> createState() =>
      _ConductorSearchingPassengersScreenState();
}

class _ConductorSearchingPassengersScreenState
    extends State<ConductorSearchingPassengersScreen> with WidgetsBindingObserver {
  final MapController _mapController = MapController();
  final GlobalKey _requestPanelKey = GlobalKey();

  LatLng? _currentLocation;
  StreamSubscription<Position>? _positionStream;
  TripRequestView? _selectedRequest;
  MapboxRoute? _routeToClient;
  bool _requestProcessed = false;
  bool _isFetchingRoute = false;
  bool _preloadAttempted = false;
  bool _routeUnavailable = false;
  int _panelRevision = 0;
  Timer? _viewHeartbeat;
  bool _viewDesired = false;
  bool _viewBusy = false;
  bool _viewStarted = false;
  String? _viewOfferId;
  int _viewRequestId = 0;
  int _viewDriverId = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedRequest = TripRequestView.fromMap(widget.solicitud);
    _currentLocation = widget.initialDriverLocation;
    _viewOfferId = widget.solicitud['offer_id']?.toString();
    _viewRequestId = _selectedRequest?.id ?? 0;
    _viewDriverId = widget.conductorId;

    _startLocationTracking();
    _playNotificationSound();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startOfferHeartbeat();
      _fetchRouteToClient();
    });
  }

  // Solo una tarjeta visible en primer plano renueva la señal al servidor.
  void _startOfferHeartbeat() {
    if (!mounted) return;
    _viewHeartbeat?.cancel();
    _syncOfferView();
    _viewHeartbeat = Timer.periodic(const Duration(seconds: 5), (_) => _syncOfferView());
  }

  void _syncOfferView() {
    if (!mounted || _viewOfferId == null || _viewRequestId <= 0) return;
    _viewDesired = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true;
    if (!_viewDesired) {
      unawaited(_closeOfferView());
      return;
    }
    if (_viewBusy) return;
    _viewBusy = true;
    _viewStarted = true;
    unawaited(() async {
      try {
        await TripRequestSearchService.markOfferViewed(
          conductorId: _viewDriverId, requestId: _viewRequestId, offerId: _viewOfferId!,
        );
      } catch (_) {
        // Una señal fallida se reintenta mientras la tarjeta siga visible.
      } finally {
        _viewBusy = false;
        if (!_viewDesired) unawaited(_closeOfferView());
      }
    }());
  }

  Future<void> _closeOfferView() async {
    _viewDesired = false;
    if (_viewBusy || !_viewStarted || _viewOfferId == null) return;
    _viewBusy = true;
    _viewStarted = false;
    try {
      await TripRequestSearchService.markOfferViewed(
        conductorId: _viewDriverId, requestId: _viewRequestId,
        offerId: _viewOfferId!, close: true,
      );
    } catch (_) {
      // La señal del servidor vence aunque no llegue el cierre.
    } finally {
      _viewBusy = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startOfferHeartbeat());
    } else {
      _viewHeartbeat?.cancel();
      unawaited(_closeOfferView());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _viewHeartbeat?.cancel();
    unawaited(_closeOfferView());
    _positionStream?.cancel();
    SoundService.stopSound();
    super.dispose();
  }

  Future<void> _playNotificationSound() async {
    try {
      await SoundService.playRequestNotification();
    } catch (e) {
      debugPrint('Error reproduciendo sonido: $e');
    }
  }

  Future<void> _startLocationTracking() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showError('Por favor activa el GPS en tu dispositivo');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever ||
          permission == LocationPermission.denied) {
        _showError('Permisos de ubicación denegados. Habilítalos en configuración.');
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 30),
      );

      if (!mounted) return;
      _setCurrentLocation(position.latitude, position.longitude);

      _positionStream = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).listen((position) {
        if (!mounted) return;
        _setCurrentLocation(position.latitude, position.longitude);
        TripRequestSearchService.updateLocation(
          conductorId: widget.conductorId,
          latitude: position.latitude,
          longitude: position.longitude,
          heading: position.heading,
          timestampMsUtc: DateTime.now().toUtc().millisecondsSinceEpoch,
        );
      });
    } catch (e) {
      _showError('No se pudo obtener tu ubicación. Revisa el GPS.');
    }
  }

  void _setCurrentLocation(double lat, double lng) {
    if (!mounted) return;
    setState(() {
      _currentLocation = LatLng(lat, lng);
    });
    // La cámara se ajusta al recorrido cuando la ruta está disponible.
    _fetchRouteToClient();
  }

  Future<void> _fetchRouteToClient() async {
    if (_isFetchingRoute ||
        _routeToClient != null ||
        _routeUnavailable ||
        _selectedRequest == null) {
      return;
    }
    final preload = !_preloadAttempted ? widget.preloadedRouteFuture : null;
    if (preload == null && _currentLocation == null) return;

    _isFetchingRoute = true;
    try {
      // Espera la ruta precargada antes de solicitar otra al servicio.
      if (preload != null) {
        _preloadAttempted = true;
        MapboxRoute? cachedRoute;
        try {
          cachedRoute = await preload;
        } catch (_) {
          // Si falla la precarga se intenta la consulta de respaldo.
        }
        if (!mounted || _selectedRequest == null) return;
        if (cachedRoute != null && cachedRoute.geometry.length > 1) {
          setState(() => _routeToClient = cachedRoute);
          return;
        }
      }
      if (_currentLocation == null || _selectedRequest == null) return;
      // Comparte la consulta de ruta y usa el respaldo disponible si falla la precarga.
      final route = await RoutePreviewCache.instance.getOrFetchRoute(
        waypoints: [_currentLocation!, _selectedRequest!.origen],
      );
      if (!mounted || _selectedRequest == null) return;
      setState(() {
        _routeToClient = route != null && route.geometry.length > 1 ? route : null;
        _routeUnavailable = _routeToClient == null;
      });
    } catch (e) {
      debugPrint('Error obteniendo ruta al cliente: $e');
      if (mounted && _selectedRequest != null) {
        setState(() => _routeUnavailable = true);
      }
    } finally {
      _isFetchingRoute = false;
    }
  }

  void _retryRoute() {
    if (_isFetchingRoute) return;
    setState(() => _routeUnavailable = false);
    _fetchRouteToClient();
  }

  void _onPanelLayoutChanged() {
    if (mounted) setState(() => _panelRevision++);
  }

  double _mapPanelHeight() {
    final renderObject = _requestPanelKey.currentContext?.findRenderObject();
    return renderObject is RenderBox && renderObject.hasSize
        ? renderObject.size.height
        : 0;
  }

  void _showError(String message) {
    if (!mounted) return;
    GlobalOverlayMessage.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _acceptRequest() async {
    if (_selectedRequest == null || _requestProcessed) return;
    _requestProcessed = true;
    SoundService.stopSound();

    final solicitudData = _selectedRequest!;
    setState(() {
      _selectedRequest = null;
      _routeToClient = null;
    });

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      ),
    );

    final result = await TripRequestSearchService.acceptRequest(
      solicitudId: solicitudData.id,
      conductorId: widget.conductorId,
    );

    if (!mounted) return;
    Navigator.pop(context);

    if (result['success'] == true) {
      TripRequestSearchService.markRequestAsProcessed(solicitudData.id);

      final viajeId = int.tryParse(result['viaje_id']?.toString() ?? '0');

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (context) => ConductorActiveTripScreen(
            conductorId: widget.conductorId,
            solicitudId: solicitudData.id,
            viajeId: (viajeId != null && viajeId > 0) ? viajeId : null,
            clienteId: solicitudData.clienteId,
            origenLat: solicitudData.latitudOrigen,
            origenLng: solicitudData.longitudOrigen,
            destinoLat: solicitudData.latitudDestino,
            destinoLng: solicitudData.longitudDestino,
            direccionOrigen: solicitudData.direccionOrigen,
            direccionDestino: solicitudData.direccionDestino,
            clienteNombre: solicitudData.clienteNombre,
            clienteFoto: solicitudData.clienteFoto,
            clienteCalificacion: solicitudData.clienteCalificacion,
            estimatedFare: solicitudData.precioEstimado,
          ),
        ),
        (route) => false,
      );
    } else {
      TripRequestSearchService.markRequestAsProcessed(solicitudData.id);
      _showError(result['message'] ?? 'Solicitud ya no disponible');
      await Future.delayed(const Duration(milliseconds: 1500));
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _rejectRequest() async {
    if (_selectedRequest == null || _requestProcessed) return;
    _requestProcessed = true;
    SoundService.stopSound();

    final solicitudData = _selectedRequest!;
    setState(() {
      _selectedRequest = null;
      _routeToClient = null;
    });

    TripRequestSearchService.markRequestAsProcessed(solicitudData.id);

    await TripRequestSearchService.rejectRequest(
      solicitudId: solicitudData.id,
      conductorId: widget.conductorId,
      motivo: 'Conductor rechazó',
    );

    if (!mounted) return;
    Navigator.pop(context);
  }

  PreferredSizeWidget _buildAppBar(bool isDark) {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      ),
      leading: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkCard : Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(50),
              onTap: _rejectRequest,
              child: Icon(
                Icons.close_rounded,
                color: isDark ? Colors.white : Colors.grey[800],
              ),
            ),
          ),
        ),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkCard : Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Image.asset('assets/images/logo.png', width: 24, height: 24),
          ),
          const SizedBox(width: 12),
          Text(
            'Buscando pasajeros',
            style: TextStyle(
              color: isDark ? Colors.white : Colors.black87,
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final showRouteStatus = _selectedRequest != null &&
        _currentLocation != null &&
        _routeToClient == null;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.lightBackground,
      extendBodyBehindAppBar: true,
      appBar: _buildAppBar(isDark),
      body: Stack(
        children: [
          ConductorSearchingMap(
            mapController: _mapController,
            currentLocation: _currentLocation,
            request: _selectedRequest,
            routeToClient: _routeToClient,
            isDark: isDark,
            bottomInset: _mapPanelHeight,
            topInset: MediaQuery.paddingOf(context).top +
                kToolbarHeight + (showRouteStatus ? 64 : 16),
            panelRevision: _panelRevision,
            routeUnavailable: _routeUnavailable,
          ),
          if (showRouteStatus)
            Positioned(
              top: MediaQuery.paddingOf(context).top + kToolbarHeight + 6,
              left: 16,
              right: 16,
              child: Material(
                color: isDark ? AppColors.darkCard : Colors.white,
                borderRadius: BorderRadius.circular(12),
                elevation: 2,
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _routeUnavailable
                            ? 'Ruta no disponible · Línea recta'
                            : 'Calculando ruta · Línea recta',
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 12),
                      ),
                    ),
                    if (_routeUnavailable)
                      TextButton(onPressed: _retryRoute, child: const Text('Reintentar')),
                  ],
                ),
              ),
            ),
          if (_selectedRequest != null)
            RequestActionPanel(
              key: _requestPanelKey,
              onLayoutChanged: _onPanelLayoutChanged,
              request: _selectedRequest!,
              routeToClient: _routeToClient,
              currentLocation: _currentLocation,
              onAccept: _acceptRequest,
              onReject: _rejectRequest,
              onTimeout: _rejectRequest,
              isDark: isDark,
            ),
        ],
      ),
    );
  }
}
