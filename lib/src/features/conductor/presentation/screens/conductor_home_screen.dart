import 'package:viax/src/shared/widgets/global_overlay_message.dart';
import '../../services/trip_tracking_service.dart';
import '../../../../global/widgets/active_trip_alert.dart';
import 'dart:async';
import 'package:viax/src/core/network/app_network_exception.dart';
import 'package:viax/src/routes/route_names.dart';
import '../../models/conductor_profile_model.dart';
import '../../services/conductor_profile_service.dart';
import '../../services/conductor_service.dart';

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart' as geo;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../theme/app_colors.dart';
import '../../../../global/services/mapbox_service.dart';
import '../../../../global/services/dispute_service.dart';
import '../../../../global/widgets/map_retry_wrapper.dart';
import '../../services/trip_request_search_service.dart';
import '../../services/demand_zone_service.dart';
import '../../models/demand_zone_model.dart';
import '../models/trip_request_view.dart';
import 'conductor_searching_passengers_screen.dart';
import 'driver_onboarding_screen.dart';
import '../widgets/conductor_drawer.dart';
import '../widgets/demand_zones_overlay.dart';
import '../widgets/common/radar_indicator.dart';
import 'package:intl/intl.dart';
import '../../../user/presentation/widgets/home/map_loading_shimmer.dart';
import 'package:viax/src/features/company/presentation/widgets/company_logo.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/features/notifications/presentation/screens/notifications_screen.dart';
import 'package:viax/src/features/notifications/presentation/widgets/notification_widgets.dart';
import 'package:viax/src/features/notifications/services/notification_service.dart';
import 'package:viax/src/global/services/local_notification_service.dart';
import 'package:viax/src/global/services/active_trip_navigation_service.dart';
import 'package:viax/src/global/widgets/map_focus_button.dart';
import '../../services/conductor_background_session_service.dart';
import 'package:viax/src/global/services/country_availability_service.dart';
import 'package:viax/src/core/realtime/realtime_service.dart';

/// Pantalla principal del conductor - Diseño profesional y minimalista
/// Inspirado en Uber/Didi pero con identidad propia
class ConductorHomeScreen extends StatefulWidget {
  final Map<String, dynamic> conductorUser;

  const ConductorHomeScreen({super.key, required this.conductorUser});

  @override
  State<ConductorHomeScreen> createState() => _ConductorHomeScreenState();
}

class _ConductorHomeScreenState extends State<ConductorHomeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final MapController _mapController = MapController();

  // Indicador para evitar actualizar la pantalla después de liberarla.
  bool _isDisposed = false;

  /// Actualiza el estado solo mientras la pantalla siga activa.
  void _safeSetState(VoidCallback fn) {
    if (!_isDisposed && mounted) {
      setState(fn);
    }
  }

  geo.Position? _currentPosition;
  bool _isLoadingLocation = true;
  bool _isMapReady = false;
  bool _isOnline = false;
  bool _checkingVerification = false;
  bool _onboardingFinished = false;
  bool _entryVerificationShown = false;
  StreamSubscription<geo.Position>? _positionStream;
  Timer? _pendingCenterRetryTimer;
  geo.Position? _pendingCenterPosition;

  // Variables para búsqueda de solicitudes
  bool _isSearchingRequests = false;
  bool _isOpeningIncomingRequest = false;
  RealtimeSubscription? _driverRealtimeSub;
  StreamSubscription<RealtimeEvent>? _driverRealtimeStreamSub;

  // Variables para zonas de demanda (surge pricing)
  List<DemandZone> _demandZones = [];
  bool _showDemandZones = false;
  bool _showDemandLegend = false;
  DemandZone? _selectedZone;

  // Variables para disputa activa
  DisputaData? _activeDispute;
  
  // Info Empresa
  Map<String, dynamic>? _companyInfo;
  bool _isLoadingCompanyInfo = false;
  
  // Estadísticas del día
  int _viajesHoy = 0;
  double _gananciasHoy = 0.0;
  int _unreadNotifications = 0;
  Timer? _notificationTimer;
  bool _isAppInForeground = true;
  bool _backgroundModeEnabled = false;
  bool _countryRestricted = false;
  String? _detectedCountry;
  final Set<int> _backgroundNotifiedRequestIds = <int>{};

  late AnimationController _pulseController;
  late AnimationController _connectionController;
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _pulseAnimation;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeAnimations();
    _requestLocationPermission();
    _checkActiveDispute(); // Verificar disputa activa al inicio
    _loadUnreadNotifications();
    _startNotificationPolling();
    _initializeBackgroundSessionGuards();
    _bindDriverRealtimeOffers();

    // Cargar datos iniciales sin forzar estado de mapa listo.
    Future.delayed(const Duration(milliseconds: 300), () async {
      if (!_isDisposed && mounted) {
        _loadCompanyInfo();
        _loadDailyStats();
        // Esperar el recorrido inicial antes de presentar la alerta del perfil.
        await _checkDriverOnboarding();
        _onboardingFinished = true;
        if (mounted && !_isDisposed && !_isOnline) {
          await _ensureDriverVerification(onEntry: true);
        }
      }
    });
  }

  Future<void> _loadDailyStats() async {
    try {
      final conductorId = widget.conductorUser['id'];
      if (conductorId == null) return;
      
      final stats = await ConductorService.getEstadisticas(int.parse(conductorId.toString()));
      
      if (stats.isNotEmpty && mounted) {
        _safeSetState(() {
          _viajesHoy = stats['viajes_hoy'] ?? 0;
          _gananciasHoy = (stats['ganancias_hoy'] ?? 0).toDouble();
        });
        debugPrint('📊 Estadísticas del día: $_viajesHoy viajes, \$$_gananciasHoy');
      }
    } catch (e) {
      debugPrint('Error loading daily stats: $e');
    }
  }

  int? get _conductorUserId {
    final raw = widget.conductorUser['id'];
    if (raw is int) return raw;
    if (raw is String) return int.tryParse(raw);
    if (raw is num) return raw.toInt();
    return null;
  }

  Future<void> _loadUnreadNotifications() async {
    final userId = _conductorUserId;
    if (userId == null) return;

    final count = await NotificationService.getUnreadCount(userId: userId);
    if (!_isDisposed && mounted) {
      _safeSetState(() => _unreadNotifications = count);
    }
  }

  Future<void> _initializeBackgroundSessionGuards() async {
    final conductorId = _conductorUserId;
    if (conductorId == null) return;

    _backgroundModeEnabled =
        await ConductorBackgroundSessionService.isBackgroundModeEnabled(
          conductorId,
        );

    if (mounted) {
      _safeSetState(() {});
    }
  }

  Future<void> _forceOfflineIfUnexpectedTermination() async {
    final conductorId = _conductorUserId;
    if (conductorId == null) return;

    final shouldForceOffline =
        await ConductorBackgroundSessionService.consumeUnexpectedOnlineSession(
          conductorId,
        );
    if (!shouldForceOffline) return;

    debugPrint(
      '⚠️ Sesión previa cerrada abruptamente. Forzando desconexión segura...',
    );

    try {
      await ConductorService.actualizarDisponibilidad(
        conductorId: conductorId,
        disponible: false,
        latitud: _currentPosition?.latitude,
        longitud: _currentPosition?.longitude,
      );
    } catch (e) {
      debugPrint('❌ No se pudo forzar offline tras cierre abrupto: $e');
    }

    if (!_isDisposed && mounted) {
      _safeSetState(() => _isOnline = false);
    }
  }

  Future<void> _promptBackgroundModeIfNeeded() async {
    final conductorId = _conductorUserId;
    if (conductorId == null || _isDisposed || !mounted) return;

    final alreadyPrompted =
        await ConductorBackgroundSessionService.wasBackgroundPrompted(
          conductorId,
        );
    if (alreadyPrompted) {
      _backgroundModeEnabled =
          await ConductorBackgroundSessionService.isBackgroundModeEnabled(
            conductorId,
          );
      return;
    }

    final enableBackground = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.wifi_tethering, color: Color(0xFF4CAF50), size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text(
                'Mantener conexión activa',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¿Para qué se usa?',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            SizedBox(height: 4),
            Text(
              'Cuando estés en línea y minimices la app, Viax mantendrá '
              'tu conexión activa para que puedas recibir nuevas solicitudes '
              'de viaje sin necesidad de tener la app abierta.',
              style: TextStyle(fontSize: 13.5, height: 1.4),
            ),
            SizedBox(height: 12),
            Text(
              '¿Cómo funciona?',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            SizedBox(height: 4),
            Text(
              'Verás una pequeña notificación permanente indicando que Viax '
              'está activo. Esto te permite seguir recibiendo viajes mientras '
              'usas otras apps o tu teléfono está en reposo.',
              style: TextStyle(fontSize: 13.5, height: 1.4),
            ),
            SizedBox(height: 12),
            Text(
              'Esta función es opcional. Si no la activas, solo recibirás '
              'solicitudes mientras la app esté abierta en pantalla.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF757575), height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Ahora no'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4CAF50),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Habilitar'),
          ),
        ],
      ),
    );

    final enabled = enableBackground == true;
    await ConductorBackgroundSessionService.setBackgroundModeEnabled(
      conductorId,
      enabled,
    );
    await ConductorBackgroundSessionService.markBackgroundPrompted(conductorId);
    _backgroundModeEnabled = enabled;

    if (enabled && mounted) {
      await ActiveTripNavigationService().requestSystemOverlayPermission(context);
    }
  }

  int? _extractRequestId(Map<String, dynamic> request) {
    final raw = request['id'] ?? request['solicitud_id'] ?? request['request_id'];
    if (raw is int) return raw;
    if (raw is String) return int.tryParse(raw);
    if (raw is num) return raw.toInt();
    return null;
  }

  Future<void> _showTripRequestBackgroundNotification(
    Map<String, dynamic> request,
    int totalRequests,
  ) async {
    final requestId = _extractRequestId(request);
    if (requestId != null && _backgroundNotifiedRequestIds.contains(requestId)) {
      return;
    }

    final clienteNombre =
        request['cliente_nombre']?.toString().trim().isNotEmpty == true
        ? request['cliente_nombre'].toString().trim()
        : 'Pasajero';
    final origen = request['direccion_origen']?.toString() ??
        request['origen']?.toString() ??
        'Ubicación no disponible';

    final title = totalRequests > 1
        ? 'Tienes $totalRequests nuevas solicitudes'
        : 'Nueva solicitud de viaje';
    final body = totalRequests > 1
        ? '$clienteNombre solicita viaje desde $origen'
        : '$clienteNombre solicita viaje desde $origen';

    await LocalNotificationService.showTripRequestNotification(
      title: title,
      body: body,
      payload: requestId?.toString(),
      notificationId: requestId,
    );

    if (requestId != null) {
      _backgroundNotifiedRequestIds.add(requestId);
    }
  }

  Future<void> _forceOfflineNow({String reason = ''}) async {
    if (!_isOnline) return;

    final conductorId = _conductorUserId;
    if (conductorId == null) return;

    TripRequestSearchService.stopSearching();

    try {
      await ConductorService.actualizarDisponibilidad(
        conductorId: conductorId,
        disponible: false,
        latitud: _currentPosition?.latitude,
        longitud: _currentPosition?.longitude,
      );
      await ConductorBackgroundSessionService.setOnlineSession(conductorId, false);
      debugPrint('🛑 Conductor forzado offline (${reason.isEmpty ? 'sin razón' : reason})');
    } catch (e) {
      debugPrint('❌ Error forzando offline: $e');
    }

    if (!_isDisposed && mounted) {
      _safeSetState(() {
        _isOnline = false;
        _isSearchingRequests = false;
      });
    }
  }

  void _bindDriverRealtimeOffers() {
    final conductorId = _conductorUserId;
    if (conductorId == null) return;

    _driverRealtimeStreamSub?.cancel();
    _driverRealtimeSub?.cancel();

    _driverRealtimeSub = RealtimeService.instance.subscribeToDriver(conductorId);
    if (_driverRealtimeSub?.isWebSocketBacked != true) {
      return;
    }

    _driverRealtimeStreamSub = _driverRealtimeSub!.stream.listen(
      _handleDriverRealtimeEvent,
      onError: (error) {
        debugPrint('❌ Error realtime conductor: $error');
      },
    );
  }

  void _handleDriverRealtimeEvent(RealtimeEvent event) {
    if (event.type != 'request.new') {
      return;
    }

    unawaited(_openRealtimeOfferedRequest(event.payload));
  }

  // Resolver la oferta dirigida evita depender solo del polling legacy.
  Future<void> _openRealtimeOfferedRequest(Map<String, dynamic> payload) async {
    if (_isDisposed || !mounted || !_isOnline || _isOpeningIncomingRequest) {
      return;
    }

    if ((ModalRoute.of(context)?.isCurrent ?? true) == false) {
      return;
    }

    final conductorId = _conductorUserId;
    final currentPosition = _currentPosition;
    final payloadDriverId = _extractRequestId({
      'id': payload['driver_id'],
    });
    final requestId = _extractRequestId({
      'id': payload['request_id'] ?? payload['trip_id'],
    });

    if (conductorId == null || currentPosition == null || requestId == null) {
      return;
    }

    if (payloadDriverId != null && payloadDriverId != conductorId) {
      return;
    }

    _isOpeningIncomingRequest = true;
    try {
      final request = await TripRequestSearchService.fetchRequestById(
        conductorId: conductorId,
        currentLat: currentPosition.latitude,
        currentLng: currentPosition.longitude,
        requestId: requestId,
      );

      if (!mounted || _isDisposed || request == null) {
        return;
      }

      if (!_isAppInForeground) {
        if (_backgroundModeEnabled) {
          await _showTripRequestBackgroundNotification(request, 1);
        }
        return;
      }

      _onRequestsFound([request]);
    } catch (e) {
      debugPrint('❌ Error resolviendo oferta realtime: $e');
    } finally {
      _isOpeningIncomingRequest = false;
    }
  }

  void _startNotificationPolling() {
    _notificationTimer?.cancel();
    _notificationTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadUnreadNotifications(),
    );
  }

  void _openNotifications() {
    final userId = _conductorUserId;
    if (userId == null) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(
          userId: userId,
          currentUser: widget.conductorUser,
          userType: 'conductor',
        ),
      ),
    ).then((_) => _loadUnreadNotifications());
  }

  Future<void> _loadCompanyInfo() async {
    if (!mounted || _isDisposed || _isLoadingCompanyInfo) return;
    _isLoadingCompanyInfo = true;
    try {
      var empresaId = int.tryParse(widget.conductorUser['empresa_id']?.toString() ?? '');
      if (empresaId == null || empresaId <= 0) {
        final conductorId = _conductorUserId;
        if (conductorId == null) return;
        // Recuperar la vinculación actual si la sesión aún no contiene la empresa.
        final result = await UserService.getDriverProfile(userId: conductorId);
        final profile = result?['profile'];
        if (profile is Map) {
          empresaId = int.tryParse(profile['empresa_id']?.toString() ?? '');
        }
      }
      if (empresaId != null && empresaId > 0) {
        final info = await ConductorProfileService.getCompanyDetails(empresaId);
        if (info != null && mounted) {
          _safeSetState(() {
            _companyInfo = info;
          });
        }
      }
    } catch (e) {
      debugPrint('No se pudieron cargar los datos de la empresa.');
    } finally {
      _isLoadingCompanyInfo = false;
    }
  }

  /// Verifica si el conductor ha visto el onboarding
  Future<void> _checkDriverOnboarding() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final bool onboardingSeen =
          prefs.getBool('driver_onboarding_seen_v1') ?? false;

      if (!onboardingSeen && mounted) {
        debugPrint('🆕 Nuevo conductor detectado, mostrando onboarding...');
        // Mostrar onboarding encima el home
        await Navigator.of(context).push(
          PageRouteBuilder(
            pageBuilder: (context, animation, secondaryAnimation) =>
                const DriverOnboardingScreen(),
            transitionsBuilder:
                (context, animation, secondaryAnimation, child) {
                  const begin = Offset(0.0, 1.0);
                  const end = Offset.zero;
                  const curve = Curves.easeOutQuart;
                  var tween = Tween(
                    begin: begin,
                    end: end,
                  ).chain(CurveTween(curve: curve));
                  var offsetAnimation = animation.drive(tween);
                  return SlideTransition(
                    position: offsetAnimation,
                    child: child,
                  );
                },
            transitionDuration: const Duration(milliseconds: 600),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error verificando onboarding: $e');
    }
  }

  /// Verifica si el conductor tiene una disputa activa
  Future<void> _checkActiveDispute() async {
    try {
      final conductorId = widget.conductorUser['id'];
      if (conductorId == null) return;

      debugPrint('🔍 Verificando disputa activa para conductor $conductorId');

      final result = await DisputeService().checkDisputeStatus(conductorId);

      if (result.tieneDisputa && result.disputa != null && mounted) {
        debugPrint('⚠️ ¡Disputa activa encontrada! ID: ${result.disputa!.id}');
        _safeSetState(() {
          _activeDispute = result.disputa;
        });

        // Mostrar overlay de disputa después de que el widget esté construido
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showDisputeAlert();
          }
        });
      } else {
        debugPrint('✅ No hay disputas activas');
      }
    } catch (e) {
      debugPrint('❌ Error verificando disputa: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
        _isAppInForeground = false;
        if (!_isOnline || !_backgroundModeEnabled) {
          _stopSearchingRequests();
        }
        debugPrint('⏸️ App pausada');
        break;

      case AppLifecycleState.detached:
        _isAppInForeground = false;
        unawaited(_forceOfflineNow(reason: 'app_detached'));
        debugPrint('🔌 App desconectada');
        break;

      case AppLifecycleState.resumed:
        _isAppInForeground = true;
        if (_onboardingFinished && !_entryVerificationShown && !_isOnline) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && ModalRoute.of(context)?.isCurrent == true) {
              unawaited(_ensureDriverVerification(onEntry: true));
            }
          });
        }
        unawaited(_loadCompanyInfo());
        _backgroundNotifiedRequestIds.clear();
        debugPrint('✅ App en foreground');
        // Actualizar posición del mapa si es necesario
        if (_currentPosition != null && mounted) {
          _centerMapOnLocation(_currentPosition!);
          _syncOnlineStateFromBackend();
          if (_isOnline && !_isSearchingRequests) {
            _startSearchingRequests();
          }
        }
        break;

      case AppLifecycleState.hidden:
        _isAppInForeground = false;
        if (!_isOnline || !_backgroundModeEnabled) {
          _stopSearchingRequests();
        }
        debugPrint('👁️ App oculta');
        break;
    }
  }

  void _initializeAnimations() {
    // Animación de pulso suave para indicador online
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _connectionController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    // Animación de fade para elementos UI
    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _fadeController, curve: Curves.easeOut));

    // Animación de slide para panel inferior
    _slideController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.3), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
        );

    // Iniciar animaciones de entrada
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        _fadeController.forward();
        _slideController.forward();
      }
    });
  }

  Future<void> _requestLocationPermission() async {
    try {
      geo.LocationPermission permission =
          await geo.Geolocator.checkPermission();

      if (permission == geo.LocationPermission.denied) {
        permission = await geo.Geolocator.requestPermission();
      }

      if (permission == geo.LocationPermission.deniedForever) {
        _showPermissionDeniedDialog();
        _safeSetState(() => _isLoadingLocation = false);
        return;
      }

      if (permission == geo.LocationPermission.whileInUse ||
          permission == geo.LocationPermission.always) {
        await _getCurrentLocation();
      }
    } catch (e) {
      debugPrint('Error al solicitar permisos de ubicación: $e');
      _safeSetState(() => _isLoadingLocation = false);
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      final position = await geo.Geolocator.getCurrentPosition(
        desiredAccuracy: geo.LocationAccuracy.high,
      );

      final countryValidation =
          await CountryAvailabilityService.validateColombiaOnly(
        position: LatLng(position.latitude, position.longitude),
      );

      if (_isDisposed) return;

      _safeSetState(() {
        _currentPosition = position;
        _isLoadingLocation = false;
        _countryRestricted = !countryValidation.isAllowed;
        _detectedCountry = countryValidation.detectedCountry;
      });

      if (!countryValidation.isAllowed) {
        await _forceOfflineNow(reason: 'outside_colombia');
        _showCountryRestrictionDialog();
        return;
      }

      // Centrar mapa en la ubicación actual
      _centerMapOnLocation(position);

      // Iniciar seguimiento de ubicación en tiempo real
      _startLocationTracking();

      // Cargar zonas de demanda inmediatamente (para mostrar antes de conectarse)
      _startDemandZonesUpdates();

      // Si la app se cerró abruptamente estando online, forzar offline al reiniciar
      await _forceOfflineIfUnexpectedTermination();

      // Restaurar estado online persistido en backend cuando Home se reconstruye
      await _syncOnlineStateFromBackend();
    } catch (e) {
      debugPrint('Error al obtener ubicación: $e');
      _safeSetState(() => _isLoadingLocation = false);
    }
  }

  Future<void> _syncOnlineStateFromBackend() async {
    try {
      if (_isDisposed || !mounted) return;

      final conductorId = int.tryParse(widget.conductorUser['id'].toString());
      if (conductorId == null) return;

      final info = await ConductorService.getConductorInfo(conductorId);
      final conductorData = info?['conductor'] as Map<String, dynamic>?;
      final rawDisponible =
          conductorData?['disponible'] ?? info?['disponible'] ?? info?['data']?['disponible'];

      final isDisponible =
          rawDisponible == true || rawDisponible == 1 || rawDisponible == '1';

      if (!isDisponible) return;

      _safeSetState(() => _isOnline = true);
      _connectionController.forward();

      if (_currentPosition == null) return;

      TripRequestSearchService.startSearching(
        conductorId: conductorId,
        currentLat: _currentPosition!.latitude,
        currentLng: _currentPosition!.longitude,
        onRequestsFound: _onRequestsFound,
        onError: _onSearchError,
      );

      unawaited(
        TripRequestSearchService.updateLocation(
          conductorId: conductorId,
          latitude: _currentPosition!.latitude,
          longitude: _currentPosition!.longitude,
          heading: _currentPosition!.heading,
          timestampMsUtc: DateTime.now().toUtc().millisecondsSinceEpoch,
        ),
      );

      _safeSetState(() {
        _isSearchingRequests = true;
      });
    } catch (e) {
      debugPrint('Error sincronizando estado online: $e');
    }
  }

  void _centerMapOnLocation(geo.Position position) {
    if (!_isMapReady) {
      _pendingCenterPosition = position;
      return;
    }

    try {
      _mapController.move(LatLng(position.latitude, position.longitude), 16.0);
      _pendingCenterPosition = null;
      _pendingCenterRetryTimer?.cancel();
    } catch (e) {
      debugPrint('Error al centrar mapa: $e');
      _pendingCenterPosition = position;
      _pendingCenterRetryTimer?.cancel();
      _pendingCenterRetryTimer = Timer(const Duration(milliseconds: 350), () {
        if (_isDisposed || !mounted || !_isMapReady || _pendingCenterPosition == null) {
          return;
        }
        _centerMapOnLocation(_pendingCenterPosition!);
      });
    }
  }

  void _startLocationTracking() {
    final locationSettings = geo.LocationSettings(
      accuracy: geo.LocationAccuracy.high,
      distanceFilter: 10, // Actualizar cada 10 metros
    );

    _positionStream =
        geo.Geolocator.getPositionStream(
          locationSettings: locationSettings,
        ).listen(
          (geo.Position position) {
            _safeSetState(() => _currentPosition = position);

            if (_isOnline) {
              TripRequestSearchService.updateSearchLocation(
                latitude: position.latitude,
                longitude: position.longitude,
              );

              final conductorId = _conductorUserId;
              if (conductorId != null) {
                unawaited(
                  TripRequestSearchService.updateLocation(
                    conductorId: conductorId,
                    latitude: position.latitude,
                    longitude: position.longitude,
                    heading: position.heading,
                    timestampMsUtc: DateTime.now().toUtc().millisecondsSinceEpoch,
                  ),
                );
              }
            }

            DemandZoneService.updateLocation(
              latitude: position.latitude,
              longitude: position.longitude,
              onZonesUpdated: _onDemandZonesUpdated,
              onError: _onDemandZonesError,
            );

            // Actualizar mapa con debounce
            _debouncedUpdateMapLocation(position);
          },
          onError: (error) {
            debugPrint('❌ Error en stream de ubicación: $error');
          },
        );
  }

  void _debouncedUpdateMapLocation(geo.Position position) {
    // Solo actualizar si el mapa está listo y la app está en foreground
    if (!_isMapReady || !mounted) return;

    _centerMapOnLocation(position);
  }

  void _startSearchingRequests() {
    if (_currentPosition == null || _isDisposed) {
      debugPrint('❌ No hay ubicación actual para buscar solicitudes');
      return;
    }

    final conductorId = _conductorUserId;
    if (conductorId == null) {
      debugPrint('❌ No se pudo resolver conductorId para buscar solicitudes');
      return;
    }

    _safeSetState(() {
      _isSearchingRequests = true;
    });

    TripRequestSearchService.startSearching(
      conductorId: conductorId,
      currentLat: _currentPosition!.latitude,
      currentLng: _currentPosition!.longitude,
      onRequestsFound: _onRequestsFound,
      onError: _onSearchError,
    );
  }

  void _stopSearchingRequests() {
    TripRequestSearchService.stopSearching();

    _safeSetState(() {
      _isSearchingRequests = false;
    });
  }

  void _onRequestsFound(List<Map<String, dynamic>> requests) {
    if (_isDisposed || !mounted || !_isOnline) return;

    if (!_isAppInForeground) {
      if (_backgroundModeEnabled && requests.isNotEmpty) {
        unawaited(
          _showTripRequestBackgroundNotification(requests.first, requests.length),
        );
      }
      return;
    }

    if (requests.isNotEmpty) {
      // Hay solicitudes disponibles - mostrar LA PRIMERA solicitud
      debugPrint(
        '🎯 ${requests.length} solicitudes encontradas! Mostrando la primera...',
      );

      // Detener búsqueda temporalmente
      _stopSearchingRequests();

      final conductorId = _conductorUserId;
      if (conductorId == null) {
        debugPrint('❌ No se pudo abrir solicitud: conductorId inválido');
        return;
      }

      final firstRequest = requests.first;
      final requestView = TripRequestView.fromMap(firstRequest);
      final initialLocation = (_currentPosition != null)
          ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
          : null;
      final Future<MapboxRoute?>? preloadedRouteFuture = initialLocation == null
          ? null
          : MapboxService.getRoute(
              waypoints: [initialLocation, requestView.origen],
            );

      // Navegar a pantalla de solicitud con LA PRIMERA solicitud únicamente
      // Lógica tipo Uber/InDrive: muestra una a la vez
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ConductorSearchingPassengersScreen(
            conductorId: conductorId,
            conductorNombre:
                widget.conductorUser['nombre']?.toString() ?? 'Conductor',
            tipoVehiculo:
                widget.conductorUser['tipo_vehiculo']?.toString() ?? 'Sedan',
            solicitud: firstRequest, // SOLO LA PRIMERA solicitud
            initialDriverLocation: initialLocation,
            preloadedRouteFuture: preloadedRouteFuture,
          ),
        ),
      ).then((result) {
        // Cuando regresa de la pantalla de solicitud
        // SIEMPRE vuelve al home después de aceptar/rechazar
        if (!_isDisposed && mounted && _isOnline) {
          // Reiniciar búsqueda para encontrar la siguiente solicitud
          debugPrint('🔄 Reiniciando búsqueda de solicitudes...');
          _startSearchingRequests();
        }
      });
    } else {
      // No hay solicitudes, continuar buscando.
    }
  }

  void _onSearchError(String error) {
    if (_isDisposed || !mounted) return;

    debugPrint('❌ Error en búsqueda: $error');
  }

  // ========== MÉTODOS DE ZONAS DE DEMANDA ==========

  /// Iniciar actualizaciones de zonas de demanda
  void _startDemandZonesUpdates() {
    if (_currentPosition == null) {
      debugPrint('❌ No hay ubicación para cargar zonas de demanda');
      return;
    }

    debugPrint('🔥 Iniciando carga de zonas de demanda...');

    DemandZoneService.startAutoRefresh(
      latitude: _currentPosition!.latitude,
      longitude: _currentPosition!.longitude,
      onZonesUpdated: _onDemandZonesUpdated,
      onError: _onDemandZonesError,
    );
  }

  void _onDemandZonesUpdated(List<DemandZone> zones) {
    if (_isDisposed || !mounted) return;

    _safeSetState(() {
      _demandZones = zones;
    });
    debugPrint('🔥 ${zones.length} zonas de demanda actualizadas');
  }

  void _onDemandZonesError(String error) {
    debugPrint('❌ Error al obtener zonas de demanda: $error');
  }

  /// Manejar tap en zona de demanda
  void _onDemandZoneTap(DemandZone zone) {
    _safeSetState(() {
      _selectedZone = zone;
    });

    // Mostrar información de la zona
    HapticFeedback.selectionClick();
    debugPrint('📍 Zona seleccionada: ${zone.demandLabel} - ${zone.surgeText}');
  }

  /// Cerrar información de zona seleccionada
  void _closeZoneInfo() {
    _safeSetState(() {
      _selectedZone = null;
    });
  }

  /// Navegar a una zona de demanda
  void _navigateToZone(DemandZone zone) {
    _mapController.move(LatLng(zone.centerLat, zone.centerLng), 16.0);
    _closeZoneInfo();
    HapticFeedback.mediumImpact();
  }

  /// Toggle de visualización de zonas de demanda
  void _toggleDemandZonesVisibility() {
    _safeSetState(() {
      _showDemandZones = !_showDemandZones;
    });
    HapticFeedback.lightImpact();
  }

  /// Toggle de leyenda de zonas de demanda
  void _toggleDemandLegend() {
    _safeSetState(() {
      _showDemandLegend = !_showDemandLegend;
    });
  }

  void _showPermissionDeniedDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permiso de ubicación requerido'),
        content: const Text(
          'La aplicación necesita acceso a tu ubicación para funcionar correctamente. '
          'Por favor, habilita los permisos de ubicación en la configuración.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              geo.Geolocator.openAppSettings();
            },
            child: const Text('Abrir configuración'),
          ),
        ],
      ),
    );
  }

  /// Informa los pasos pendientes antes de intentar activar la disponibilidad.
  Future<bool> _ensureDriverVerification({bool onEntry = false}) async {
    final conductorId = _conductorUserId;
    if (conductorId == null || _checkingVerification || !mounted) return false;
    _checkingVerification = true;
    try {
      final profile = await ConductorProfileService.getProfile(conductorId);
      if (!mounted || _isDisposed) return false;
      if (profile == null) {
        if (!onEntry) {
          _showStatusSnackbar('No pudimos consultar tu perfil. Intenta de nuevo.', Colors.red);
        }
        return false;
      }

      final missing = profile.documentosPendientes;
      final approved = profile.aprobado &&
          profile.estadoVerificacion == VerificationStatus.aprobado;
      final incomplete = missing.isNotEmpty || (!approved && !profile.isProfileComplete);
      if (onEntry && approved && !incomplete) _entryVerificationShown = true;
      if (!incomplete && approved) return true;

      final inReview = !incomplete &&
          profile.estadoVerificacion == VerificationStatus.enRevision;
      final rejected = profile.estadoVerificacion == VerificationStatus.rechazado;
      if (onEntry && (inReview || !_isAppInForeground ||
          ModalRoute.of(context)?.isCurrent != true)) {
        if (inReview) _entryVerificationShown = true;
        return false;
      }
      _entryVerificationShown = true;

      final title = incomplete
          ? 'Completa tu perfil'
          : inReview
              ? 'Perfil en revisión'
              : rejected
                  ? 'Revisa tu perfil'
                  : 'Envía tu solicitud';
      final message = incomplete
          ? 'Completa o actualiza tus datos y documentos para poder trabajar.'
          : inReview
              ? 'Tu solicitud está en revisión. Podrás conectarte cuando sea aprobada.'
              : rejected
                  ? 'Revisa las correcciones indicadas antes de enviar tu perfil nuevamente.'
                  : 'Tu perfil está completo. Envía la solicitud para que revisen tus documentos.';
      final action = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(message),
              if (missing.isNotEmpty) ...[
                const SizedBox(height: 12),
                ...missing.map((item) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• $item'),
                )),
              ],
              if (rejected && profile.motivoRechazo?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 12),
                Text('Motivo de la revisión: ${profile.motivoRechazo}'),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryDark,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(
                !incomplete && !inReview && !rejected ? 'submit' : 'profile',
              ),
              child: Text(!incomplete && !inReview && !rejected
                  ? 'Enviar solicitud'
                  : incomplete ? 'Completar perfil' : 'Ver perfil'),
            ),
          ],
        ),
      );
      if (!mounted) return false;
      if (action == 'profile') {
        await Navigator.of(context).pushNamed(
          RouteNames.conductorProfile,
          arguments: {...widget.conductorUser, 'id': conductorId},
        );
      } else if (action == 'submit') {
        final result = await ConductorProfileService.submitForVerification(conductorId);
        if (mounted) {
          _showStatusSnackbar(
            result['message']?.toString() ?? 'No pudimos enviar la solicitud.',
            result['success'] == true ? AppColors.success : Colors.red,
          );
        }
      }
      return false;
    } on ConductorProfileSessionException {
      if (mounted && !onEntry) {
        _showStatusSnackbar('Tu sesión venció. Inicia sesión nuevamente.', Colors.red);
      }
      return false;
    } catch (_) {
      if (mounted && !onEntry) {
        _showStatusSnackbar('No pudimos consultar tu perfil. Intenta de nuevo.', Colors.red);
      }
      return false;
    } finally {
      _checkingVerification = false;
    }
  }

  void _toggleOnlineStatus() async {
    final conductorId = _conductorUserId;
    if (conductorId == null) {
      _showStatusSnackbar('No se pudo identificar el conductor.', Colors.red);
      return;
    }
    
    if (!_isOnline) {
      if (!await _ensureDriverVerification() || !mounted) return;
      if (_currentPosition == null) {
        await _getCurrentLocation();
      }
      if (_isOnline) {
        return;
      }
      if (_currentPosition == null) {
        _showStatusSnackbar(
          'Necesitamos tu ubicación para conectarte.',
          Colors.red,
        );
        return;
      }

      await _promptBackgroundModeIfNeeded();
      if (!mounted) return;

      // Verificar si hay viaje activo antes de conectar
      // 1. Verificación local (más rápida y fiable si la app sigue vivía)
      if (TripTrackingService().isTracking) {
         showActiveTripAlert(context, isConductor: true, userId: conductorId);
         return;
      }

      // 2. Verificación remota
      try {
        final activeTrips = await ConductorService.getViajesActivos(conductorId);
        if (activeTrips.isNotEmpty) {
          if (!mounted) return;
          showActiveTripAlert(context, isConductor: true, userId: conductorId);
          return;
        }
      } catch (e) {
        debugPrint('Error checking active trips: $e');
      }

      // Conectarse: Actualizar en backend y luego iniciar búsqueda
      try {
        // Primero actualizar en el backend
        final success = await ConductorService.actualizarDisponibilidad(
          conductorId: conductorId,
          disponible: true,
          latitud: _currentPosition?.latitude,
          longitud: _currentPosition?.longitude,
        );
        
        if (!success) {
          _showStatusSnackbar('Error al conectarse. Intenta de nuevo.', Colors.red);
          return;
        }
        
        _safeSetState(() => _isOnline = true);
        _connectionController.forward();
        HapticFeedback.mediumImpact();
        await ConductorBackgroundSessionService.setOnlineSession(conductorId, true);

        // Limpiar caché de solicitudes procesadas (para permitir ver solicitudes que antes rechazó)
        TripRequestSearchService.clearProcessedRequests();

        // Iniciar búsqueda continua de solicitudes
        _startSearchingRequests();

        // Publicar ubicación inicial inmediatamente para entrar al matching.
        unawaited(
          TripRequestSearchService.updateLocation(
            conductorId: conductorId,
            latitude: _currentPosition!.latitude,
            longitude: _currentPosition!.longitude,
            heading: _currentPosition!.heading,
            timestampMsUtc: DateTime.now().toUtc().millisecondsSinceEpoch,
          ),
        );

        // Refrescar zonas de demanda al conectarse
        _startDemandZonesUpdates();

        _showStatusSnackbar(
          '¡Conectado! Buscando pasajeros...',
          AppColors.success,
        );
      } catch (e) {
        debugPrint('❌ Error al conectarse: $e');
        if (e is AppNetworkException && (e.statusCode == 409 || e.statusCode == 403)) {
          if (!await _ensureDriverVerification() || !mounted) return;
        }
        _showStatusSnackbar(
          e is AppNetworkException
              ? e.userMessage
              : 'No se pudo cambiar la disponibilidad. Intenta de nuevo.',
          Colors.red,
          openProfile: e is AppNetworkException && e.statusCode == 409,
        );
      }
    } else {
      // Verificar si hay viaje activo antes de desconectar
      // 1. Verificación local
      if (TripTrackingService().isTracking) {
         showActiveTripAlert(context, isConductor: true, userId: conductorId);
         return;
      }

      // 2. Verificación remota
      try {
        final activeTrips = await ConductorService.getViajesActivos(conductorId);
        if (activeTrips.isNotEmpty) {
          if (!mounted) return;
          showActiveTripAlert(context, isConductor: true, userId: conductorId);
          return;
        }
      } catch (e) {
        debugPrint('Error checking active trips: $e');
      }

      // Desconectarse: Actualizar en backend y detener búsqueda
      try {
        // Primero actualizar en el backend
        final success = await ConductorService.actualizarDisponibilidad(
          conductorId: conductorId,
          disponible: false,
          latitud: _currentPosition?.latitude,
          longitud: _currentPosition?.longitude,
        );
        
        if (!success) {
          _showStatusSnackbar('Error al desconectarse. Intenta de nuevo.', Colors.red);
          return;
        }
        
        _safeSetState(() => _isOnline = false);
        _connectionController.reverse();
        HapticFeedback.lightImpact();
        await ConductorBackgroundSessionService.setOnlineSession(
          conductorId,
          false,
        );

        // Detener búsqueda de solicitudes
        _stopSearchingRequests();

        // Las zonas de demanda siguen visibles cuando está offline para consistencia
        // No detenemos DemandZoneService.stopAutoRefresh() aquí

        // Limpiar caché de solicitudes procesadas
        TripRequestSearchService.clearProcessedRequests();

        _showStatusSnackbar('Estás fuera de línea', Colors.grey);
      } catch (e) {
        debugPrint('❌ Error al desconectarse: $e');
        _showStatusSnackbar(
          e is AppNetworkException
              ? e.userMessage
              : 'No se pudo cambiar la disponibilidad. Intenta de nuevo.',
          Colors.red,
          openProfile: e is AppNetworkException && e.statusCode == 409,
        );
      }
    }
  }

  void _showStatusSnackbar(String message, Color color, {bool openProfile = false}) {
    if (!mounted || _isDisposed) return;
    GlobalOverlayMessage.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              color == Colors.red ? Icons.cancel : Icons.check_circle,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: Duration(seconds: openProfile ? 8 : color == Colors.red ? 4 : 2),
        action: openProfile
            ? SnackBarAction(
                label: 'Ver perfil',
                textColor: Colors.white,
                onPressed: () {
                  if (!mounted) return;
                  Navigator.of(context).pushNamed(
                    RouteNames.conductorProfile,
                    arguments: widget.conductorUser,
                  );
                },
              )
            : null,
      ),
    );
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _driverRealtimeStreamSub?.cancel();
    _driverRealtimeSub?.cancel();
    _pulseController.dispose();
    _connectionController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _positionStream?.cancel();
    _notificationTimer?.cancel();
    _pendingCenterRetryTimer?.cancel();
    _mapController.dispose();

    // Detener búsqueda si está activa
    _stopSearchingRequests();

    // Detener actualización de zonas de demanda
    DemandZoneService.stopAutoRefresh();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_countryRestricted) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return Scaffold(
        body: Container(
          color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkCard : Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.public_off_rounded,
                  size: 34,
                  color: AppColors.error,
                ),
                const SizedBox(height: 10),
                const Text(
                  'App disponible solo en Colombia',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Muy pronto estará disponible en otros países.'
                  '${_detectedCountry != null ? '\n\nUbicación detectada: $_detectedCountry' : ''}',
                  style: TextStyle(
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      extendBodyBehindAppBar: true,
      appBar: _buildAppBar(),
      drawer: ConductorDrawer(conductorUser: widget.conductorUser),
      body: Stack(
        children: [
          // Mapa de fondo
          _buildMap(),

          // Overlay con controles
          _buildOverlay(),
        ],
      ),
    );
  }

  void _showCountryRestrictionDialog() {
    if (!mounted || _isDisposed) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Servicio no disponible'),
        content: Text(
          'Esta app solo está disponible en Colombia por el momento. '
          'Muy pronto estará disponible en otros países.'
          '${_detectedCountry != null ? '\n\nUbicación detectada: $_detectedCountry' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  // Obtener nombre del conductor
  String get _conductorName {
    final nombre = widget.conductorUser['nombre']?.toString() ?? '';
    if (nombre.isNotEmpty) {
      // Obtener solo el primer nombre
      final parts = nombre.split(' ');
      return parts.first;
    }
    return 'Conductor';
  }

  PreferredSizeWidget _buildAppBar() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return PreferredSize(
      preferredSize: const Size.fromHeight(100),
      child: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.transparent,
        elevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        ),
        flexibleSpace: SafeArea(
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  // Contenedor principal con efecto glass
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(50),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(
                          height: 56,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: (isDark
                                ? Colors.white.withValues(alpha: 0.1)
                                : Colors.white.withValues(alpha: 0.7)),
                            borderRadius: BorderRadius.circular(50),
                            border: Border.all(
                              color: (isDark
                                  ? Colors.white.withValues(alpha: 0.2)
                                  : Colors.white.withValues(alpha: 0.5)),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              // Mostrar el logo de la empresa vinculada.
                              CompanyLogo(
                                logoKey: _companyInfo?['logo_url'] ?? _companyInfo?['logo'],
                                nombreEmpresa: _companyInfo?['nombre']?.toString() ??
                                    widget.conductorUser['empresa_nombre']?.toString() ?? '',
                                size: 44,
                                fontSize: 18,
                              ),
                              const SizedBox(width: 10),
                              // Saludo con nombre del conductor
                                Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (_companyInfo != null) ...[
                                      Text(
                                        _conductorName,
                                        style: TextStyle(
                                          color: isDark ? Colors.white70 : Colors.black54,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        _companyInfo!['nombre'] ?? 'Mi Empresa',
                                        style: TextStyle(
                                          color: isDark ? Colors.white : Colors.black87,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          letterSpacing: -0.3,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ] else ...[
                                      Text(
                                      'Hola,',
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white70
                                            : Colors.black54,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      _conductorName,
                                      style: TextStyle(
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: -0.3,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                    ),
                                    ],
                                  ],
                                ),
                              ),
                              // Indicador de estado inline
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _isOnline
                                      ? AppColors.success.withValues(
                                          alpha: 0.15,
                                        )
                                      : Colors.grey.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: _isOnline
                                            ? AppColors.success
                                            : Colors.grey,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _isOnline ? 'Online' : 'Offline',
                                      style: TextStyle(
                                        color: _isOnline
                                            ? AppColors.success
                                            : Colors.grey,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  NotificationBadge(
                    count: _unreadNotifications,
                    isDark: isDark,
                    onTap: _openNotifications,
                  ),
                  const SizedBox(width: 10),
                  // Botón de menú con efecto glass
                  ClipRRect(
                    borderRadius: BorderRadius.circular(50),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: (isDark
                              ? Colors.white.withValues(alpha: 0.1)
                              : Colors.white.withValues(alpha: 0.7)),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: (isDark
                                ? Colors.white.withValues(alpha: 0.2)
                                : Colors.white.withValues(alpha: 0.5)),
                            width: 1,
                          ),
                        ),
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          icon: Icon(
                            Icons.menu_rounded,
                            color: isDark ? Colors.white : Colors.grey[800],
                            size: 22,
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            _scaffoldKey.currentState?.openDrawer();
                          },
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

  Widget _buildMap() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Si no hay ubicación, mostrar shimmer de mapa como en cliente pasajero
    if (_isLoadingLocation) {
      return const MapLoadingShimmer();
    }

    // Si no hay posición, mostrar error
    if (_currentPosition == null) {
      return Container(
        color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.location_off_rounded,
                size: 64,
                color: Colors.grey[400],
              ),
              const SizedBox(height: 16),
              Text(
                'No se pudo obtener tu ubicación',
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _requestLocationPermission,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }

    // Mapa con flutter_map
    return MapRetryWrapper(
      isDark: isDark,
      builder: ({required mapKey, required onMapReady, required onTileError}) => FlutterMap(
        key: mapKey,
        mapController: _mapController,
        options: MapOptions(
          initialCenter: LatLng(
            _currentPosition!.latitude,
            _currentPosition!.longitude,
          ),
          initialZoom: 16.0,
          minZoom: 3.0,
          maxZoom: 18.0,
          onMapReady: () {
            onMapReady();
            _isMapReady = true;
            debugPrint('✅ Mapa listo');
            if (_currentPosition != null) {
              _centerMapOnLocation(_currentPosition!);
            }
          },
        ),
        children: [
          // Capa de tiles de Mapbox
          TileLayer(
            urlTemplate: MapboxService.getTileUrl(isDarkMode: isDark),
            userAgentPackageName: 'com.viax.app',
            errorTileCallback: (tile, error, stackTrace) => onTileError(error, stackTrace),
          ),

        // ========== ZONAS DE DEMANDA (SURGE PRICING) ==========
        // Mostrar siempre que haya zonas (también cuando está offline para planificación)
        if (_showDemandZones && _demandZones.isNotEmpty)
          DemandZonesOverlay(
            zones: _demandZones,
            showLabels: true,
            animate: true,
            onZoneTap: _onDemandZoneTap,
          ),

        // Marcador de ubicación actual con animación - MÁS GRANDE
        MarkerLayer(
          markers: [
            Marker(
              point: LatLng(
                _currentPosition!.latitude,
                _currentPosition!.longitude,
              ),
              width: 120,
              height: 120,
              child: AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (context, child) {
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      // Halo exterior animado (más grande)
                      Transform.scale(
                        scale: _pulseAnimation.value,
                        child: Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color:
                                (_isOnline
                                        ? AppColors.success
                                        : AppColors.primary)
                                    .withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      // Halo medio (más grande)
                      Container(
                        width: 70,
                        height: 70,
                        decoration: BoxDecoration(
                          color:
                              (_isOnline
                                      ? AppColors.success
                                      : AppColors.primary)
                                  .withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                        ),
                      ),
                      // Halo interno
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color:
                              (_isOnline
                                      ? AppColors.success
                                      : AppColors.primary)
                                  .withValues(alpha: 0.25),
                          shape: BoxShape.circle,
                        ),
                      ),
                      // Punto central del conductor (más grande)
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: _isOnline
                                ? [
                                    AppColors.success,
                                    AppColors.success.withGreen(160),
                                  ]
                                : [AppColors.primary, AppColors.primaryDark],
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  (_isOnline
                                          ? AppColors.success
                                          : AppColors.primary)
                                      .withValues(alpha: 0.5),
                              blurRadius: 16,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: Icon(
                          _isOnline
                              ? Icons.local_taxi
                              : Icons.navigation_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
        ],
      ),
    );
  }

  Widget _buildOverlay() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SafeArea(
      child: Stack(
        children: [
          // Contenido principal (botones y panel)
          Column(
            children: [
              const Spacer(),

              // Botón de centrar ubicación (FAB style con glass)
              _buildCenterLocationButton(),

              const SizedBox(height: 16),

              // Panel inferior con controles
              _buildBottomPanel(),
            ],
          ),

          // ========== CONTROLES DE ZONAS DE DEMANDA ==========
          // Mostrar siempre que haya zonas (también cuando está offline para consistencia)
          if (_demandZones.isNotEmpty) ...[
            // Botón para toggle de zonas y leyenda (esquina superior derecha)
            Positioned(
              top: 8,
              right: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Botón de toggle zonas
                  _buildDemandZonesToggleButton(isDark),
                  const SizedBox(height: 8),
                  // Leyenda de zonas (esquina superior derecha)
                  if (_showDemandZones)
                    DemandZoneLegend(
                      isExpanded: _showDemandLegend,
                      onToggle: _toggleDemandLegend,
                    ),
                ],
              ),
            ),
          ],

          // Tarjeta de información de zona seleccionada
          if (_selectedZone != null)
            Positioned(
              bottom: 200,
              left: 0,
              right: 0,
              child: DemandZoneInfoCard(
                zone: _selectedZone!,
                onClose: _closeZoneInfo,
                onNavigate: () => _navigateToZone(_selectedZone!),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCenterLocationButton() {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: MapFocusButton(
            tooltip: 'Centrar en mi ubicación',
            onTap: () {
              final position = _currentPosition;
              if (position == null) return;
              _centerMapOnLocation(position);
            },
          ),
        ),
      ),
    );
  }

  /// Botón para toggle de visualización de zonas de demanda
  Widget _buildDemandZonesToggleButton(bool isDark) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _toggleDemandZonesVisibility,
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _showDemandZones
                    ? Colors.orange.withValues(alpha: isDark ? 0.3 : 0.2)
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.1)
                          : Colors.white.withValues(alpha: 0.8)),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _showDemandZones
                      ? Colors.orange.withValues(alpha: 0.5)
                      : (isDark
                            ? Colors.white.withValues(alpha: 0.2)
                            : Colors.white.withValues(alpha: 0.5)),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _showDemandZones
                        ? Icons.local_fire_department
                        : Icons.local_fire_department_outlined,
                    color: _showDemandZones
                        ? Colors.orange
                        : (isDark ? Colors.white70 : Colors.grey[700]),
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Zonas',
                    style: TextStyle(
                      color: _showDemandZones
                          ? Colors.orange
                          : (isDark ? Colors.white70 : Colors.grey[700]),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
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

  Widget _buildBottomPanel() {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 40),
          decoration: BoxDecoration(
            color: (isDark ? const Color(0xFF1E1E1E) : Colors.white).withValues(
              alpha: 0.95,
            ),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 30,
                offset: const Offset(0, 10),
                spreadRadius: 2,
              ),
              BoxShadow(
                color: (isDark ? Colors.black : Colors.grey.shade300)
                    .withValues(alpha: 0.2),
                blurRadius: 10,
                offset: const Offset(0, -2),
                spreadRadius: 0,
              ),
            ],
            border: Border.all(
              color: (isDark ? Colors.white : Colors.black).withValues(
                alpha: 0.05,
              ),
              width: 1,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Estado y Estadísticas
                  _buildCompactInfoRow(theme, isDark),

                  // Divisor sutil
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Divider(
                      height: 1,
                      color: theme.dividerColor.withValues(alpha: 0.05),
                    ),
                  ),

                  // Botón de conexión animado
                  _buildConnectionButton(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactInfoRow(ThemeData theme, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Fila Superior: Indicador + Textos
          Row(
            children: [
              // Indicador de Estado Animado
              AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isOnline
                      ? AppColors.success.withValues(alpha: 0.1)
                      : theme.dividerColor.withValues(alpha: 0.05),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _isOnline
                        ? AppColors.success.withValues(alpha: 0.2)
                        : Colors.transparent,
                    width: 1.5,
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: _isOnline
                      ? RadarIndicator(
                          key: ValueKey(_isOnline),
                          active: true,
                          size: 26,
                          color: AppColors.success,
                        )
                      : Icon(
                          Icons.wifi_off_rounded,
                          key: ValueKey(_isOnline),
                          color: theme.iconTheme.color?.withValues(alpha: 0.3),
                          size: 26,
                        ),
                ),
              ),
              const SizedBox(width: 16),

              // Texto de Estado - Expanded para usar todo el ancho disponible
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        _isOnline ? 'En línea' : 'Desconectado',
                        key: ValueKey(_isOnline),
                        style: TextStyle(
                          color: theme.textTheme.titleMedium?.color,
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      child: Text(
                        _isOnline
                            ? 'Buscando pasajes...'
                            : 'Conéctate para trabajar',
                        key: ValueKey(_isOnline),
                        style: TextStyle(
                          color: theme.textTheme.bodySmall?.color?.withValues(
                            alpha: 0.5,
                          ),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 16),

          // Fila Inferior: Estadísticas (Full Width)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withValues(
                alpha: 0.3,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: theme.dividerColor.withValues(alpha: 0.05),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildMiniStat(theme, Icons.local_taxi_rounded, "$_viajesHoy"),
                Container(
                  height: 14,
                  width: 1,
                  margin: const EdgeInsets.symmetric(horizontal: 20),
                  color: theme.dividerColor.withValues(alpha: 0.2),
                ),
                _buildMiniStat(theme, Icons.attach_money_rounded, "\$${NumberFormat.currency(locale: 'es_CO', symbol: '', decimalDigits: 0).format(_gananciasHoy)}"),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniStat(ThemeData theme, IconData icon, String value) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(
          icon,
          size: 14,
          color: theme.textTheme.bodyMedium?.color?.withValues(alpha: 0.6),
        ),
        const SizedBox(width: 6),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: theme.textTheme.titleMedium?.color,
            fontFamily: 'Monospace', // Estilo numérico
          ),
        ),
      ],
    );
  }

  Widget _buildConnectionButton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        height: 60, // Ligeramente más alto para mejor tacto
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: (_isOnline ? AppColors.error : AppColors.success)
                  .withValues(alpha: 0.35),
              blurRadius: 20,
              offset: const Offset(0, 8),
              spreadRadius: -4,
            ),
          ],
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _isOnline
                ? [
                    const Color(0xFFEF4444), // Red 500
                    const Color(0xFFDC2626), // Red 600
                  ]
                : [
                    AppColors.success,
                    const Color(
                      0xFF039855,
                    ), // Green 700 (Adjusted darker tone for depth) (approx)
                  ],
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _toggleOnlineStatus,
            borderRadius: BorderRadius.circular(20),
            splashColor: Colors.white.withValues(alpha: 0.2),
            highlightColor: Colors.white.withValues(alpha: 0.1),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: Icon(
                    _isOnline
                        ? Icons.power_settings_new_rounded
                        : Icons.rocket_launch_rounded,
                    key: ValueKey(_isOnline),
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(
                    _isOnline ? 'Desconectar' : 'Empezar a trabajar',
                    key: ValueKey(_isOnline),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Muestra alerta de disputa activa
  void _showDisputeAlert() {
    if (_activeDispute == null) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.zero,
          child: Container(
            width: double.infinity,
            height: double.infinity,
            color: AppColors.error.withValues(alpha: 0.95),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Ícono animado
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.8, end: 1.0),
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeInOut,
                      builder: (context, value, child) {
                        return Transform.scale(scale: value, child: child);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.gavel_rounded,
                          color: Colors.white,
                          size: 80,
                        ),
                      ),
                    ),

                    const SizedBox(height: 32),

                    const Text(
                      '⚠️ CUENTA SUSPENDIDA',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 16),

                    const Text(
                      'Tienes una disputa de pago activa.',
                      style: TextStyle(color: Colors.white70, fontSize: 16),
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 32),

                    // Card con estados
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.person, color: Colors.white70),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Cliente dice:',
                                  style: TextStyle(color: Colors.white70),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.green,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'SÍ PAGUÉ',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Icon(
                                Icons.directions_car,
                                color: Colors.white70,
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Text(
                                  'Tú dijiste:',
                                  style: TextStyle(color: Colors.white70),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.red,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Text(
                                  'NO RECIBÍ',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 32),

                    // Botón para resolver
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => _resolveDispute(dialogContext),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.check_circle, size: 24),
                            SizedBox(width: 12),
                            Text(
                              'Confirmo que recibí el pago',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Resuelve la disputa activa
  Future<void> _resolveDispute(BuildContext dialogContext) async {
    if (_activeDispute == null) return;

    try {
      final conductorId = widget.conductorUser['id'];
      final success = await DisputeService().resolveDispute(
        disputaId: _activeDispute!.id,
        conductorId: conductorId,
      );

      if (success && mounted) {
        Navigator.pop(dialogContext);
        _safeSetState(() {
          _activeDispute = null;
        });

        GlobalOverlayMessage.showSnackBar(
          SnackBar(
            content: const Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 12),
                Expanded(
                  child: Text('¡Disputa resuelta! Tu cuenta está desbloqueada.'),
                ),
              ],
            ),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.all(16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      } else if (mounted) {
        _showStatusSnackbar('No se pudo resolver la disputa.', Colors.red);
      }
    } catch (e) {
      if (!mounted) return;
      _showStatusSnackbar('Error al resolver disputa: $e', Colors.red);
    }
  }
}
