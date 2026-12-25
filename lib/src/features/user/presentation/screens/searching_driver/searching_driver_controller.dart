import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../../global/services/trip_status_navigation_service.dart';
import '../../../../../core/realtime/realtime_service.dart';
import '../../../../../routes/route_names.dart';
import '../../../services/trip_request_service.dart';
import 'searching_driver_state.dart';
import 'search_experience.dart';

class SearchingDriverEvent {
  final String type;
  final TripNavigationDecision? navigationDecision;
  final String? message;

  const SearchingDriverEvent._({
    required this.type,
    this.navigationDecision,
    this.message,
  });

  factory SearchingDriverEvent.navigate(TripNavigationDecision decision) {
    return SearchingDriverEvent._(
      type: 'navigate',
      navigationDecision: decision,
    );
  }

  factory SearchingDriverEvent.cancelledBySystem() {
    return const SearchingDriverEvent._(type: 'cancelled_by_system');
  }

  factory SearchingDriverEvent.goHome() {
    return const SearchingDriverEvent._(type: 'go_home');
  }

  factory SearchingDriverEvent.error(String message) {
    return SearchingDriverEvent._(type: 'error', message: message);
  }

  factory SearchingDriverEvent.searchTimedOut([String? message]) {
    return SearchingDriverEvent._(
      type: 'search_timed_out',
      message: message ?? 'No encontramos conductor disponible',
    );
  }
}

class SearchingDriverController extends ChangeNotifier {
  SearchingDriverController({
    required this.solicitudId,
    required this.clienteId,
    required this.tipoVehiculo,
    required this.companyCandidates,
    this.initialEmpresaId,
    this.initialCompanyName,
    this.initialCompanyLogoUrl,
    this.initialFlowState = SearchFlowState.searchingDriver,
  }) {
    _companyById = _buildCompanyLookup();
    final initialCompany = _resolveInitialCompany();
    _state = SearchingDriverState.initial(
      initialCompany: initialCompany,
      initialFlowState: initialFlowState,
    );


  }

  final int solicitudId;
  final int clienteId;
  final String tipoVehiculo;
  final List<Map<String, dynamic>> companyCandidates;
  final int? initialEmpresaId;
  final String? initialCompanyName;
  final String? initialCompanyLogoUrl;
  final SearchFlowState initialFlowState;

  late final Map<int, CompanyPreview> _companyById;

  late SearchingDriverState _state;
  SearchingDriverState get state => _state;

  final StreamController<SearchingDriverEvent> _events =
      StreamController<SearchingDriverEvent>.broadcast();
  Stream<SearchingDriverEvent> get events => _events.stream;

  Timer? _elapsedTimer;
  Timer? _pollTimer;
  Timer? _backgroundRetryTimer;
  RealtimeSubscription? _requestSubscription;
  StreamSubscription<RealtimeEvent>? _eventSubscription;
  StreamSubscription<WsConnectionState>? _connectionSubscription;
  bool _backgroundCancellationRequested = false;
  bool _statusRequestInFlight = false;
  bool _tripClosed = false;
  bool _disposed = false;
  bool _missingExperienceLogged = false;
  DateTime _openedAt = DateTime.now();
  String _lastServerSignature = '';
  String _lastPayloadFingerprint = '';

  static const Duration _pollInterval = Duration(seconds: 3);
  static const int _statusWaitSeconds = 3;

  void start() {
    _stopTimers();
    _openedAt = DateTime.now();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_disposed || _tripClosed || _state.noDriverTerminal) return;
      final start = _state.experience?.startedAt;
      final elapsed = start == null
          ? DateTime.now().difference(_openedAt).inSeconds
          : DateTime.now().millisecondsSinceEpoch ~/ 1000 - start;
      final seconds = elapsed < 0 ? 0 : elapsed;
      if (seconds != _state.totalSecondsElapsed) {
        _setState(_state.copyWith(totalSecondsElapsed: seconds, elapsedSeconds: seconds));
      }
    });
    if (solicitudId <= 0) return;
    final realtime = RealtimeService.instance;
    _requestSubscription = realtime.subscribeToRequest(solicitudId);
    _eventSubscription = _requestSubscription!.stream.listen((event) {
      if (event.type == 'request.status_changed' || event.type == 'trip.assigned') {
        unawaited(_pollTripStatus());
      }
    });
    _connectionSubscription = realtime.stateStream.listen((state) {
      if (state == WsConnectionState.connected) unawaited(_pollTripStatus());
    });
    _pollTimer = Timer.periodic(_pollInterval, (_) => _pollTripStatus());
    unawaited(_pollTripStatus());
  }

  Future<void> authorizeSearchExtension() async {
    final ok = await TripRequestService.authorizeSearchExtension(solicitudId);
    if (_disposed || _tripClosed) return;
    if (!ok) _emit(SearchingDriverEvent.error('No se pudo autorizar la extensión.'));
    await _pollTripStatus();
  }

  void setFlowState(SearchFlowState flowState) {
    if (_state.flowState == flowState) return;

    _setState(_state.copyWith(flowState: flowState, dynamicMessageIndex: 0));
  }

  Future<void> cancelSearch({bool background = false}) async {
    if (_disposed) return;
    if (background) _backgroundCancellationRequested = true;
    if (_state.noDriverTerminal) {
      _tripClosed = true;
      _stopTimers();
      _emit(SearchingDriverEvent.goHome());
      return;
    }
    if (_tripClosed || _state.isCancelling || solicitudId <= 0) return;

    _backgroundRetryTimer?.cancel();
    _setState(_state.copyWith(isCancelling: true));

    try {
      // El servidor comprueba que el viaje siga en búsqueda bajo bloqueo.
      final success = await TripRequestService.cancelTripRequest(
        solicitudId,
        soloBusqueda: true,
        motivo: _backgroundCancellationRequested
            ? 'Cliente salió de la aplicación durante la búsqueda'
            : null,
      );
      if (_disposed || _tripClosed) return;
      if (!success) throw Exception('No pudimos cancelar la búsqueda.');

      _tripClosed = true;
      _stopTimers();
      _emit(SearchingDriverEvent.goHome());
    } catch (e) {
      if (_disposed || _tripClosed) return;
      _setState(_state.copyWith(isCancelling: false));
      if (_backgroundCancellationRequested) {
        // Si la red vuelve, reintentar mientras la solicitud siga pendiente.
        _backgroundRetryTimer = Timer(const Duration(seconds: 10), () {
          unawaited(cancelSearch(background: true));
        });
      } else {
        _emit(
          SearchingDriverEvent.error(
            'No pudimos cancelar la búsqueda. Inténtalo de nuevo.',
          ),
        );
      }
    }
  }

  Future<void> _pollTripStatus() async {
    if (_disposed || _tripClosed || _statusRequestInFlight) return;

    _statusRequestInFlight = true;
    try {
      final result = await TripRequestService.getTripStatus(
        solicitudId: solicitudId,
        waitSeconds: _statusWaitSeconds,
        trackSearch: true,
      );

      if (_disposed || _tripClosed) return;
      if (result['success'] != true || result['trip'] is! Map) {
        if (!_state.isReconnecting) _setState(_state.copyWith(isReconnecting: true));
        return;
      }

      final trip = Map<String, dynamic>.from(result['trip'] as Map);
      final serverSignature = (result['meta']?['signature'] ?? '').toString();
      final estado = TripStatusNavigationService.normalizeStatus(
        trip['estado'],
      );

      final rawMatchingStatus =
          (trip['matching_status'] ?? result['meta']?['matching_status'])
              ?.toString();
      final matchingStatus = _normalizeMatchingStatus(
        rawMatchingStatus,
        normalizedEstado: estado,
      );

      final searchMode = _normalizeSearchMode(trip['search_mode']);
      final empresaId = _parseNullableInt(trip['empresa_id']);
      final rawUiMessage =
          (trip['ui_message'] ??
                  result['ui_message'] ??
                  result['meta']?['ui_message'])
              ?.toString();
      final uiMessage = rawUiMessage?.trim() ?? '';

      final experience = SearchExperience.fromJson(trip['search_experience']);
      if (kDebugMode) {
        if (experience == null && !_missingExperienceLogged) {
          debugPrint('[SearchExperience] El servidor no devolvió el resumen de búsqueda.');
          _missingExperienceLogged = true;
        } else if (experience != null) {
          _missingExperienceLogged = false;
          if (experience.fingerprint != _state.experience?.fingerprint) {
            debugPrint('[SearchExperience] fase=${experience.phase} '
                'enviadas=${experience.offersSent} vistas=${experience.viewersCount} '
                'activas=${experience.activeViewers}');
          }
        }
      }
      // Una respuesta anterior no puede reemplazar una versión más reciente.
      if (experience != null && _state.experience != null &&
          experience.startedAt == _state.experience!.startedAt &&
          experience.version < _state.experience!.version) {
        return;
      }
      final driverChecking = null;
      final assignedDriverRaw = trip['conductor'] ?? trip['driver'];
      final assignedDriver = assignedDriverRaw is Map
          ? DriverPreview.fromDriverChecking(Map<String, dynamic>.from(assignedDriverRaw))
          : null;
      final noDriverTerminal =
          TripStatusNavigationService.isNoDriverTerminalStatus(estado) ||
          TripStatusNavigationService.isNoDriverTerminalStatus(rawMatchingStatus);
      final nearbyCount = experience?.candidateCount ?? 0;

      final decision = TripStatusNavigationService.resolveUserNavigation(
        trip: trip,
        fallbackClienteId: clienteId,
      );
      final shouldShowDriverFound =
          decision?.routeName == RouteNames.userTripAccepted;
      final nextFlowState = shouldShowDriverFound
          ? SearchFlowState.driverFound
          : SearchFlowState.searchingDriver;
      final effectiveVisibleDriver = shouldShowDriverFound ? assignedDriver : null;

      final nextCompany = _resolveCurrentCompany(
        empresaId: empresaId,
        searchMode: searchMode,
        driverChecking: driverChecking,
      );

      final payloadFingerprint = [
        estado,
        matchingStatus,
        searchMode,
        (empresaId ?? 0).toString(),
        nearbyCount.toString(),
        noDriverTerminal ? '1' : '0',
        uiMessage,
        (nextCompany?.id ?? 0).toString(),
        nextCompany?.name ?? '',
        _driverCheckingFingerprint(driverChecking),
        experience?.fingerprint ?? '',
        _state.isReconnecting ? 'reconnected' : '',
        nextFlowState.name,
        effectiveVisibleDriver?.name ?? '',
      ].join('|');

      final serverSignatureChanged =
          serverSignature.isNotEmpty && serverSignature != _lastServerSignature;
      final payloadChanged = payloadFingerprint != _lastPayloadFingerprint;
      final shouldUpdateState =
          serverSignatureChanged ||
          payloadChanged ||
          effectiveVisibleDriver != _state.visibleDriver ||
          nextFlowState != _state.flowState;

      if (shouldUpdateState) {
        _setState(
          _state.copyWith(
            flowState: nextFlowState,
            matchingStatus: matchingStatus,
            uiMessage: uiMessage,
            visibleDriver: noDriverTerminal ? null : effectiveVisibleDriver,
            hasRealDrivers: nearbyCount > 0 || effectiveVisibleDriver != null,
            experience: experience,
            isReconnecting: false,
            searchRadiusKm: experience?.radiusKm ?? 0,
            currentRadiusKm: experience?.radiusKm?.round() ?? 0,
            radiusLabel: experience?.radiusKm == null
                ? 'Consultando disponibilidad'
                : 'Radio actual: ${experience!.radiusKm!.toStringAsFixed(experience.radiusKm! % 1 == 0 ? 0 : 1)} km',
            nearbyDriverCount: nearbyCount,
            currentCompany: nextCompany,
            searchMode: searchMode,
            noDriverTerminal: noDriverTerminal,
            dynamicMessageIndex:
                nextFlowState == SearchFlowState.searchingDriver
                ? _state.dynamicMessageIndex
                : 0,
          ),
        );
      }

      if (serverSignature.isNotEmpty) {
        _lastServerSignature = serverSignature;
      }
      _lastPayloadFingerprint = payloadFingerprint;

      if (TripStatusNavigationService.isCancelledStatus(estado)) {
        _tripClosed = true;
        _stopTimers();
        _emit(SearchingDriverEvent.cancelledBySystem());
        return;
      }

      if (noDriverTerminal) {
        _stopTimers();
        return;
      }

      if (decision != null &&
          decision.routeName != RouteNames.userSearchingDriver) {
        _tripClosed = true;
        _stopTimers();
        _emit(SearchingDriverEvent.navigate(decision));
        return;
      }
    } finally {
      _statusRequestInFlight = false;
    }
  }

  String _normalizeMatchingStatus(
    String? rawStatus, {
    required String normalizedEstado,
  }) {
    final status = TripStatusNavigationService.normalizeStatus(rawStatus);

    if (status == 'searching' ||
        status == 'expanding_search' ||
        status == 'contacting_drivers') {
      return status;
    }

    if (status == 'search_expanded') {
      return 'expanding_search';
    }

    if (status == 'checking' ||
        status == 'driver_viewing' ||
        status == 'sending_request') {
      return 'contacting_drivers';
    }

    if (normalizedEstado == 'expanding_search') {
      return 'expanding_search';
    }

    if (normalizedEstado == 'searching' ||
        normalizedEstado == 'pendiente' ||
        normalizedEstado == 'buscando' ||
        normalizedEstado == 'buscando_conductor') {
      return 'searching';
    }

    return 'searching';
  }

  String _normalizeSearchMode(dynamic rawMode) {
    final mode = (rawMode?.toString() ?? '').toLowerCase().trim();
    return mode == 'empresa' ? 'empresa' : 'azar';
  }

  String _driverCheckingFingerprint(Map<String, dynamic>? driverChecking) {
    if (driverChecking == null) return '';

    final id =
        _parseNullableInt(
          driverChecking['id'] ?? driverChecking['driver_id'],
        ) ??
        0;
    final nombre = (driverChecking['nombre'] ?? driverChecking['name'] ?? '')
        .toString()
        .trim();
    final status = (driverChecking['status'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    final empresaId = _parseNullableInt(driverChecking['empresa_id']) ?? 0;
    final empresa =
        (driverChecking['empresa'] ?? driverChecking['company'] ?? '')
            .toString()
            .trim();
    final shownAt = (driverChecking['shown_at'] ?? '').toString().trim();

    return '$id|$nombre|$status|$empresaId|$empresa|$shownAt';
  }

  CompanyPreview? _resolveCurrentCompany({
    required int? empresaId,
    required String searchMode,
    required Map<String, dynamic>? driverChecking,
  }) {
    if (empresaId != null && empresaId > 0) {
      final knownCompany = _companyById[empresaId];
      if (knownCompany != null) {
        return knownCompany;
      }

      final companyName =
          (driverChecking?['empresa'] ?? driverChecking?['company'] ?? '')
              .toString()
              .trim();
      return CompanyPreview(
        id: empresaId,
        name: companyName.isEmpty ? 'Empresa #$empresaId' : companyName,
        logoUrl: '',
      );
    }

    final driverCompanyName =
        (driverChecking?['empresa'] ?? driverChecking?['company'] ?? '')
            .toString()
            .trim();
    if (driverCompanyName.isNotEmpty) {
      return CompanyPreview(id: 0, name: driverCompanyName, logoUrl: '');
    }

    if (searchMode == 'empresa' && initialEmpresaId != null) {
      return _companyById[initialEmpresaId!] ?? _resolveInitialCompany();
    }

    return null;
  }

  Map<int, CompanyPreview> _buildCompanyLookup() {
    final map = <int, CompanyPreview>{};
    for (final company in companyCandidates) {
      final id = _parseNullableInt(company['id']);
      if (id == null || id <= 0) continue;

      final name = (company['nombre'] ?? company['name'] ?? '')
          .toString()
          .trim();
      final logo = (company['logo_url'] ?? company['logo'] ?? '')
          .toString()
          .trim();
      map[id] = CompanyPreview(
        id: id,
        name: name.isEmpty ? 'Empresa' : name,
        logoUrl: logo,
      );
    }
    return map;
  }

  CompanyPreview? _resolveInitialCompany() {
    final id = initialEmpresaId;
    if (id == null || id <= 0) return null;
    final name = (initialCompanyName ?? '').trim();
    return _companyById[id] ?? CompanyPreview(
      id: id,
      name: name.isEmpty ? 'Empresa' : name,
      logoUrl: (initialCompanyLogoUrl ?? '').trim(),
    );
  }

  int? _parseNullableInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value == null) {
      return null;
    }
    return int.tryParse(value.toString());
  }

  void _emit(SearchingDriverEvent event) {
    if (_disposed || _events.isClosed) return;
    _events.add(event);
  }

  void _setState(SearchingDriverState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  void _stopTimers() {
    _elapsedTimer?.cancel();
    _eventSubscription?.cancel();
    _connectionSubscription?.cancel();
    _requestSubscription?.cancel();
    _requestSubscription = null;
    _pollTimer?.cancel();
    _backgroundRetryTimer?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTimers();
    _events.close();
    super.dispose();
  }
}
