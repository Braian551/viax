import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' as Math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:viax/src/routes/route_names.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../global/services/mapbox_service.dart';
import '../../../../global/services/sound_service.dart';
import '../../../../global/services/rating_service.dart';
import '../../../../global/services/chat_service.dart';
import '../../../../global/services/local_notification_service.dart';
import '../../../../global/services/active_trip_navigation_service.dart';
import '../../../../global/widgets/map_retry_wrapper.dart';
import '../../../../global/widgets/chat/chat_widgets.dart';
import '../../../../global/widgets/trip_completion/trip_completion_widgets.dart';
import '../../../../theme/app_colors.dart';
import '../../services/trip_request_service.dart';
import '../../services/client_tracking_service.dart';
import '../../services/driver_marker_controller.dart';
import 'package:viax/src/global/services/trip_persistence_service.dart';
import 'package:viax/src/features/location_sharing/services/location_sharing_service.dart';
import '../widgets/user_active_trip/passenger_trip_header.dart';
import '../widgets/user_active_trip/passenger_trip_panel.dart';
import '../widgets/map_markers.dart' show DriverMarker;
import 'package:url_launcher/url_launcher.dart';
import '../widgets/user_active_trip/driver_detail_sheet.dart';
import 'package:viax/src/widgets/help/help_screen.dart';
import '../../../../core/realtime/realtime_service.dart';

/// Pantalla de viaje activo para el usuario/cliente.
///
/// Muestra el progreso del viaje desde que el conductor recoge
/// al cliente hasta llegar al destino. Estilo Uber/DiDi.
class UserActiveTripScreen extends StatefulWidget {
  final int solicitudId;
  final int clienteId;
  final double origenLat;
  final double origenLng;
  final String direccionOrigen;
  final double destinoLat;
  final double destinoLng;
  final String direccionDestino;
  final Map<String, dynamic>? conductorInfo;

  const UserActiveTripScreen({
    super.key,
    required this.solicitudId,
    required this.clienteId,
    required this.origenLat,
    required this.origenLng,
    required this.direccionOrigen,
    required this.destinoLat,
    required this.destinoLng,
    required this.direccionDestino,
    this.conductorInfo,
  });

  @override
  State<UserActiveTripScreen> createState() => _UserActiveTripScreenState();
}

class _UserActiveTripScreenState extends State<UserActiveTripScreen>
    with TickerProviderStateMixin {
  static const int _statusWaitSeconds = 2;
  static const double _headerDistanceRefreshThresholdKm = 0.03;
  static const double _headerProgressRefreshThreshold = 0.005;
  static const double _driverMoveRefreshThresholdKm = 0.02;

  // Controladores
  final MapController _mapController = MapController();
  late AnimationController _conductorMoveController;
  Animation<LatLng>? _conductorMoveAnimation;

  // Servicio de tracking del cliente
  final ClientTripTrackingService _trackingService =
      ClientTripTrackingService();

  // Estado del viaje
  String _tripState = 'en_curso';
  StreamSubscription<List<ChatMessage>>? _messagesSubscription;
  StreamSubscription<int>? _unreadSubscription;
  int _unreadCount = 0;
  Timer? _unreadSyncTimer;
  final Set<int> _notifiedIncomingMessageIds = <int>{};
  bool _chatBootstrapCompleted = false;
  bool _disposed = false;

  LatLng? _conductorLocation;
  final ValueNotifier<LatLng?> _conductorPosition = ValueNotifier<LatLng?>(null);
  LatLng? _targetConductorLocation;
  LatLng? _lastCameraPoint;
  DateTime? _lastCameraFitAt;
  int _deviationSamples = 0;
  double _conductorHeading = 0;
  LatLng? _clientLocation;
  double _clientHeading = 0;
  double _lastClientSpeedMps = 0.0;
  StreamSubscription<CompassEvent>? _compassStream;
  Map<String, dynamic>? _conductor;

  // Ruta y progreso
  List<LatLng> _routePoints = [];
  final ValueNotifier<double> _panelExtent = ValueNotifier<double>(0.42);
  Timer? _panelFitTimer;
  bool _followMap = true;
  bool _routeRequestInFlight = false;
  DateTime? _lastRouteRequestAt;
  LatLng? _lastRawDriverPoint;
  List<double> _routeTailKm = [];
  double _routeGeometryKm = 0;
  double _routeBaseKm = 0;
  double _routeDurationMinutes = 0;
  int _currentRouteSegmentIndex = 0;
  double _distanceKm = 0; // Distancia RESTANTE
  double? _plannedRouteDistanceKm; // Distancia total estimada de la ruta
  double? _distanceTraveled; // Distancia RECORRIDA (real)
  int _etaMinutes = 0;
  double _tripProgress = 0;

  // Datos de tracking en tiempo real (sincronizado con conductor)
  double _precioActual = 0;
  double _precioFijoMostrado = 0;
  double? _precioCongelado;
  double? _precioFinalCanonico;
  int _tiempoTranscurridoSeg = 0;
  int _lastServerTrackingSeconds = 0;
  double _lastServerDistanceKm = 0.0;
  bool _finalMetricsLocked = false;
  Map<String, dynamic>? _desglosePrecioFinal;

  // Tiempos reales
  DateTime? _tripStartTime;
  int _elapsedMinutes = 0;

  // Timers
  Timer? _statusTimer;
  StreamSubscription<geo.Position>? _clientLocationStream;

  // Control de UI
  bool _isLoading = true;
  bool _tripCompleted = false;
  bool _isMapReady = false;
  bool _statusRequestInFlight = false;
  String? _routeLoadError;

  // Estado local para validar coherencia en métricas de tracking.
  double _lastAcceptedTrackingDistanceKm = 0.0;
  DateTime? _lastAcceptedTrackingSampleAt;
  final List<LatLng> _driverSmoothingPoints = <LatLng>[];

  // Compartir ubicación
  LocationShareSession? _shareSession;
  bool _isSharingLocation = false;

  // WebSocket realtime
  RealtimeSubscription? _tripWsSub;
  RealtimeSubscription? _chatWsSub;
  StreamSubscription<RealtimeEvent>? _tripWsStreamSub;
  StreamSubscription<RealtimeEvent>? _chatWsStreamSub;
  bool _wsActive = false;

  @override
  void initState() {
    super.initState();
    ActiveTripNavigationService().enterTripScreen(this);
    _setupAnimations();
    _initializeTrip();
    _startClientTracking();
    _registerActiveTripNavigation();
  }

  /// Registra este viaje en el servicio de navegación global
  void _registerActiveTripNavigation() {
    ActiveTripNavigationService().registerActiveTrip(
      ActiveTripData(
        solicitudId: widget.solicitudId,
        userId: widget.clienteId,
        userRole: 'cliente',
        origenLat: widget.origenLat,
        origenLng: widget.origenLng,
        direccionOrigen: widget.direccionOrigen,
        destinoLat: widget.destinoLat,
        destinoLng: widget.destinoLng,
        direccionDestino: widget.direccionDestino,
        conductorInfo: widget.conductorInfo,
        initialTripStatus: _tripState,
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _tripCompleted = true; // Evitar nuevas consultas de estado
    // Notificar que salimos de la pantalla de viaje
    ActiveTripNavigationService().leaveTripScreen(this);
    SoundService.stopDriverArrivedSound();
    _statusTimer?.cancel();
    _statusTimer = null;
    _panelFitTimer?.cancel();
    _panelExtent.dispose();
    _clientLocationStream?.cancel();
    _clientLocationStream = null;
    // Limpiar suscripciones WebSocket
    _tripWsStreamSub?.cancel();
    _chatWsStreamSub?.cancel();
    _tripWsSub?.cancel();
    _chatWsSub?.cancel();
    _messagesSubscription?.cancel();
    _unreadSubscription?.cancel();
    _unreadSyncTimer?.cancel();
    _compassStream?.cancel();
    _driverSmoothingPoints.clear();
    _conductorMoveController.dispose();
    _conductorPosition.dispose();
    _stopClientTracking();
    // Detener el uso compartido de ubicación si está activo
    final token =
        _shareSession?.token ??
        LocationSharingService.instance.currentSession?.token;
    if (token != null && token.isNotEmpty) {
      unawaited(LocationSharingService.instance.stopSharingByToken(token));
    } else if (_isSharingLocation) {
      LocationSharingService.instance.stopSendingUpdates();
    }
    super.dispose();
  }

  Future<void> _stopLocationSharingSession() async {
    final token =
        _shareSession?.token ??
        LocationSharingService.instance.currentSession?.token;

    if (token != null && token.isNotEmpty) {
      await LocationSharingService.instance.stopSharingByToken(token);
    } else if (_isSharingLocation) {
      await LocationSharingService.instance.stopSharing();
    }

    if (!mounted) {
      _isSharingLocation = false;
      _shareSession = null;
      return;
    }

    setState(() {
      _isSharingLocation = false;
      _shareSession = null;
    });
  }

  /// Inicia la observación del tracking del conductor
  void _startClientTracking() {
    _trackingService.onTrackingUpdate = (data) {
      if (!mounted || _disposed) return;
      if (_finalMetricsLocked) return;

      final backendElapsed = data.backendElapsedSeconds ?? data.tiempoSegundos;

      setState(() {
        // Solo aceptar metricas de tracking si traen avance real.
        if (data.viajeEnCurso) {
          final distanciaActual = _distanceTraveled ?? 0.0;
          final now = DateTime.now();

          final tiempoBase = data.tiempoSegundos > 0
              ? data.tiempoSegundos
              : _tiempoTranscurridoSeg;

          if (data.distanciaKm > 0 && tiempoBase > 0) {
            var distanciaFiltrada = _clampRealtimeDistanceByTimeAndRoute(
              rawDistanceKm: data.distanciaKm,
              elapsedSeconds: tiempoBase,
            );

            final sampleTs = data.ultimaActualizacion ?? now;
            final previousTs = _lastAcceptedTrackingSampleAt;
            final previousDistance = _lastAcceptedTrackingDistanceKm;

            if (previousTs != null && distanciaFiltrada > previousDistance) {
              final dtSeconds = sampleTs.difference(previousTs).inSeconds.abs();
              final safeDt = dtSeconds > 0 ? dtSeconds : 1;
              final maxStepKm = ((safeDt / 3600.0) * 140.0) + 0.05;
              final maxAllowed = previousDistance + maxStepKm;
              if (distanciaFiltrada > maxAllowed) {
                distanciaFiltrada = maxAllowed;
              }
            }

            final nuevaDistancia = distanciaActual > distanciaFiltrada
                ? distanciaActual
                : distanciaFiltrada;

            _distanceTraveled = nuevaDistancia;
            _lastAcceptedTrackingDistanceKm = nuevaDistancia;
            _lastAcceptedTrackingSampleAt = sampleTs;
          }

          if (data.tiempoSegundos > 0) {
            // Nunca permitimos retrocesos visuales en el tiempo.
            _tiempoTranscurridoSeg = Math.max(
              _tiempoTranscurridoSeg,
              data.tiempoSegundos,
            );
            _lastServerTrackingSeconds = Math.max(
              _lastServerTrackingSeconds,
              backendElapsed,
            );
          }

          if (data.distanciaKm > 0 || (_distanceTraveled ?? 0.0) > 0) {
            final anchorDistance = Math.max(
              data.distanciaKm,
              _distanceTraveled ?? 0.0,
            );
            if (anchorDistance >= _lastServerDistanceKm) {
              _lastServerDistanceKm = anchorDistance;
            }
          }

          _elapsedMinutes = _tiempoTranscurridoSeg ~/ 60;
        }

        // Actualizar ubicación del conductor desde tracking
        if (data.latitudConductor != null && data.longitudConductor != null) {
          final targetRaw = LatLng(
            data.latitudConductor!,
            data.longitudConductor!,
          );
          _lastRawDriverPoint = targetRaw;
          final target = _processDriverPointForUi(targetRaw);
          if (data.headingConductor.isFinite && data.headingConductor >= 0) {
            _conductorHeading = DriverMarkerController.smoothBearing(
              current: _conductorHeading,
              target: _normalizeHeading(data.headingConductor),
              maxDelta: 45,
            );
          }
          _animateConductorMarker(target);
        }
      });
    };

    _trackingService.onError = (error) {
      debugPrint('⚠️ [ClientTracking] Error: $error');
    };

    _trackingService.startWatching(solicitudId: widget.solicitudId);

  }

  void _setConductorPosition(LatLng point) {
    _conductorLocation = point;
    _conductorPosition.value = point;
  }

  LatLng _processDriverPointForUi(LatLng rawPoint) {
    _driverSmoothingPoints.add(rawPoint);
    if (_driverSmoothingPoints.length > 5) {
      _driverSmoothingPoints.removeAt(0);
    }

    final smoothed = DriverMarkerController.movingAverage(
      _driverSmoothingPoints,
      windowSize: 5,
    );

    return _snapDriverToRoute(smoothed);
  }

  LatLng _snapDriverToRoute(LatLng point) {
    if (_routePoints.length < 2) {
      return point;
    }

    final snapped = DriverMarkerController.snapToPolylineWithProgress(
      point: point,
      polyline: _routePoints,
      currentSegmentIndex: _currentRouteSegmentIndex,
      lookAheadSegments: 5,
      maxJumpAheadSegments: _routePoints.length,
      forceForwardJumpDistanceMeters: 30,
    );
    _currentRouteSegmentIndex = Math.max(
      _currentRouteSegmentIndex,
      snapped.segmentIndex,
    );
    return snapped.point;
  }

  double _clampRealtimeDistanceByTimeAndRoute({
    required double rawDistanceKm,
    required int elapsedSeconds,
  }) {
    var safe = rawDistanceKm.isFinite ? rawDistanceKm : 0.0;
    if (safe < 0) safe = 0;
    if (elapsedSeconds <= 0) {
      return 0.0;
    }

    // Regla física: velocidad promedio no puede exceder un umbral alto pero plausible.
    final maxByTime = ((elapsedSeconds / 3600.0) * 140.0) + 0.15;
    if (safe > maxByTime) {
      safe = maxByTime;
    }

    // Regla de negocio: durante viaje en curso no debería exceder ampliamente la ruta prevista.
    if (_plannedRouteDistanceKm != null && _plannedRouteDistanceKm! > 0) {
      final maxByRoute = (_plannedRouteDistanceKm! * 1.6) + 1.0;
      if (safe > maxByRoute) {
        safe = maxByRoute;
      }
    }

    return safe;
  }

  /// Detiene la observación del tracking
  void _stopClientTracking() {
    _trackingService.onTrackingUpdate = null;
    _trackingService.onError = null;
    _trackingService.stopWatching();
  }

  void _setupAnimations() {
    _conductorMoveController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );

    _conductorMoveController.addListener(() {
      final animation = _conductorMoveAnimation;
      if (!mounted || animation == null) return;
      _setConductorPosition(animation.value);
    });


  }

  double? _extractUpfrontPrice(Map<String, dynamic> trip) {
    final precioFijo = trip['precio_fijo'];
    if (precioFijo is num && precioFijo > 0) {
      return precioFijo.toDouble();
    }

    final precioEstimado = trip['precio_estimado'];
    if (precioEstimado is num && precioEstimado > 0) {
      return precioEstimado.toDouble();
    }

    return null;
  }

  void _freezeVisiblePrice(Map<String, dynamic> trip) {
    if (_precioCongelado != null && _precioCongelado! > 0) {
      _precioFijoMostrado = _precioCongelado!;
      _precioActual = _precioCongelado!;
      return;
    }

    final upfront = _extractUpfrontPrice(trip);
    if (upfront != null && upfront > 0) {
      _precioCongelado = upfront;
      _precioFijoMostrado = upfront;
      _precioActual = upfront;
    }
  }

  void _animateConductorMarker(LatLng nextPoint) {
    if (!mounted) return;

    final current = _conductorLocation;
    _targetConductorLocation = nextPoint;

    if (current == null) {
      _setConductorPosition(nextPoint);
      _maybeFollowDriver(nextPoint);
      return;
    }

    final distanceMeters = const Distance().as(
      LengthUnit.Meter,
      current,
      nextPoint,
    );

    if (distanceMeters < 1.0 || MediaQuery.disableAnimationsOf(context)) {
      _conductorMoveController.stop();
      _setConductorPosition(nextPoint);
      _maybeFollowDriver(nextPoint);
      return;
    }

    if (distanceMeters >= 2.0) {
      final targetBearing = DriverMarkerController.bearingBetween(
        current,
        nextPoint,
      );
      _conductorHeading = DriverMarkerController.smoothBearing(
        current: _conductorHeading,
        target: targetBearing,
        maxDelta: 45,
      );
    }

    final durationMs =
        (DriverMarkerController.durationSecondsFromDistanceMeters(
                  distanceMeters,
                ) *
                1000)
            .round()
            .clamp(300, 1600);
    _conductorMoveController.duration = Duration(milliseconds: durationMs);
    _conductorMoveController.stop();

    _conductorMoveAnimation =
        LatLngTween(begin: _conductorLocation!, end: nextPoint).animate(
          CurvedAnimation(
            parent: _conductorMoveController,
            curve: Curves.easeOutCubic,
          ),
        );

    _conductorMoveController.forward(from: 0);
    _maybeFollowDriver(nextPoint);
  }

  Future<void> _initializeTrip() async {
    // Cargar info del conductor si no viene
    _conductor = widget.conductorInfo;

    // Iniciar rastreo de ubicación del cliente
    _startLocationTracking();

    // Calcular ruta inicial
    await _loadRoute();

    // Configurar WebSocket si está disponible, luego iniciar polling.
    _setupRealtimeOrPolling();

    // Iniciar polling de chat
    ChatService.startPolling(
      solicitudId: widget.solicitudId,
      usuarioId: widget.clienteId,
    );

    _setupChatListeners();

    if (mounted) {
      setState(() => _isLoading = false);
    }

    // Guardar estado para recuperación
    try {
      await TripPersistenceService().saveActiveTrip(
        tripId: widget.solicitudId,
        role: 'cliente',
        startTime: _tripStartTime ?? DateTime.now(),
        initialDistance: 0.0,
      );
    } catch (e) {
      debugPrint('Error guardando persistencia: $e');
    }
  }

  /// Configura WebSocket como fuente primaria de eventos o cae a polling normal.
  void _setupRealtimeOrPolling() {
    final realtime = RealtimeService.instance;
    if (realtime.isRealtimeEnabled && realtime.isWebSocketConnected) {
      _wsActive = true;
      debugPrint(
        '[ActiveTrip] WS conectado, suscribiendo trip:${widget.solicitudId}',
      );

      // Suscripción a eventos de estado del viaje
      _tripWsSub = RealtimeService.instance.subscribeToTrip(widget.solicitudId);
      if (_tripWsSub != null && _tripWsSub!.isWebSocketBacked) {
        _tripWsStreamSub = _tripWsSub!.stream.listen(
          _onTripRealtimeEvent,
          onError: (_) => _wsActive = false,
          onDone: () => _wsActive = false,
        );
      }

      // Suscripción a eventos de chat
      _chatWsSub = RealtimeService.instance.subscribeToChat(widget.solicitudId);
      if (_chatWsSub != null && _chatWsSub!.isWebSocketBacked) {
        _chatWsStreamSub = _chatWsSub!.stream.listen(
          _onChatRealtimeEvent,
          onError: (_) {},
        );
      }

      // Con WS activo no usamos polling continuo (solo fallback real).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _checkTripStatus();
      });
    } else {
      // Sin WS: polling normal de 5s.
      _startStatusPolling();
    }
  }

  /// Maneja eventos de viaje recibidos vía WebSocket.
  void _onTripRealtimeEvent(RealtimeEvent event) {
    if (_disposed || _tripCompleted) return;
    debugPrint('[ActiveTrip] WS event: ${event.type}');

    switch (event.type) {
      case 'trip.status_changed':
        // Forzar poll inmediato para obtener datos completos del nuevo estado.
        _checkTripStatus();
        break;
      case 'trip.driver_assigned':
      case 'trip.assigned':
        _checkTripStatus();
        break;
      case 'trip.cancelled':
        _checkTripStatus();
        break;
      case 'trip.location_updated':
      case 'trip.tracking':
      case 'trip_update':
        // Tracking ya lo maneja ClientTripTrackingService vía WS directo.
        break;
    }
  }

  /// Maneja eventos de chat recibidos vía WebSocket.
  void _onChatRealtimeEvent(RealtimeEvent event) {
    if (_disposed) return;
    if (event.type == 'chat.new_message' || event.type == 'chat.message') {
      // Forzar sincronización de no leídos inmediata.
      _syncUnreadCountOnce();
    }
  }

  void _startLocationTracking() async {
    try {
      // Verificar permisos
      final serviceEnabled = await geo.Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        debugPrint('Servicio de ubicación desactivado');
        return;
      }

      var permission = await geo.Geolocator.checkPermission();
      if (permission == geo.LocationPermission.denied) {
        permission = await geo.Geolocator.requestPermission();
      }

      if (permission == geo.LocationPermission.deniedForever ||
          permission == geo.LocationPermission.denied) {
        debugPrint('Permisos de ubicación denegados');
        return;
      }

      // Obtener posición actual
      final position = await geo.Geolocator.getCurrentPosition(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.high,
        ),
      );

      if (mounted) {
        setState(() {
          _clientLocation = LatLng(position.latitude, position.longitude);
          _updateHeadingFromGps(position.heading, position.speed);
        });
        _maybeFollowPosition(_clientLocation!);
      }

      if (!mounted) return;
      // La suscripción se libera al salir de la pantalla.
      await _clientLocationStream?.cancel();
      if (!mounted) return;
      _clientLocationStream = geo.Geolocator.getPositionStream(
        locationSettings: const geo.LocationSettings(
          accuracy: geo.LocationAccuracy.bestForNavigation,
          distanceFilter: 10,
        ),
      ).listen((position) {
        if (mounted) {
          setState(() {
            _clientLocation = LatLng(position.latitude, position.longitude);
            _updateHeadingFromGps(position.heading, position.speed);
          });
          _maybeFollowPosition(_clientLocation!);
        }
      }, onError: (Object error) {
        debugPrint('No se pudo actualizar la ubicación del pasajero');
      });

      _startCompassTracking();
    } catch (e) {
      debugPrint('Error obteniendo ubicación: $e');
    }
  }

  void _startCompassTracking() {
    _compassStream?.cancel();
    _compassStream = FlutterCompass.events?.listen((event) {
      if (!mounted || _disposed) return;
      final heading = event.heading;
      if (heading == null || !heading.isFinite) return;

      if (_lastClientSpeedMps < 1.5) {
        setState(() {
          _clientHeading = _smoothHeading(
            _clientHeading,
            _normalizeHeading(heading),
          );
        });
      }
    });
  }

  void _updateHeadingFromGps(double heading, double speed) {
    _lastClientSpeedMps = speed;
    if (heading.isFinite && heading >= 0) {
      _clientHeading = _smoothHeading(
        _clientHeading,
        _normalizeHeading(heading),
      );
    }
  }

  double _normalizeHeading(double heading) {
    final normalized = heading % 360;
    return normalized < 0 ? normalized + 360 : normalized;
  }

  double _smoothHeading(double current, double target, {double factor = 0.25}) {
    final delta = (((target - current + 540) % 360) - 180);
    return _normalizeHeading(current + delta * factor);
  }

  void _startStatusPolling() {
    _statusTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _checkTripStatus();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _checkTripStatus();
    });
  }

  void _setupChatListeners() {
    // Escuchar mensajes nuevos
    _messagesSubscription = ChatService.messagesStream.listen((messages) {
      if (_disposed || messages.isEmpty) return;

      if (!_chatBootstrapCompleted) {
        _chatBootstrapCompleted = true;
        for (final message in messages) {
          if (message.remitenteId != widget.clienteId) {
            _notifiedIncomingMessageIds.add(message.id);
          }
        }
        return;
      }

      // Si el chat está abierto, no hacer nada
      if (ChatService.isChatOpen) return;

      final incomingMessages = messages
          .where(
            (message) =>
                message.remitenteId != widget.clienteId &&
                !_notifiedIncomingMessageIds.contains(message.id),
          )
          .toList();

      if (incomingMessages.isEmpty) return;

      if (mounted && !_disposed) {
        setState(() {
          _unreadCount += incomingMessages.length;
        });
      }

      for (final message in incomingMessages) {
        _notifiedIncomingMessageIds.add(message.id);

        // Reproducir sonido de mensaje
        SoundService.playMessageSound();

        LocalNotificationService.showMessageNotification(
          title: message.remitenteNombre ?? 'Conductor',
          body: message.mensaje,
          solicitudId: widget.solicitudId,
          notificationId: message.id,
        );
      }
    });

    // Escuchar clics en notificaciones
    LocalNotificationService.onNotificationClick.listen((payload) {
      if (payload != null && int.tryParse(payload) == widget.solicitudId) {
        // Navegar al chat si estamos en la misma solicitud
        // Verificar si el chat ya está abierto para no abrirlo doble
        if (!ChatService.isChatOpen && mounted) {
          _openChat();
        }
      }
    });

    // Escuchar conteo de no leídos
    _unreadSubscription = ChatService.unreadCountStream.listen((count) {
      if (mounted && !_disposed) {
        setState(() {
          if (ChatService.isChatOpen) {
            _unreadCount = count;
          } else if (count > _unreadCount) {
            _unreadCount = count;
          }
        });
      }
    });

    _startUnreadSync();
  }

  void _startUnreadSync() {
    _unreadSyncTimer?.cancel();
    _syncUnreadCountOnce();
    // Con WS activo, sincronizar cada 10s como respaldo; sin WS, cada 3s.
    final interval = _wsActive
        ? const Duration(seconds: 10)
        : const Duration(seconds: 3);
    _unreadSyncTimer = Timer.periodic(interval, (_) {
      _syncUnreadCountOnce();
    });
  }

  Future<void> _syncUnreadCountOnce() async {
    if (_disposed) return;
    try {
      final count = await ChatService.getUnreadCount(
        solicitudId: widget.solicitudId,
        usuarioId: widget.clienteId,
      );
      if (!mounted || _disposed) return;
      setState(() => _unreadCount = count);
    } catch (_) {}
  }

  Future<void> _checkTripStatus() async {
    if (!mounted || _tripCompleted) return;
    final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? true;
    if (!isCurrentRoute) return;
    if (_statusRequestInFlight) return;

    _statusRequestInFlight = true;

    try {
      final result = await TripRequestService.getTripStatus(
        solicitudId: widget.solicitudId,
        waitSeconds: _statusWaitSeconds,
      );

      if (!mounted || _tripCompleted) return;

      if (result['success'] == true) {
        final trip = result['trip'];
        final estado = trip['estado'] as String?;
        final estadoNorm = (estado ?? '').toLowerCase();
        final hasTripStarted =
            estadoNorm == 'en_curso' ||
            estadoNorm == 'completada' ||
            estadoNorm == 'completado' ||
            estadoNorm == 'entregado' ||
            estadoNorm == 'finalizado';
        final metricsLocked = trip['metrics_locked'] == true;
        final desgloseRaw = trip['desglose_precio'];
        if (desgloseRaw is Map<String, dynamic>) {
          _desglosePrecioFinal = desgloseRaw;
        } else if (desgloseRaw is String && desgloseRaw.trim().isNotEmpty) {
          try {
            final parsed = jsonDecode(desgloseRaw);
            if (parsed is Map<String, dynamic>) {
              _desglosePrecioFinal = parsed;
            }
          } catch (_) {
            // Ignorar payload malformado y conservar último desglose válido.
          }
        }

        // El conductor viene dentro de trip, no en la raíz
        final conductor = trip['conductor'] as Map<String, dynamic>?;

        double? toDouble(dynamic v) {
          if (v == null) return null;
          if (v is num) return v.toDouble();
          return double.tryParse(v.toString());
        }

        int? toInt(dynamic v) {
          if (v == null) return null;
          if (v is num) return v.toInt();
          return int.tryParse(v.toString());
        }

        // Recuperar hora de inicio real
        if (trip['hora_inicio'] != null) {
          try {
            _tripStartTime = DateTime.parse(trip['hora_inicio']);
            _elapsedMinutes = DateTime.now()
                .difference(_tripStartTime!)
                .inMinutes;
          } catch (e) {
            debugPrint('Error parsing start time: $e');
          }
        }

        // Si ya hay tracking en vivo, no sobreescribir con fallback de status polling
        // para evitar saltos (ej. interpretar segundos como minutos).
        final hasLiveSecondBySecond = _lastServerTrackingSeconds > 0;

        // Obtener tiempo del tracking si está disponible
        // Prioridad: duracion_segundos > tiempo_transcurrido_seg > local
        if (!hasLiveSecondBySecond &&
            trip['duracion_segundos'] != null &&
            (trip['duracion_segundos'] as num) > 0) {
          _tiempoTranscurridoSeg = Math.max(
            _tiempoTranscurridoSeg,
            (trip['duracion_segundos'] as num).toInt(),
          );
          _lastServerTrackingSeconds = Math.max(
            _lastServerTrackingSeconds,
            _tiempoTranscurridoSeg,
          );
        } else if (!hasLiveSecondBySecond &&
            trip['tiempo_transcurrido_seg'] != null &&
            (trip['tiempo_transcurrido_seg'] as num) > 0) {
          _tiempoTranscurridoSeg = Math.max(
            _tiempoTranscurridoSeg,
            (trip['tiempo_transcurrido_seg'] as num).toInt(),
          );
          _lastServerTrackingSeconds = Math.max(
            _lastServerTrackingSeconds,
            _tiempoTranscurridoSeg,
          );
        } else if (!hasLiveSecondBySecond &&
            _tripStartTime != null &&
            _tiempoTranscurridoSeg == 0) {
          // Calcular localmente desde la hora de inicio
          _tiempoTranscurridoSeg = DateTime.now()
              .difference(_tripStartTime!)
              .inSeconds;
        }

        // Actualizar distancia real desde status solo si hay tiempo coherente o métricas cerradas.
        if (trip['distancia_recorrida'] != null &&
            (trip['distancia_recorrida'] as num) > 0) {
          final rawDistance = (trip['distancia_recorrida'] as num).toDouble();
          final canUse = _tiempoTranscurridoSeg > 0 || metricsLocked;
          if (canUse) {
            final distanceFromStatus = _clampRealtimeDistanceByTimeAndRoute(
              rawDistanceKm: rawDistance,
              elapsedSeconds: _tiempoTranscurridoSeg > 0
                  ? _tiempoTranscurridoSeg
                  : 1,
            );
            final currentDistance = _distanceTraveled ?? 0.0;
            final nextDistance = currentDistance > distanceFromStatus
                ? currentDistance
                : distanceFromStatus;
            _distanceTraveled = nextDistance;
            _lastServerDistanceKm = Math.max(
              _lastServerDistanceKm,
              nextDistance,
            );
            _lastAcceptedTrackingDistanceKm = nextDistance;
            _lastAcceptedTrackingSampleAt = DateTime.now();
          }
        }

        // Precio visible SIEMPRE congelado (upfront): se fija una sola vez en memoria.
        _freezeVisiblePrice(Map<String, dynamic>.from(trip));

        // Iniciar hora de inicio local solo cuando el viaje realmente arrancó.
        if (_tripStartTime == null && hasTripStarted) {
          if (trip['hora_inicio'] != null) {
            try {
              _tripStartTime = DateTime.parse(trip['hora_inicio']);
            } catch (_) {}
          }

          if (_tripStartTime == null && trip['fecha_aceptado'] != null) {
            try {
              _tripStartTime = DateTime.parse(trip['fecha_aceptado']);
            } catch (_) {}
          }

          _tripStartTime ??= DateTime.now();
        }

        // VERIFICAR ESTADOS FINALES
        if (estado == 'completada' ||
            estado == 'entregado' ||
            estado == 'completado' ||
            estado == 'finalizado') {
          _finalMetricsLocked = metricsLocked || trip['finalized_at'] != null;
          if (_finalMetricsLocked) {
            _stopClientTracking();
            debugPrint(
              '🛑 [TrackingStopped] trip_id=${widget.solicitudId} por metrics_locked',
            );
          }

          final canonicalDistance = toDouble(trip['distance_final']);
          final canonicalDuration = toInt(trip['duration_final']);
          final canonicalPrice = toDouble(trip['price_final_canonical']);
          final backendFinalPrice = toDouble(trip['precio_final']);
          final fixedPrice = toDouble(trip['precio_fijo']);
          final breakdownFinalPrice = _desglosePrecioFinal != null
              ? toDouble(_desglosePrecioFinal!['precio_final'])
              : null;

          final hasAuthoritativeSettlement =
              (fixedPrice != null && fixedPrice > 0) ||
              (canonicalPrice != null && canonicalPrice > 0) ||
              (backendFinalPrice != null && backendFinalPrice > 0) ||
              (breakdownFinalPrice != null && breakdownFinalPrice > 0) ||
              _finalMetricsLocked;

          if (!hasAuthoritativeSettlement) {
            debugPrint(
              '⏳ [Cliente] Esperando liquidación final canónica del backend antes de cerrar el viaje',
            );
            return;
          }

          // Cuando el viaje está completo, SIEMPRE leer datos finales de la BD
          debugPrint('📊 [Cliente] Datos crudos del backend:');
          debugPrint(
            '   - distancia_recorrida: ${trip['distancia_recorrida']}',
          );
          debugPrint(
            '   - tiempo_transcurrido: ${trip['tiempo_transcurrido']}',
          );
          debugPrint('   - duracion_minutos: ${trip['duracion_minutos']}');
          debugPrint('   - precio_final: ${trip['precio_final']}');

          // Distancia: usar real si existe
          if (canonicalDistance != null) {
            _distanceTraveled = canonicalDistance;
          } else if (trip['distancia_recorrida'] != null &&
              (trip['distancia_recorrida'] as num) > 0) {
            _distanceTraveled = (trip['distancia_recorrida'] as num).toDouble();
          }

          // Tiempo: prioridad -> duracion_segundos > tiempo_transcurrido_seg > tiempo_minutos*60 > local
          // El backend ahora devuelve tiempo en segundos exactos
          int tiempoFinalSegundos = 0;

          // Prioridad 1: usar duracion_segundos (valor exacto del backend)
          if (canonicalDuration != null) {
            tiempoFinalSegundos = canonicalDuration;
          }
          // Prioridad 1: usar duracion_segundos (valor exacto del backend)
          else if (trip['duracion_segundos'] != null &&
              (trip['duracion_segundos'] as num) > 0) {
            tiempoFinalSegundos = (trip['duracion_segundos'] as num).toInt();
          }
          // Prioridad 2: usar tiempo_transcurrido_seg (nuevo campo del backend)
          else if (trip['tiempo_transcurrido_seg'] != null &&
              (trip['tiempo_transcurrido_seg'] as num) > 0) {
            tiempoFinalSegundos = (trip['tiempo_transcurrido_seg'] as num)
                .toInt();
          }
          // Prioridad 3: convertir minutos a segundos (fallback)
          else if (trip['tiempo_transcurrido'] != null &&
              (trip['tiempo_transcurrido'] as num) > 0) {
            tiempoFinalSegundos =
                (trip['tiempo_transcurrido'] as num).toInt() * 60;
          } else if (trip['duracion_minutos'] != null &&
              (trip['duracion_minutos'] as num) > 0) {
            tiempoFinalSegundos =
                (trip['duracion_minutos'] as num).toInt() * 60;
          } else if (_tripStartTime != null) {
            tiempoFinalSegundos = DateTime.now()
                .difference(_tripStartTime!)
                .inSeconds;
          }

          // Usar el tiempo en segundos directamente
          if (tiempoFinalSegundos > 0) {
            _tiempoTranscurridoSeg = tiempoFinalSegundos;
          } else if (_tripStartTime != null) {
            // Calcular desde la hora de inicio si faltan datos
            _tiempoTranscurridoSeg = DateTime.now()
                .difference(_tripStartTime!)
                .inSeconds;
          }

          // Precio visible: mantener upfront congelado, nunca derivar de precio final real.
          _freezeVisiblePrice(Map<String, dynamic>.from(trip));

          // Guardar el precio final canónico para el resumen de viaje completado.
          _precioFinalCanonico = (canonicalPrice != null && canonicalPrice > 0)
              ? canonicalPrice
              : (backendFinalPrice != null && backendFinalPrice > 0)
              ? backendFinalPrice
              : (breakdownFinalPrice != null && breakdownFinalPrice > 0)
              ? breakdownFinalPrice
              : _precioFinalCanonico;

          debugPrint('📊 [Cliente] Viaje completado - Datos finales:');
          debugPrint('   - Distancia: $_distanceTraveled km');
          debugPrint(
            '   - Tiempo: $_tiempoTranscurridoSeg s (${_tiempoTranscurridoSeg / 60} min)',
          );
          debugPrint('   - Precio: $_precioActual');
          debugPrint('   - Precio final canónico: $_precioFinalCanonico');
          _onTripCompleted();
          return;
        } else if (estado == 'cancelada') {
          _onTripCancelled();
          return;
        } else if (estadoNorm == 'sin_conductores' ||
            estadoNorm == 'timeout' ||
            estadoNorm == 'exhausted') {
          _onNoDriverAvailable();
          return;
        }

        // Actualizar ubicación del conductor
        LatLng? newConductorLocation;
        if (conductor != null) {
          final lat = (conductor['latitud'] as num?)?.toDouble();
          final lng = (conductor['longitud'] as num?)?.toDouble();
          if (lat != null && lng != null) {
            _lastRawDriverPoint = LatLng(lat, lng);
            newConductorLocation = _processDriverPointForUi(_lastRawDriverPoint!);
          }

          final backendHeading = (conductor['heading_deg'] as num?)?.toDouble();
          if (backendHeading != null &&
              backendHeading.isFinite &&
              backendHeading >= 0) {
            _conductorHeading = DriverMarkerController.smoothBearing(
              current: _conductorHeading,
              target: _normalizeHeading(backendHeading),
              maxDelta: 45,
            );
          }
        }

        // La distancia restante sigue la geometría de la ruta, no la línea recta.
        double? nextTripProgress;
        double? nextDistanceKm;
        int? nextEtaMinutes;
        if (newConductorLocation != null && _routeGeometryKm > 0) {
          nextDistanceKm = _remainingRouteKm(newConductorLocation);
          final total = _plannedRouteDistanceKm ?? 0;
          if (total > 0) {
            nextTripProgress = (1 - nextDistanceKm / total).clamp(0.0, 1.0);
          }
          if (_routeDurationMinutes > 0 && _routeDistanceKm > 0) {
            final fraction = (nextDistanceKm / _routeDistanceKm).clamp(0.0, 1.0);
            nextEtaMinutes = (fraction * _routeDurationMinutes).ceil();
          }
          final rawPoint = _lastRawDriverPoint;
          if (rawPoint != null) {
            final offset = const Distance().as(
              LengthUnit.Meter, rawPoint, newConductorLocation,
            );
            _deviationSamples = offset > 100 ? _deviationSamples + 1 : 0;
            final age = DateTime.now().difference(
              _lastRouteRequestAt ?? DateTime.now(),
            );
            if (age >= const Duration(minutes: 3) ||
                (_deviationSamples >= 2 && age >= const Duration(seconds: 45))) {
              unawaited(_loadRoute(from: rawPoint));
            }
          }
        }

        // Solo actualizar UI si seguimos activos
        if (mounted && !_tripCompleted) {
          final previousState = _tripState;
          if (estado != null && estado.isNotEmpty) {
            ActiveTripNavigationService().updateActiveTripStatus(estado);
          }

          final stateChanged = (estado ?? 'en_curso') != _tripState;
          final progressChanged =
              nextTripProgress != null &&
              (nextTripProgress - _tripProgress).abs() >=
                  _headerProgressRefreshThreshold;
          final distanceChanged =
              nextDistanceKm != null &&
              (nextDistanceKm - _distanceKm).abs() >=
                  _headerDistanceRefreshThresholdKm;
          final etaChanged =
              nextEtaMinutes != null && nextEtaMinutes != _etaMinutes;
          final conductorMovedEnough =
              newConductorLocation != null &&
              (_conductorLocation == null ||
                  const Distance().as(
                        LengthUnit.Kilometer,
                        _conductorLocation!,
                        newConductorLocation,
                      ) >=
                      _driverMoveRefreshThresholdKm);
          final currentVehicle =
              _conductor?['vehiculo'] as Map<String, dynamic>?;
          final nextVehicle = conductor?['vehiculo'] as Map<String, dynamic>?;
          final conductorInfoChanged =
              conductor != null &&
              (_conductor == null ||
                  _conductor?['id'] != conductor['id'] ||
                  _conductor?['nombre'] != conductor['nombre'] ||
                  _conductor?['foto'] != conductor['foto'] ||
                  currentVehicle?['placa'] != nextVehicle?['placa']);

          final shouldRefreshUi =
              stateChanged ||
              progressChanged ||
              distanceChanged ||
              etaChanged ||
              conductorMovedEnough ||
              conductorInfoChanged;

          if (!shouldRefreshUi) {
            return;
          }

          setState(() {
            _tripState = estado ?? 'en_curso';
            if (nextTripProgress != null) {
              _tripProgress = nextTripProgress;
            }
            if (nextDistanceKm != null) {
              _distanceKm = nextDistanceKm;
            }
            if (nextEtaMinutes != null) {
              _etaMinutes = nextEtaMinutes;
            }
            if (conductor != null) {
              _conductor = conductor;
            }
            if (conductorMovedEnough && newConductorLocation != null) {
              _animateConductorMarker(newConductorLocation);
            }
          });

          // LÃ³gica de sonido de llegada
          if (_tripState == 'conductor_llego' &&
              previousState != 'conductor_llego') {
            SoundService.playDriverArrivedSound();
          } else if (_tripState == 'en_curso' &&
              previousState == 'conductor_llego') {
            SoundService.stopDriverArrivedSound();
          }
        }
      }
    } catch (e) {
      debugPrint('Error checking trip status: $e');
    } finally {
      _statusRequestInFlight = false;
    }
  }

  double _routeDistanceKm = 0;

  double _remainingRouteKm(LatLng point) {
    if (_routePoints.length < 2 || _routeTailKm.length != _routePoints.length) {
      return 0;
    }
    final index = _currentRouteSegmentIndex.clamp(0, _routePoints.length - 2);
    final toNext = const Distance().as(
      LengthUnit.Kilometer, point, _routePoints[index + 1],
    );
    final segment = _routeTailKm[index] - _routeTailKm[index + 1];
    final geometryRemaining = _routeTailKm[index + 1] + toNext.clamp(0.0, segment);
    return _routeGeometryKm > 0
        ? (geometryRemaining / _routeGeometryKm * _routeDistanceKm).clamp(0.0, _routeDistanceKm)
        : 0;
  }

  Future<void> _loadRoute({LatLng? from}) async {
    if (_routeRequestInFlight || _tripCompleted) return;
    _routeRequestInFlight = true;
    _lastRouteRequestAt = DateTime.now();
    try {
      if (mounted && from == null) {
        setState(() => _routeLoadError = null);
      }
      final start = from ?? LatLng(widget.origenLat, widget.origenLng);
      final end = LatLng(widget.destinoLat, widget.destinoLng);
      final route = await MapboxService.getRoute(
        waypoints: [start, end],
        profile: 'driving-traffic',
        forceRefresh: from != null,
      ) ?? await MapboxService.getRoute(waypoints: [start, end], forceRefresh: from != null);
      if (!mounted || _tripCompleted) return;
      if (route == null || route.geometry.length < 2) {
        if (from == null) {
          setState(() => _routeLoadError = 'No se pudo calcular la ruta');
        }
        return;
      }

      final tail = List<double>.filled(route.geometry.length, 0);
      const distance = Distance();
      for (var i = route.geometry.length - 2; i >= 0; i--) {
        tail[i] = tail[i + 1] + distance.as(
          LengthUnit.Kilometer, route.geometry[i], route.geometry[i + 1],
        );
      }
      final base = from == null ? 0.0 :
          ((_plannedRouteDistanceKm ?? 0) - _distanceKm).clamp(0.0, double.infinity);
      setState(() {
        _routePoints = route.geometry;
        _deviationSamples = 0;
        if (from != null) {
          _driverSmoothingPoints
            ..clear()
            ..add(from);
        }
        _routeTailKm = tail;
        _routeGeometryKm = tail.first;
        _routeBaseKm = base;
        _routeDistanceKm = route.distanceKm;
        _routeDurationMinutes = route.durationMinutes;
        _plannedRouteDistanceKm = _routeBaseKm + _routeDistanceKm;
        final hasDriverPosition = _conductorLocation != null;
        _distanceKm = hasDriverPosition ? _routeDistanceKm : 0;
        _tripProgress = _plannedRouteDistanceKm! > 0
            ? (_routeBaseKm / _plannedRouteDistanceKm!).clamp(0.0, 1.0) : 0;
        _etaMinutes = hasDriverPosition && _routeDurationMinutes > 0
            ? _routeDurationMinutes.ceil() : 0;
        _routeLoadError = null;
        _currentRouteSegmentIndex = 0;
        if (_conductorLocation != null) {
          final seeded = DriverMarkerController.snapToPolylineWithProgress(
            point: _conductorLocation!,
            polyline: _routePoints,
            currentSegmentIndex: 0,
            lookAheadSegments: 5,
            maxJumpAheadSegments: _routePoints.length,
            forceForwardJumpDistanceMeters: 30,
          );
          _currentRouteSegmentIndex = seeded.segmentIndex;
          _conductorMoveController.stop();
          _targetConductorLocation = seeded.point;
          _setConductorPosition(seeded.point);
        }
      });
      if (_followMap && _clientLocation == null) _focusOnPassenger();
    } catch (e) {
      debugPrint('Error al calcular la ruta: ' + e.runtimeType.toString());
      if (mounted && from == null) {
        setState(() => _routeLoadError = 'Error al calcular la ruta');
      }
    } finally {
      _routeRequestInFlight = false;
    }
  }

  /// Centra la vista útil del mapa en el pasajero, por encima del panel.
  void _focusOnPassenger() {
    if (!_isMapReady || !mounted) return;
    final point = _clientLocation ?? _targetConductorLocation ??
        _conductorLocation ?? LatLng(widget.origenLat, widget.origenLng);
    final height = MediaQuery.sizeOf(context).height;
    final top = MediaQuery.paddingOf(context).top + 90;
    final bottom = height * _panelExtent.value + 32;
    // Al expandir casi todo el panel no queda espacio útil para recentrar.
    if (height - top - bottom < 70) return;
    _lastCameraFitAt = DateTime.now();
    _lastCameraPoint = point;
    _mapController.move(
      point,
      16.2,
      offset: Offset(0, (top - bottom) / 2),
    );
  }

  void _maybeFollowPosition(LatLng point) {
    if (!_followMap || !_isMapReady) return;
    final previous = _lastCameraPoint;
    final lastFit = _lastCameraFitAt;
    final moved = previous == null
        ? double.infinity
        : const Distance().as(LengthUnit.Meter, previous, point);
    if (moved < 25 ||
        (lastFit != null && DateTime.now().difference(lastFit) < const Duration(seconds: 2))) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _followMap) _focusOnPassenger();
    });
  }

  void _maybeFollowDriver(LatLng point) {
    // Sin permiso o posición del pasajero, se usa el vehículo como referencia.
    if (_clientLocation == null) _maybeFollowPosition(point);
  }

  void _onPanelExtentChanged(double extent) {
    _panelExtent.value = extent;
    _panelFitTimer?.cancel();
    if (_followMap) {
      _panelFitTimer = Timer(const Duration(milliseconds: 200), _focusOnPassenger);
    }
  }

  Future<void> _onTripCompleted() async {
    if (_tripCompleted) return;
    _tripCompleted = true;
    _statusTimer?.cancel();
    ChatService.stopPolling();
    await _stopLocationSharingSession();

    HapticFeedback.heavyImpact();
    await SoundService.stopSound();

    // Si las métricas canónicas ya están bloqueadas por el backend,
    // NO volver a pedir tracking porque podría llegar un snapshot tardío.
    if (!_finalMetricsLocked) {
      try {
        final trackingData = await _trackingService.getTrackingOnce(
          widget.solicitudId,
        );
        if (trackingData != null &&
            !trackingData.esTerminal &&
            trackingData.tiempoSegundos > 0) {
          _tiempoTranscurridoSeg = trackingData.tiempoSegundos;
          _distanceTraveled = trackingData.distanciaKm;
          debugPrint('✅ [Cliente] Datos finales del tracking obtenidos:');
          debugPrint('   - Tiempo: $_tiempoTranscurridoSeg s');
          debugPrint('   - Distancia: $_distanceTraveled km');
          debugPrint(
            '   - Precio fijo: ${_precioFijoMostrado > 0 ? _precioFijoMostrado : _precioActual}',
          );
        }
      } catch (e) {
        debugPrint('⚠️ [Cliente] Error obteniendo tracking final: $e');
      }
    }

    // Navegar directamente a la pantalla de completación
    _navigateToTripCompletion();
  }

  void _onTripCancelled() {
    _tripCompleted = true;
    _statusTimer?.cancel();
    ChatService.stopPolling();
    unawaited(_stopLocationSharingSession());

    // Limpiar viaje activo
    TripPersistenceService().clearActiveTrip();
    ActiveTripNavigationService().clearActiveTrip();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.cancel, color: AppColors.error, size: 28),
            SizedBox(width: 12),
            Expanded(child: Text('Viaje cancelado')),
          ],
        ),
        content: const Text('El viaje ha sido cancelado.'),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.popUntil(context, (route) => route.isFirst);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  void _onNoDriverAvailable() {
    if (_tripCompleted) return;

    _tripCompleted = true;
    _statusTimer?.cancel();
    ChatService.stopPolling();
    unawaited(_stopLocationSharingSession());
    _stopClientTracking();

    TripPersistenceService().clearActiveTrip();
    ActiveTripNavigationService().clearActiveTrip();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.info_outline, color: AppColors.warning, size: 28),
            SizedBox(width: 12),
            Expanded(child: Text('Sin conductores disponibles')),
          ],
        ),
        content: const Text(
          'Esta solicitud finalizó sin conductores asignados. Puedes volver al inicio e intentarlo de nuevo.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(
                context,
              ).pushNamedAndRemoveUntil(RouteNames.home, (route) => false);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Volver al inicio'),
          ),
        ],
      ),
    );
  }

  /// Muestra las opciones disponibles durante el viaje.
  void _showOptionsMenu() {
    final colors = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.cancel_outlined, color: colors.error),
              title: const Text('Cancelar viaje'),
              onTap: () {
                Navigator.pop(ctx);
                _showCancelConfirmation();
              },
            ),
            ListTile(
              leading: Icon(Icons.share_location_rounded, color: colors.primary),
              title: Text(_isSharingLocation ? 'Compartir (activo)' : 'Compartir ubicación'),
              onTap: () {
                Navigator.pop(ctx);
                _shareLocation();
              },
            ),
            ListTile(
              leading: Icon(Icons.support_agent_rounded, color: colors.primary),
              title: const Text('Contactar soporte'),
              onTap: () {
                Navigator.pop(ctx);
                _openHelp();
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Muestra confirmación antes de cancelar el viaje
  void _showCancelConfirmation() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          '¿Cancelar viaje?',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.grey[900],
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Esta acción no se puede deshacer. Se notificará al conductor.',
          style: TextStyle(color: isDark ? Colors.white70 : Colors.grey[600]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Volver',
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.grey[600],
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _cancelTripByClient();
            },
            child: Text(
              'Cancelar viaje',
              style: TextStyle(
                color: AppColors.error,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Cancela el viaje por iniciativa del cliente
  Future<void> _cancelTripByClient() async {
    final conductorRawId = _conductor?['id'];
    final conductorId = conductorRawId is int
        ? conductorRawId
        : int.tryParse(conductorRawId?.toString() ?? '');

    setState(() => _isLoading = true);

    if (conductorId == null || conductorId <= 0) {
      final success = await TripRequestService.cancelTripRequest(
        widget.solicitudId,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      if (success) {
        _onTripCancelled();
      } else {
        GlobalOverlayMessage.showSnackBar(
          const SnackBar(
            content: Text('No se pudo cancelar la solicitud en este momento'),
            backgroundColor: AppColors.error,
          ),
        );
      }
      return;
    }

    final result = await TripRequestService.cancelTripRequestWithReason(
      solicitudId: widget.solicitudId,
      conductorId: conductorId,
      motivo: 'Cancelado por el cliente',
      canceladoPor: 'cliente',
    );

    if (!mounted) return;

    setState(() => _isLoading = false);
    if (result['success'] == true) {
      _onTripCancelled();
    } else {
      GlobalOverlayMessage.showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'Error al cancelar'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  /// Navega al home del usuario
  void _navigateToHome() {
    // Marcar que salimos de la pantalla de viaje pero el viaje sigue activo
    ActiveTripNavigationService().leaveTripScreen(this);

    // Si hay historial, volvemos al inicio (HomeUser debería estar abajo)
    if (Navigator.canPop(context)) {
      Navigator.popUntil(context, (route) => route.isFirst);
    } else {
      // Si no podemos hacer pop (estamos en la raiz por recuperación), ir explícitamente al home
      Navigator.pushReplacementNamed(context, RouteNames.home);
    }
  }

  // ─────────────────────────────────────────────────────────────────────
  // COMPARTIR UBICACIÓN
  // ─────────────────────────────────────────────────────────────────────

  /// Crea o reutiliza la sesión y abre la hoja nativa para compartir.
  Future<void> _shareLocation() async {
    // Obtener el identificador del usuario actual
    // clienteId identifica al pasajero actual
    final userId = widget.clienteId;

    // Si ya se comparte la ubicación, volver a compartir el enlace
    if (_isSharingLocation && _shareSession != null) {
      _openShareSheet(_shareSession!);
      return;
    }

    // Mostrar el indicador de carga
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final session = await LocationSharingService.instance.createShare(
        userId: userId,
        solicitudId: widget.solicitudId,
        expiresMinutes: 120,
      );

      if (!mounted) return;
      setState(() {
        _shareSession = session;
        _isSharingLocation = true;
        _isLoading = false;
      });

      // Iniciar el envío de ubicación en segundo plano
      LocationSharingService.instance.startSendingUpdates();

      _openShareSheet(session);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      GlobalOverlayMessage.showSnackBar(
        SnackBar(
          content: Text('No se pudo compartir la ubicación: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  void _openShareSheet(LocationShareSession session) {
    final nombre = _conductor?['nombre'] ?? 'mi conductor';
    final message =
        '📍 Estoy en un viaje con Viax junto a $nombre. '
        'Sigue mi ubicación en tiempo real:\n${session.shareUrl}';
    Share.share(message, subject: 'Mi ubicación en Viax');
  }

  /// Navega a la pantalla de completación del viaje.
  void _navigateToTripCompletion() {
    // Limpiar el viaje activo al completar
    TripPersistenceService().clearActiveTrip();
    ActiveTripNavigationService().clearActiveTrip();

    double toPositiveDouble(dynamic value) {
      if (value == null) return 0;
      if (value is num) {
        return value > 0 ? value.toDouble() : 0;
      }
      final parsed = double.tryParse(value.toString());
      if (parsed == null || parsed <= 0) return 0;
      return parsed;
    }

    final precioDesdeDesglose = toPositiveDouble(
      _desglosePrecioFinal?['precio_final'],
    );

    final precioFinal =
        (_precioFinalCanonico != null && _precioFinalCanonico! > 0)
        ? _precioFinalCanonico!
        : (precioDesdeDesglose > 0
              ? precioDesdeDesglose
              : (_precioCongelado != null && _precioCongelado! > 0)
              ? _precioCongelado!
              : (_precioFijoMostrado > 0
                    ? _precioFijoMostrado
                    : (_precioActual > 0 ? _precioActual : 5000.0)));

    final distanciaReal = _distanceTraveled ?? 0.0;
    final duracionRealSeg = _tiempoTranscurridoSeg > 0
        ? _tiempoTranscurridoSeg
        : (_tripStartTime != null
              ? DateTime.now().difference(_tripStartTime!).inSeconds
              : (_elapsedMinutes * 60));
    final trackingValido = distanciaReal > 0.1 && duracionRealSeg > 30;

    final distanciaEstimada =
        _plannedRouteDistanceKm ??
        const Distance().as(
          LengthUnit.Kilometer,
          LatLng(widget.origenLat, widget.origenLng),
          LatLng(widget.destinoLat, widget.destinoLng),
        );
    final tiempoEstimadoSeg = _etaMinutes > 0
        ? _etaMinutes * 60
        : (_elapsedMinutes > 0 ? _elapsedMinutes * 60 : duracionRealSeg);

    final distanciaFinal = trackingValido ? distanciaReal : distanciaEstimada;
    final duracionSegundos = trackingValido
        ? duracionRealSeg
        : tiempoEstimadoSeg;

    final resumenCalculo = trackingValido
        ? 'Precio final confirmado. Métricas reales validadas para el cierre del viaje.'
        : 'Precio final confirmado. Se muestran métricas estimadas porque el tracking real fue insuficiente.';

    debugPrint('📊 [ClientTracking] Finalizando viaje:');
    debugPrint('   - Precio final mostrado: $precioFinal');
    debugPrint('   - Tracking válido: $trackingValido');
    debugPrint('   - Distancia mostrada: $distanciaFinal km');
    debugPrint(
      '   - Tiempo mostrado: ${duracionSegundos}s (${(duracionSegundos / 60).toStringAsFixed(1)} min)',
    );

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => TripCompletionScreen(
          userType: TripCompletionUserType.cliente,
          tripData: TripCompletionData(
            solicitudId: widget.solicitudId,
            origen: widget.direccionOrigen,
            destino: widget.direccionDestino,
            distanciaKm: distanciaFinal,
            duracionSegundos: duracionSegundos,
            precio: precioFinal,
            metodoPago: 'Efectivo', // Pendiente de obtener del servidor
            resumenCalculo: resumenCalculo,
            desglosePrecio: _desglosePrecioFinal,
            otroUsuarioNombre: _conductor?['nombre'] ?? 'Conductor',
            otroUsuarioFoto: _conductor?['foto'] as String?,
            otroUsuarioCalificacion: (_conductor?['calificacion'] as num?)
                ?.toDouble(),
          ),
          miUsuarioId: widget.clienteId,
          otroUsuarioId: (_conductor?['id'] as int?) ?? 0,
          onSubmitRating: (rating, comentario) async {
            final conductorId = _conductor?['id'] as int?;
            if (conductorId == null) {
              return {'success': false, 'message': 'Conductor no disponible'};
            }
            final result = await RatingService.enviarCalificacion(
              solicitudId: widget.solicitudId,
              calificadorId: widget.clienteId,
              calificadoId: conductorId,
              calificacion: rating,
              tipoCalificador: 'cliente',
              comentario: comentario,
            );
            return result;
          },
          onComplete: () {
            // Volver a la pantalla principal
            // Limpiar persistencia de viaje activo
            TripPersistenceService().clearActiveTrip();

            Navigator.of(
              context,
            ).pushNamedAndRemoveUntil('/', (route) => false);
          },
        ),
      ),
    );
  }

  void _openChat() {
    final conductorId = _conductor?['id'] as int?;
    if (conductorId == null) {
      GlobalOverlayMessage.showSnackBar(const SnackBar(content: Text('Chat no disponible')));
      return;
    }

    setState(() => _unreadCount = 0);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatScreen(
          solicitudId: widget.solicitudId,
          miUsuarioId: widget.clienteId,
          otroUsuarioId: conductorId,
          miTipo: 'cliente',
          otroNombre: _conductor?['nombre'] ?? 'Conductor',
          otroFoto: _conductor?['foto'],
          otroSubtitle: 'Tu conductor',
        ),
      ),
    ).then((_) {
      // Al volver del chat, actualizar conteo
      ChatService.getUnreadCount(
        solicitudId: widget.solicitudId,
        usuarioId: widget.clienteId,
      ).then((count) {
        if (mounted) setState(() => _unreadCount = count);
      });
    });
  }

  String get _passengerStatus {
    switch (_tripState.toLowerCase()) {
      case 'en_curso':
        return 'En camino a tu destino';
      case 'conductor_llego':
        return 'Conductor en el punto';
      case 'completada':
      case 'completado':
      case 'entregado':
      case 'finalizado':
        return 'Viaje finalizado';
      case 'cancelada':
        return 'Viaje cancelado';
      default:
        return 'Viaje en curso';
    }
  }

  void _openHelp() {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => HelpScreen(userType: HelpUserType.user, userId: widget.clienteId),
    ));
  }

  void _showSafety() {
    final colors = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: colors.surface,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Seguridad del viaje', style: Theme.of(sheetContext).textTheme.titleLarge),
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(Icons.share_location_rounded, color: colors.primary),
              title: const Text('Compartir ubicación del viaje'),
              onTap: () {
                Navigator.pop(sheetContext);
                _shareLocation();
              },
            ),
            ListTile(
              leading: Icon(Icons.support_agent_rounded, color: colors.primary),
              title: const Text('Contactar con soporte'),
              onTap: () {
                Navigator.pop(sheetContext);
                _openHelp();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final height = MediaQuery.sizeOf(context).height;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: colors.surface,
        body: Stack(
          children: [
            Positioned.fill(child: _buildMap(isDark)),
            Positioned(
              top: statusBarHeight + 8,
              left: 12,
              right: 12,
              child: PassengerTripHeader(
                status: _passengerStatus,
                etaMinutes: _etaMinutes,
                onBack: _navigateToHome,
                onOptions: _showOptionsMenu,
              ),
            ),
            ValueListenableBuilder<double>(
              valueListenable: _panelExtent,
              builder: (context, extent, child) {
                final bottom = height * extent;
                return Stack(children: [
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: bottom + 5,
                    child: child!,
                  ),
                  if (height - bottom > statusBarHeight + 155)
                    Positioned(
                      right: 16,
                      bottom: bottom + 52,
                      child: Material(
                        color: colors.surface,
                        shape: CircleBorder(side: BorderSide(color: colors.outlineVariant)),
                        child: IconButton(
                          tooltip: 'Centrar en mi ubicación',
                          onPressed: () {
                            _followMap = true;
                            _focusOnPassenger();
                          },
                          icon: Icon(Icons.my_location_rounded, color: colors.primary),
                        ),
                      ),
                    ),
                ]);
              },
              child: _buildMapAttribution(theme),
            ),
            PassengerTripPanel(
              status: _passengerStatus,
              etaMinutes: _etaMinutes,
              remainingKm: _distanceKm,
              progress: _tripProgress,
              destination: widget.direccionDestino,
              driver: _conductor,
              traveledKm: _distanceTraveled,
              elapsedSeconds: _tiempoTranscurridoSeg,
              startTime: _tripStartTime,
              price: _precioCongelado != null && _precioCongelado! > 0
                  ? _precioCongelado : _precioFijoMostrado > 0 ? _precioFijoMostrado : _precioActual,
              tripId: widget.solicitudId,
              onDriver: _conductor == null ? null : _showDriverDetails,
              onChat: _openChat,
              onSafety: _showSafety,
              onShare: _shareLocation,
              onHelp: _openHelp,
              onExtentChanged: _onPanelExtentChanged,
            ),
            if (_routeLoadError != null)
              Positioned(
                top: statusBarHeight + 82,
                left: 16,
                right: 16,
                child: _buildRouteErrorBanner(isDark),
              ),
            if (_isLoading)
              ColoredBox(
                color: colors.surface,
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }

  void _openMapFeedback() {
    if (!_isMapReady) return;
    final camera = _mapController.camera;
    final url = 'https://apps.mapbox.com/feedback/#/' +
        camera.center.longitude.toString() + '/' +
        camera.center.latitude.toString() + '/' + camera.zoom.toString();
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Widget _buildMapAttribution(ThemeData theme) {
    final colors = theme.colorScheme;
    Widget link(String label, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: Text(label, style: theme.textTheme.labelSmall?.copyWith(color: colors.onSurface)),
      ),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              onTap: () => launchUrl(Uri.parse('https://www.mapbox.com/'), mode: LaunchMode.externalApplication),
              child: Image.asset(
                theme.brightness == Brightness.dark
                    ? 'assets/images/mapbox_attribution_dark.png'
                    : 'assets/images/mapbox_attribution_light.png',
                width: 66,
                height: 18,
                semanticLabel: 'Mapbox',
              ),
            ),
            link('© Mapbox', () => launchUrl(Uri.parse('https://www.mapbox.com/'), mode: LaunchMode.externalApplication)),
            link('© OpenStreetMap', () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'), mode: LaunchMode.externalApplication)),
            link('Mejorar este mapa', _openMapFeedback),
          ],
        ),
      ),
    );
  }

  Widget _buildMap(bool isDark) {
    final destination = LatLng(widget.destinoLat, widget.destinoLng);
    final colors = Theme.of(context).colorScheme;
    final vehicle = _conductor?['vehiculo'];
    final vehicleType = vehicle is Map
        ? (vehicle['tipo'] ?? vehicle['tipo_vehiculo'] ?? vehicle['categoria'])?.toString().toLowerCase()
        : null;
    final index = _routePoints.length > 1
        ? _currentRouteSegmentIndex.clamp(0, _routePoints.length - 2) : 0;
    final hasPosition = _conductorLocation != null && _routePoints.length > 1;
    final remaining = hasPosition
        ? [_conductorLocation!, ..._routePoints.skip(index + 1)] : _routePoints;
    final completed = hasPosition
        ? [..._routePoints.take(index + 1), _conductorLocation!] : <LatLng>[];

    return MapRetryWrapper(
      isDark: isDark,
      builder: ({required mapKey, required onMapReady, required onTileError}) =>
          FlutterMap(
            key: mapKey,
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _clientLocation ?? LatLng(widget.origenLat, widget.origenLng),
              initialZoom: 16.2,
              minZoom: 10,
              maxZoom: 18,
              onPositionChanged: (camera, hasGesture) {
                if (hasGesture) {
                  _followMap = false;
                  _panelFitTimer?.cancel();
                }
              },
              onMapReady: () {
                _isMapReady = true;
                onMapReady();
                if (_followMap) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _followMap) _focusOnPassenger();
                  });
                }
              },
            ),
            children: [
              TileLayer(
                urlTemplate: MapboxService.getTileUrl(isDarkMode: isDark),
                userAgentPackageName: 'com.viax.app',
                errorTileCallback: (tile, error, stackTrace) => onTileError(error, stackTrace),
              ),
              Builder(builder: (context) {
                // Mantiene la ruta visible a nivel de calle y al alejar el mapa.
                final width = (4 + (MapCamera.of(context).zoom - 10) * 1.15)
                    .clamp(6.0, 13.0).toDouble();
                return PolylineLayer(polylines: [
                  if (completed.length > 1)
                    Polyline(points: completed, strokeWidth: width,
                      color: colors.outline, strokeCap: StrokeCap.round, strokeJoin: StrokeJoin.round),
                  if (remaining.length > 1)
                    Polyline(points: remaining, strokeWidth: width,
                      color: colors.primary, borderStrokeWidth: 2.5,
                      borderColor: colors.surface, strokeCap: StrokeCap.round, strokeJoin: StrokeJoin.round),
                ]);
              }),
              ValueListenableBuilder<LatLng?>(
                valueListenable: _conductorPosition,
                builder: (context, point, _) => MarkerLayer(markers: [
                  if (point != null)
                    Marker(
                      point: point, width: 42, height: 42,
                      child: DriverMarker(vehicleType: vehicleType, heading: _conductorHeading,
                        size: 42, showShadow: false),
                    ),
                ]),
              ),
              MarkerLayer(markers: [
                if (_clientLocation != null)
                  Marker(
                    point: _clientLocation!, width: 30, height: 30,
                    child: Transform.rotate(
                      angle: _clientHeading * (3.141592653589793 / 180),
                      child: Icon(Icons.navigation_rounded, color: colors.primary, size: 24),
                    ),
                  ),
                Marker(
                  point: destination, width: 36, height: 36,
                  child: Material(
                    color: colors.surface,
                    shape: CircleBorder(side: BorderSide(color: colors.primary, width: 2)),
                    child: Icon(Icons.flag_rounded, color: colors.primary, size: 20),
                  ),
                ),
              ]),
            ],
          ),
    );
  }

  Widget _buildRouteErrorBanner(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.error,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.error.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _routeLoadError ?? 'Error de ruta',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              _loadRoute();
            },
            child: const Text(
              'Recargar',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _routeLoadError = null),
            icon: const Icon(Icons.close, color: Colors.white),
          ),
        ],
      ),
    );
  }

  void _showDriverDetails() {
    debugPrint('🚀 _showDriverDetails called. Conductor: $_conductor');
    if (_conductor == null) {
      debugPrint('❌ Conductor is null, cannot show details');
      return;
    }
    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, controller) => DriverDetailSheet(
          conductor: _conductor!,
          isDark: isDark,
          scrollController: controller,
        ),
      ),
    );
  }

}

class LatLngTween extends Tween<LatLng> {
  LatLngTween({required super.begin, required super.end});

  @override
  LatLng lerp(double t) {
    final start = begin!;
    final finish = end!;
    return LatLng(
      start.latitude + (finish.latitude - start.latitude) * t,
      start.longitude + (finish.longitude - start.longitude) * t,
    );
  }
}
