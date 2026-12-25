
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:math';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/core/utils/document_upload_file.dart';
import 'package:viax/src/core/network/network_request_executor.dart';
import 'package:viax/src/core/realtime/realtime_service.dart';

class UserService {
  static const NetworkRequestExecutor _network = NetworkRequestExecutor();
  static final StreamController<void> _sessionActivated =
      StreamController<void>.broadcast();
  static Stream<void> get onSessionActivated => _sessionActivated.stream;
  static Future<void> Function(int userId)? beforeSessionClear;
  static bool _clearingSession = false;
  static bool get isClearingSession => _clearingSession;

  static Map<String, String> get mobileSessionHeaders =>
      !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.iOS ||
              defaultTargetPlatform == TargetPlatform.android)
      ? const {'X-Viax-Mobile-Session': 'persistent-v1'}
      : const {};

  static Future<Map<String, dynamic>> registerUser({
    required String email,
    required String password,
    required String name,
    required String lastName,
    required String phone,
    String? address,
    double? latitude,
    double? longitude,
    String? city,
    String? state,
    String? role,
  }) async {
    try {
      final Map<String, dynamic> requestData = {
        'email': email,
        'password': password,
        'name': name,
        'lastName': lastName,
        'phone': phone,
      };
      
      if (role != null) {
        requestData['role'] = role;
      }

      // Agregar dirección si está disponible
      if (address != null && address.isNotEmpty) {
        requestData['address'] = address;
      }

      // Agregar datos de ubicación si están disponibles
      if (latitude != null && longitude != null) {
        // Enviar ambas variantes por compatibilidad con el backend
        requestData['latitude'] = latitude;
        requestData['longitude'] = longitude;
        requestData['lat'] = latitude;
        requestData['lng'] = longitude;
      }
      if (city != null) requestData['city'] = city;
      if (state != null) requestData['state'] = state;
      // El frontend puede ampliar con country, postal_code e is_primary si se desea
      if (requestData['country'] == null) requestData['country'] = 'Colombia';

      final response = await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/register.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(requestData),
      );

      print('Response status: ${response.statusCode}');

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        // Incluir el cuerpo de respuesta para facilitar la depuración
        throw Exception('Error del servidor ${response.statusCode}: ${response.body}');
      }
    } catch (e) {
      print('Error en registro: $e');
      rethrow;
    }
  }

  // Método adicional para verificar si un usuario existe (útil para debugging)
  static Future<bool> checkUserExists(String email) async {
    try {
      final response = await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/check_user.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({'email': email}),
      );

      if (response.statusCode == 200) {
        final responseData = jsonDecode(response.body);
        return responseData['exists'] == true;
      }
      return false;
    } catch (e) {
      print('Error verificando usuario: $e');
      return false;
    }
  }

  static Future<Map<String, dynamic>?> getAdminProfile({int? adminId, String? email}) async {
    try {
      final uri = Uri.parse('${AppConfig.adminServiceUrl}/dashboard_stats.php')
          .replace(queryParameters: adminId != null ? {'admin_id': adminId.toString()} : null);

      final response = await http.get(uri, headers: {
        'Accept': 'application/json',
      });

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['success'] == true && data['data']?['admin'] != null) {
          return {
            'success': true,
            'admin': data['data']['admin'],
          };
        }
        return null;
      }
      return null;
    } catch (e) {
      print('Error obteniendo perfil de admin: $e');
      return null;
    }
  }

  static Future<Map<String, String>> sessionAuthorizationHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    final expiresAt = prefs.getInt(_kAccessTokenExpiresAt);
    if (expiresAt != null &&
        expiresAt <= DateTime.now().millisecondsSinceEpoch + 30000 &&
        _normalizarToken(prefs.getString(_kRefreshToken)) != null) {
      await refreshAuthorization();
    }
    final token = _normalizarToken(prefs.getString(_kAccessToken));
    return token == null ? {} : {'Authorization': 'Bearer $token'};
  }

  static Future<bool>? _sessionRefresh;
  static int _sessionGeneration = 0;
  static int get sessionGeneration => _sessionGeneration;
  static DateTime? _lastRefreshFailure;

  static Future<http.Response> authorizedRequest(
    Future<http.Response> Function(Map<String, String>) send,
  ) async {
    final headers = await sessionAuthorizationHeaders();
    final response = await send(headers);
    if (response.statusCode == 401) {
      final current = await sessionAuthorizationHeaders();
      if (current['Authorization'] != headers['Authorization'] ||
          await refreshAuthorization()) {
        return send(await sessionAuthorizationHeaders());
      }
    }
    return response;
  }

  static Future<bool> refreshAuthorization({String? rejectedAuthorization}) async {
    if (rejectedAuthorization != null) {
      final prefs = await SharedPreferences.getInstance();
      final current = _normalizarToken(prefs.getString(_kAccessToken));
      if (current != null && 'Bearer $current' != rejectedAuthorization) {
        return true;
      }
    }
    final pending = _sessionRefresh;
    if (pending != null) return pending;
    final lastFailure = _lastRefreshFailure;
    if (lastFailure != null &&
        DateTime.now().difference(lastFailure) < const Duration(seconds: 5)) {
      return false;
    }
    final refresh = _refreshAuthorization();
    _sessionRefresh = refresh;
    try {
      final success = await refresh;
      _lastRefreshFailure = success ? null : DateTime.now();
      return success;
    } finally {
      _sessionRefresh = null;
    }
  }

  static Future<bool> _refreshAuthorization() async {
    final generation = _sessionGeneration;
    final prefs = await SharedPreferences.getInstance();
    final token = _normalizarToken(prefs.getString(_kRefreshToken));
    final userId = prefs.getInt(_kUserId);
    if (token == null || userId == null) return false;
    try {
      String? requestId;
      if (mobileSessionHeaders.isNotEmpty) {
        requestId = prefs.getString(_kRefreshAttempt);
        if (requestId == null) {
          final random = Random.secure();
          requestId = List.generate(32, (_) => random.nextInt(256))
              .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
              .join();
          await prefs.setString(_kRefreshAttempt, requestId);
        }
      }
      final response = await http
          .post(
            Uri.parse('${AppConfig.authServiceUrl}/refresh_token.php'),
            headers: {
              'Content-Type': 'application/json',
              ...mobileSessionHeaders,
            },
            body: jsonEncode({
              'refresh_token': token,
              if (requestId != null) 'request_id': requestId,
            }),
          )
          .timeout(AppConfig.connectionTimeout);
      if (response.statusCode != 200) return false;
      final body = jsonDecode(response.body);
      final data = body['data'];
      if (generation != _sessionGeneration ||
          body['success'] != true ||
          data is! Map ||
          data['user_id'] != userId ||
          prefs.getInt(_kUserId) != userId ||
          prefs.getString(_kRefreshToken) != token) {
        return false;
      }
      final access = _normalizarToken(data['access_token']);
      final nextRefresh = _normalizarToken(data['refresh_token']);
      if (access == null || nextRefresh == null) return false;
      await prefs.setString(_kRefreshToken, nextRefresh);
      if (prefs.getInt(_kUserId) != userId) return false;
      await prefs.setString(_kAccessToken, access);
      final expiresIn = int.tryParse(data['expires_in']?.toString() ?? '');
      if (expiresIn != null) {
        await prefs.setInt(_kAccessTokenExpiresIn, expiresIn);
        await prefs.setInt(_kAccessTokenExpiresAt,
            DateTime.now().millisecondsSinceEpoch + expiresIn * 1000);
      }
      await prefs.remove(_kRefreshAttempt);
      return generation == _sessionGeneration;
    } catch (_) {
      return false;
    }
  }

  /// Renueva el acceso antes de abrir una conexión persistente si ya venció.
  static Future<String?> accessTokenForConnection() async {
    final prefs = await SharedPreferences.getInstance();
    final expiresAt = prefs.getInt(_kAccessTokenExpiresAt);
    final refresh = _normalizarToken(prefs.getString(_kRefreshToken));
    if (refresh != null &&
        (expiresAt == null ||
            expiresAt <= DateTime.now().millisecondsSinceEpoch + 60000)) {
      await refreshAuthorization();
    }
    return _normalizarToken(prefs.getString(_kAccessToken));
  }

  static Future<Map<String, dynamic>?> getProfile({int? userId, String? email}) async {
    try {
      final uri = Uri.parse('${AppConfig.authServiceUrl}/profile.php')
          .replace(queryParameters: userId != null ? {'userId': userId.toString()} : (email != null ? {'email': email} : null));

      final response = await authorizedRequest((headers) => http
          .get(uri, headers: {'Accept': 'application/json', ...headers})
          .timeout(AppConfig.connectionTimeout));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        // Si el servidor agrupa usuario y ubicación en data, facilitar el acceso a sus campos
        if (data.containsKey('data') && data['data'] is Map<String, dynamic>) {
          final inner = data['data'] as Map<String, dynamic>;
          final Map<String, dynamic> flattened = {
            'success': data['success'],
            'message': data['message'],
            // Preferir las claves internas cuando estén presentes
            'user': inner['user'],
            'location': inner['location'],
          };
          return flattened;
        }
        if (data['success'] == true) return data;
        return null;
      }
      return null;
    } catch (e) {
      print('Error obteniendo perfil: $e');
      return null;
    }
  }

  /// Actualizar o insertar la ubicación principal del usuario en el servidor
  static Future<bool> updateUserLocation({
    int? userId,
    String? email,
    String? address,
    double? latitude,
    double? longitude,
    String? city,
    String? state,
  }) async {
    try {
      final Map<String, dynamic> body = {};
      if (userId != null) body['userId'] = userId;
      if (email != null) body['email'] = email;
      if (address != null) body['address'] = address;
      if (latitude != null) body['latitude'] = latitude;
      if (longitude != null) body['longitude'] = longitude;
      if (latitude != null) {
        body['lat'] = latitude;
        body['lng'] = longitude;
      }
      if (city != null) body['city'] = city;
      if (state != null) body['state'] = state;

      final response = await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/profile_update.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      print('Error updating user location: $e');
      return false;
    }
  }

  // Funciones de sesión con SharedPreferences y migración de claves antiguas a Viax
  static const String _legacyUserEmail = 'viax_user_email';
  static const String _legacyUserId = 'viax_user_id';
  static const String _legacyUserType = 'viax_user_type';
  static const String _legacyUserName = 'viax_user_name';
  static const String _legacyUserPhone = 'viax_user_phone';

  static const String _kUserEmail = 'viax_user_email';
  static const String _kUserId = 'viax_user_id';
  static const String _kUserType = 'viax_user_type';
  static const String _kUserName = 'viax_user_name';
  static const String _kUserPhone = 'viax_user_phone';
  static const String _kUserLastName = 'viax_user_lastname';
  static const String _kUserPhoto = 'viax_user_photo';
  static const String _kUserRegistrationDate = 'viax_user_registration_date';
  static const String _kUserEmpresaId = 'viax_user_empresa_id';
  static const String _kAccessToken = 'viax_access_token';
  static const String _kRefreshToken = 'viax_refresh_token';
  static const String _kRefreshAttempt = 'viax_refresh_attempt';
  static const String _kAccessTokenExpiresIn = 'viax_access_token_expires_in';
  static const String _kAccessTokenExpiresAt = 'viax_access_token_expires_at';
  static const String _kSessionState = 'viax_session_state';

  static const String _sessionStateActive = 'active';
  static const String _sessionStatePending = 'pending';

  static const Set<String> _validUserRoles = <String>{
    'cliente',
    'conductor',
    'empresa',
    'administrador',
    'admin',
    'soporte_tecnico',
  };

  static String? _normalizarToken(dynamic value) {
    final token = value?.toString().trim();
    if (token == null || token.isEmpty) {
      return null;
    }
    return token;
  }

  static String? normalizeUserRole(dynamic value) {
    final role = value?.toString().trim().toLowerCase();
    if (role == null || role.isEmpty) {
      return null;
    }
    return _validUserRoles.contains(role) ? role : null;
  }

  static bool _hasSessionIdentity(Map<String, dynamic> sessionData) {
    final email = sessionData['email']?.toString().trim() ?? '';
    final userId = int.tryParse(sessionData['id']?.toString() ?? '');
    return email.isNotEmpty && (userId ?? 0) > 0;
  }

  static String _inferSessionState(
    Map<String, dynamic> sessionData,
    SharedPreferences prefs,
  ) {
    final savedState = prefs.getString(_kSessionState);
    final hasTokens = _normalizarToken(sessionData['access_token']) != null ||
        _normalizarToken(sessionData['refresh_token']) != null;
    if (hasTokens && _hasSessionIdentity(sessionData)) {
      return _sessionStateActive;
    }
    if (savedState == _sessionStateActive && _hasSessionIdentity(sessionData)) {
      return _sessionStateActive;
    }
    return _sessionStatePending;
  }

  static bool _isActiveSessionState(String? value) {
    return value == _sessionStateActive;
  }

  static Future<void> _persistSessionState(
    SharedPreferences prefs,
    String sessionState,
  ) async {
    await prefs.setString(_kSessionState, sessionState);
  }

  static void _preservarTokensGuardados(
    Map<String, dynamic> sessionData,
    SharedPreferences prefs,
  ) {
    final accessTokenActual = _normalizarToken(sessionData['access_token']);
    final refreshTokenActual = _normalizarToken(sessionData['refresh_token']);
    final expiresInActual = int.tryParse(sessionData['expires_in']?.toString() ?? '');

    final accessTokenGuardado = _normalizarToken(prefs.getString(_kAccessToken));
    final refreshTokenGuardado = _normalizarToken(prefs.getString(_kRefreshToken));
    final expiresInGuardado = prefs.getInt(_kAccessTokenExpiresIn);

    if (accessTokenActual != null) {
      sessionData['access_token'] = accessTokenActual;
    } else if (accessTokenGuardado != null) {
      sessionData['access_token'] = accessTokenGuardado;
    }

    if (refreshTokenActual != null) {
      sessionData['refresh_token'] = refreshTokenActual;
    } else if (refreshTokenGuardado != null) {
      sessionData['refresh_token'] = refreshTokenGuardado;
    }

    if (expiresInActual != null) {
      sessionData['expires_in'] = expiresInActual;
    } else if (expiresInGuardado != null) {
      sessionData['expires_in'] = expiresInGuardado;
    }
  }

  static Future<void> saveSession(
    Map<String, dynamic> user, {
    String? sessionState,
    bool updateTokens = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final previousUserId = prefs.getInt(_kUserId);
    final previousState = prefs.getString(_kSessionState);
    final previousAccess = prefs.getString(_kAccessToken);
    final previousRefresh = prefs.getString(_kRefreshToken);
    final sessionData = Map<String, dynamic>.from(user);
    if (updateTokens) _preservarTokensGuardados(sessionData, prefs);
    final resolvedRole = normalizeUserRole(sessionData['tipo_usuario']);
    if (resolvedRole != null) {
      sessionData['tipo_usuario'] = resolvedRole;
    }
    final resolvedSessionState = sessionState ??
        _inferSessionState(sessionData, prefs);
    
    // Depuración: verificar qué estamos guardando
    
    if (sessionData.containsKey('email') && sessionData['email'] != null) {
      await prefs.setString(_kUserEmail, sessionData['email'].toString());
    }
    if (sessionData.containsKey('id') && sessionData['id'] != null) {
      final userId = int.tryParse(sessionData['id'].toString()) ?? 0;
      await prefs.setInt(_kUserId, userId);
    }
    if (sessionData.containsKey('tipo_usuario') && sessionData['tipo_usuario'] != null) {
      await prefs.setString(_kUserType, sessionData['tipo_usuario'].toString());
    }
    // Guardar nombre
    if (sessionData.containsKey('nombre')) {
      if (sessionData['nombre'] != null) {
        await prefs.setString(_kUserName, sessionData['nombre'].toString());
      }
    }
    // Guardar apellido
    if (sessionData.containsKey('apellido')) {
      if (sessionData['apellido'] != null) {
        await prefs.setString(_kUserLastName, sessionData['apellido'].toString());
      }
    }
    // Guardar teléfono
    if (sessionData.containsKey('telefono') && sessionData['telefono'] != null) {
      await prefs.setString(_kUserPhone, sessionData['telefono'].toString());
    }
    // Guardar foto perfil
    if (sessionData.containsKey('foto_perfil')) {
      if (sessionData['foto_perfil'] != null && sessionData['foto_perfil'].toString().isNotEmpty) {
        await prefs.setString(_kUserPhoto, sessionData['foto_perfil'].toString());
      } else {
        await prefs.remove(_kUserPhoto);
      }
    }
    // Guardar fecha registro
    if (sessionData.containsKey('fecha_registro') && sessionData['fecha_registro'] != null) {
      await prefs.setString(_kUserRegistrationDate, sessionData['fecha_registro'].toString());
    }
    // Guardar empresa_id
    if (sessionData.containsKey('empresa_id')) {
      if (sessionData['empresa_id'] != null) {
        final empresaId = int.tryParse(sessionData['empresa_id'].toString());
        if (empresaId != null) {
          await prefs.setInt(_kUserEmpresaId, empresaId);
        } else {
          await prefs.remove(_kUserEmpresaId);
        }
      } else {
        await prefs.remove(_kUserEmpresaId);
      }
    }
    if (updateTokens && sessionData.containsKey('access_token') && sessionData['access_token'] != null) {
      await prefs.setString(_kAccessToken, sessionData['access_token'].toString());
    }
    if (updateTokens && sessionData.containsKey('refresh_token') && sessionData['refresh_token'] != null) {
      await prefs.setString(_kRefreshToken, sessionData['refresh_token'].toString());
      if (sessionData['refresh_token'] != previousRefresh) {
        await prefs.remove(_kRefreshAttempt);
        _lastRefreshFailure = null;
      }
    }
    if (updateTokens && sessionData.containsKey('expires_in') && sessionData['expires_in'] != null) {
      final expiresIn = int.tryParse(sessionData['expires_in'].toString());
      if (expiresIn != null) {
        await prefs.setInt(_kAccessTokenExpiresIn, expiresIn);
        if (user['access_token'] != null && user['access_token'] != previousAccess) {
          await prefs.setInt(_kAccessTokenExpiresAt,
              DateTime.now().millisecondsSinceEpoch + expiresIn * 1000);
        }
      }
    }
    await _persistSessionState(prefs, resolvedSessionState);
    if (resolvedSessionState == _sessionStateActive &&
        (previousState != _sessionStateActive || previousUserId != prefs.getInt(_kUserId))) {
      _sessionActivated.add(null);
    }
  }

  static Future<void> saveActiveSession(Map<String, dynamic> user) {
    return saveSession(user, sessionState: _sessionStateActive);
  }

  static Future<void> savePendingSession(Map<String, dynamic> user) {
    return saveSession(user, sessionState: _sessionStatePending);
  }

  static Future<Map<String, dynamic>?> getSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    String? email = prefs.getString(_kUserEmail);
    int? id = prefs.getInt(_kUserId);
    String? tipoUsuario = prefs.getString(_kUserType);
    String? nombre = prefs.getString(_kUserName);
    String? apellido = prefs.getString(_kUserLastName);
    String? telefono = prefs.getString(_kUserPhone);
    String? fotoPerfil = prefs.getString(_kUserPhoto);
    String? fechaRegistro = prefs.getString(_kUserRegistrationDate);
    int? empresaId = prefs.getInt(_kUserEmpresaId);
    String? accessToken = prefs.getString(_kAccessToken);
    String? refreshToken = prefs.getString(_kRefreshToken);
    int? expiresIn = prefs.getInt(_kAccessTokenExpiresIn);

    // Migración automática desde claves legacy (viax_*) si no existen las nuevas
    if (email == null && id == null &&
        !prefs.containsKey(_kUserEmail) && !prefs.containsKey(_kUserId)) {
      final legacyEmail = prefs.getString(_legacyUserEmail);
      final legacyId = prefs.getInt(_legacyUserId);
      final legacyTipo = prefs.getString(_legacyUserType);
      final legacyNombre = prefs.getString(_legacyUserName);
      final legacyTelefono = prefs.getString(_legacyUserPhone);

      if (legacyEmail != null || legacyId != null || legacyTipo != null || legacyNombre != null || legacyTelefono != null) {
        // Guardar en nuevas claves
        if (legacyEmail != null) {
          await prefs.setString(_kUserEmail, legacyEmail);
          email = legacyEmail;
        }
        if (legacyId != null) {
          await prefs.setInt(_kUserId, legacyId);
          id = legacyId;
        }
        if (legacyTipo != null) {
          await prefs.setString(_kUserType, legacyTipo);
          tipoUsuario = normalizeUserRole(legacyTipo);
        }
        if (legacyNombre != null) {
          await prefs.setString(_kUserName, legacyNombre);
          nombre = legacyNombre;
        }
        if (legacyTelefono != null) {
          await prefs.setString(_kUserPhone, legacyTelefono);
          telefono = legacyTelefono;
        }

        // Limpiar claves legacy
        await prefs.remove(_legacyUserEmail);
        await prefs.remove(_legacyUserId);
        await prefs.remove(_legacyUserType);
        await prefs.remove(_legacyUserName);
        await prefs.remove(_legacyUserPhone);
      }
    }
    
    if (email == null && id == null) return null;
    
    final session = {
      if (id != null) 'id': id,
      if (email != null) 'email': email,
      if (normalizeUserRole(tipoUsuario) != null)
        'tipo_usuario': normalizeUserRole(tipoUsuario),
      if (nombre != null) 'nombre': nombre,
      if (apellido != null) 'apellido': apellido,
      if (telefono != null) 'telefono': telefono,
      if (fotoPerfil != null) 'foto_perfil': fotoPerfil,
      if (fechaRegistro != null) 'fecha_registro': fechaRegistro,
      if (empresaId != null) 'empresa_id': empresaId,
      if (accessToken != null && accessToken.isNotEmpty) 'access_token': accessToken,
      if (refreshToken != null && refreshToken.isNotEmpty) 'refresh_token': refreshToken,
      if (expiresIn != null) 'expires_in': expiresIn,
    };
    
    return session;
  }

  static Future<Map<String, dynamic>?> getActiveSession() async {
    if (_clearingSession) return null;
    final prefs = await SharedPreferences.getInstance();
    final session = await getSavedSession();
    if (session == null || !_hasSessionIdentity(session)) {
      return null;
    }

    final savedState = prefs.getString(_kSessionState);
    if (_isActiveSessionState(savedState)) {
      return session;
    }

    final hasLegacyTokens = _normalizarToken(session['access_token']) != null ||
        _normalizarToken(session['refresh_token']) != null;
    if (savedState == null && hasLegacyTokens) {
      await _persistSessionState(prefs, _sessionStateActive);
      return session;
    }

    return null;
  }

  static Map<String, dynamic> _mergeResolvedSessionData(
    Map<String, dynamic> session,
    Map<String, dynamic> resolvedUser,
  ) {
    final merged = Map<String, dynamic>.from(session)..addAll(resolvedUser);
    _mergeAuthTokens(merged, session);

    final resolvedRole = normalizeUserRole(merged['tipo_usuario']);
    if (resolvedRole != null) {
      merged['tipo_usuario'] = resolvedRole;
    }

    return merged;
  }

  static Future<Map<String, dynamic>?> reconcileActiveSession() async {
    final session = await getActiveSession();
    if (session == null) {
      return null;
    }

    final profile = await getProfile(
      userId: session['id'] as int?,
      email: session['email'] as String?,
    );

    if (profile != null && profile['success'] == true && profile['user'] is Map) {
      final resolvedUser = Map<String, dynamic>.from(profile['user'] as Map);
      final latest = await getActiveSession();
      if (latest == null || latest['id'] != session['id']) return latest;
      // El perfil no debe sobrescribir tokens renovados mientras llegaba la respuesta.
      await saveSession(resolvedUser,
          sessionState: _sessionStateActive, updateTokens: false);
      final saved = await getActiveSession();
      return saved == null ? null : _mergeResolvedSessionData(saved, resolvedUser);
    }

    return await getActiveSession();
  }

  static Future<int?> getCurrentEmpresaId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kUserEmpresaId);
  }

  static void _mergeAuthTokens(Map<String, dynamic> target, Map<String, dynamic> source) {
    for (final key in ['access_token', 'refresh_token', 'expires_in']) {
      if (source[key] != null) {
        target[key] = source[key];
      }
    }
  }

  static Future<void> _revokeRemoteSession(String? access, String? refresh, String? requestId) async {
    if (access == null && refresh == null) return;
    try {
      await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/logout.php'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          if (access != null) 'access_token': access,
          if (refresh != null) 'refresh_token': refresh,
          if (requestId != null) 'request_id': requestId,
        }),
      ).timeout(const Duration(seconds: 4));
    } catch (_) {
      // El cierre local sigue funcionando sin conexión.
    }
  }

  static Future<void> clearSession() async {
    if (_clearingSession) return;
    _clearingSession = true;
    try {
      await _clearSession();
    } finally {
      _clearingSession = false;
    }
  }

  static Future<void> _clearSession() async {
    _sessionGeneration++;
    final pending = _sessionRefresh;
    if (pending != null) {
      try { await pending; } catch (_) {}
    }
    _lastRefreshFailure = null;
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt(_kUserId);
    final beforeClear = beforeSessionClear;
    if (userId != null && userId > 0 && beforeClear != null) {
      try {
        await beforeClear(userId).timeout(const Duration(seconds: 4));
      } catch (_) {
        debugPrint('No se pudo desactivar el registro push al cerrar sesión.');
      }
    }
    final access = _normalizarToken(prefs.getString(_kAccessToken));
    final refresh = _normalizarToken(prefs.getString(_kRefreshToken));
    final requestId = prefs.getString(_kRefreshAttempt);
    // Desconectar WebSocket al cerrar sesión.
    try {
      RealtimeService.instance.shutdown();
    } catch (_) {}

    await prefs.remove(_kUserEmail);
    await prefs.remove(_kUserId);
    await prefs.remove(_kUserType);
    await prefs.remove(_kUserName);
    await prefs.remove(_kUserPhone);
    await prefs.remove(_kUserLastName); // Added missing clear
    await prefs.remove(_kUserPhoto);    // Added missing clear
    await prefs.remove(_kUserRegistrationDate); // Added missing clear
    await prefs.remove(_kUserEmpresaId);
    await prefs.remove(_kAccessToken);
    await prefs.remove(_kRefreshToken);
    await prefs.remove(_kRefreshAttempt);
    await prefs.remove(_kAccessTokenExpiresIn);
    await prefs.remove(_kAccessTokenExpiresAt);
    await prefs.remove(_kSessionState);
    // También eliminar claves legacy
    await prefs.remove(_legacyUserEmail);
    await prefs.remove(_legacyUserId);
    await prefs.remove(_legacyUserType);
    await prefs.remove(_legacyUserName);
    await prefs.remove(_legacyUserPhone);
    await _revokeRemoteSession(access, refresh, requestId);
  }

  static Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    String? deviceUuid,
  }) async {
    try {
      final result = await _network.postJson(
        url: Uri.parse('${AppConfig.authServiceUrl}/login.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'email': email,
          'password': password,
          if (deviceUuid != null) 'device_uuid': deviceUuid,
        }),
        timeout: AppConfig.connectionTimeout,
      );

      if (!result.success) {
        final serverJson = result.json;
        if (serverJson != null) {
          return {
            'success': false,
            'message': serverJson['message']?.toString() ?? result.error?.userMessage ?? 'No pudimos iniciar sesión. Intenta nuevamente.',
            'error_code': serverJson['error_code']?.toString(),
            'data': serverJson['data'] is Map<String, dynamic> ? serverJson['data'] : null,
            'error_type': result.error?.type.name,
          };
        }

        return {
          'success': false,
          'message': result.error?.userMessage ?? 'No pudimos iniciar sesión. Intenta nuevamente.',
          'error_type': result.error?.type.name,
        };
      }

      if (result.json == null) {
        return {
          'success': false,
          'message': result.error?.userMessage ?? 'No pudimos iniciar sesión. Intenta nuevamente.',
          'error_type': result.error?.type.name,
        };
      }

      final Map<String, dynamic> data = result.json!;

      if (data['success'] == true) {
        try {
          if (data['data']?['admin'] != null) {
            final sessionData = Map<String, dynamic>.from(data['data']['admin']);
            _mergeAuthTokens(sessionData, data['data']);
            await saveSession(sessionData);
          } else if (data['data']?['user'] != null) {
            final sessionData = Map<String, dynamic>.from(data['data']['user']);
            _mergeAuthTokens(sessionData, data['data']);
            await saveSession(sessionData);
          }
        } catch (_) {}
        return data;
      }

      return {
        'success': false,
        'message': data['message']?.toString() ?? 'No pudimos validar tus credenciales.',
        'error_code': data['error_code']?.toString(),
        'data': data['data'] is Map<String, dynamic> ? data['data'] : null,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo completar el inicio de sesión. Verifica tu conexión e inténtalo de nuevo.',
      };
    }
  }

  static Future<Map<String, dynamic>> requestAccountDeletionCode({
    required int userId,
    required String email,
  }) async {
    try {
      final response = await authorizedRequest((authHeaders) => http.post(
        Uri.parse('${AppConfig.accountServiceUrl}/delete-request.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...authHeaders,
        },
        body: jsonEncode({
          'action': 'request_code',
          'user_id': userId,
          'email': email,
        }),
      ).timeout(AppConfig.connectionTimeout));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data;
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo enviar el código de eliminación.',
      };
    }
  }

  static Future<Map<String, dynamic>> confirmAccountDeletion({
    required int userId,
    required String email,
    required String verificationCode,
    required String userType,
    String? reason,
  }) async {
    try {
      final response = await authorizedRequest((authHeaders) => http.post(
        Uri.parse('${AppConfig.accountServiceUrl}/delete-request.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...authHeaders,
        },
        body: jsonEncode({
          'action': 'confirm',
          'user_id': userId,
          'email': email,
          'verification_code': verificationCode,
          'user_type': userType,
          'reason': reason,
        }),
      ).timeout(AppConfig.connectionTimeout));

      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo completar la eliminación de la cuenta.',
      };
    }
  }

  static Future<Map<String, dynamic>> reactivateAccount({
    required String email,
    String? password,
    String? idToken,
    String? accessToken,
  }) async {
    try {
      final body = <String, dynamic>{
        'email': email,
      };

      final trimmedPassword = password?.trim() ?? '';
      if (trimmedPassword.isNotEmpty) {
        body['password'] = trimmedPassword;
      }

      final trimmedIdToken = idToken?.trim() ?? '';
      if (trimmedIdToken.isNotEmpty) {
        body['id_token'] = trimmedIdToken;
      }

      final trimmedAccessToken = accessToken?.trim() ?? '';
      if (trimmedAccessToken.isNotEmpty) {
        body['access_token'] = trimmedAccessToken;
      }

      final response = await http.post(
        Uri.parse('${AppConfig.accountServiceUrl}/reactivate.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      );

      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo reactivar la cuenta.',
      };
    }
  }

  /// Consultar el estado del dispositivo antes de decidir el flujo de acceso
  static Future<Map<String, dynamic>> checkDevice({
    required String email,
    required String deviceUuid,
  }) async {
    try {
      final result = await _network.postJson(
        url: Uri.parse('${AppConfig.authServiceUrl}/check_device.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({'email': email, 'device_uuid': deviceUuid}),
        timeout: AppConfig.connectionTimeout,
      );

      if (!result.success || result.json == null) {
        return {
          'success': false,
          'message': result.error?.userMessage ?? 'No pudimos verificar el dispositivo.',
        };
      }

      return result.json!;
    } catch (e) {
      return {
        'success': false,
        'message': 'No pudimos verificar el dispositivo. Revisa tu conexión e intenta de nuevo.',
      };
    }
  }

  /// Verificar el código y, si corresponde, confiar en el dispositivo
  static Future<Map<String, dynamic>> verifyCodeAndTrustDevice({
    required String email,
    required String code,
    String? deviceUuid,
    bool markDeviceTrusted = false,
  }) async {
    try {
      final result = await _network.postJson(
        url: Uri.parse('${AppConfig.authServiceUrl}/verify_code.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'email': email,
          'code': code,
          if (deviceUuid != null) 'device_uuid': deviceUuid,
          'mark_device_trusted': markDeviceTrusted,
        }),
        timeout: AppConfig.connectionTimeout,
      );

      if (!result.success || result.json == null) {
        return {
          'success': false,
          'message': result.error?.userMessage ?? 'No pudimos validar el código.',
        };
      }

      return result.json!;
    } catch (e) {
      return {
        'success': false,
        'message': 'No pudimos validar el código. Revisa tu conexión e intenta de nuevo.',
      };
    }
  }

  /// Resetea la contraseña de un usuario (para flujo de olvidar contraseña)
  /// 
  /// [email] - Email del usuario
  /// [newPassword] - Nueva contraseña
  /// 
  static Future<Map<String, dynamic>> checkPasswordStatus({
    required int userId,
  }) async {
    try {
      final resp = await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/change_password.php'),
        headers: {
          ...await sessionAuthorizationHeaders(),
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'action': 'check_status',
          'user_id': userId,
        }),
      );

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data;
      }

      return {
        'success': false,
        'message': 'Error del servidor: ${resp.statusCode}',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo verificar el estado de la contraseña.',
      };
    }
  }

  static Future<Map<String, dynamic>> requestPasswordChangeCode({
    required int userId,
  }) async {
    try {
      final resp = await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/change_password.php'),
        headers: {
          ...await sessionAuthorizationHeaders(),
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'action': 'request_change_code',
          'user_id': userId,
        }),
      );

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data;
      }

      return {
        'success': false,
        'message': 'Error del servidor: ${resp.statusCode}',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo enviar el código de verificación.',
      };
    }
  }

  static Future<Map<String, dynamic>> changePasswordWithCode({
    required int userId,
    String? currentPassword,
    required String newPassword,
    required String verificationCode,
    bool isSettingNew = false,
  }) async {
    try {
      final body = <String, dynamic>{
        'action': 'change_password_with_code',
        'user_id': userId,
        'new_password': newPassword,
        'verification_code': verificationCode,
        'is_setting_new': isSettingNew,
      };

      if (!isSettingNew && currentPassword != null && currentPassword.isNotEmpty) {
        body['current_password'] = currentPassword;
      }

      final resp = await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/change_password.php'),
        headers: {
          ...await sessionAuthorizationHeaders(),
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data;
      }

      return {
        'success': false,
        'message': 'Error del servidor: ${resp.statusCode}',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo actualizar la contraseña.',
      };
    }
  }

  static Future<Map<String, dynamic>> verifyPasswordChangeCode({
    required int userId,
    required String verificationCode,
  }) async {
    try {
      final resp = await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/change_password.php'),
        headers: {
          ...await sessionAuthorizationHeaders(),
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode({
          'action': 'verify_change_code',
          'user_id': userId,
          'verification_code': verificationCode,
        }),
      );

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data;
      }

      return {
        'success': false,
        'message': 'Error del servidor: ${resp.statusCode}',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo validar el código de verificación.',
      };
    }
  }

  static Future<Map<String, dynamic>> changePassword({
    required int userId,
    String? currentPassword,
    required String newPassword,
    bool isSettingNew = false,
  }) async {
    try {
      final body = <String, dynamic>{
        'action': isSettingNew ? 'set_password' : 'change_password',
        'user_id': userId,
        'new_password': newPassword,
      };

      if (!isSettingNew && currentPassword != null && currentPassword.isNotEmpty) {
        body['current_password'] = currentPassword;
      }

      final resp = await http.post(
        Uri.parse('${AppConfig.authServiceUrl}/change_password.php'),
        headers: {
          ...await sessionAuthorizationHeaders(),
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
      );

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data;
      }

      return {
        'success': false,
        'message': 'Error del servidor: ${resp.statusCode}',
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo actualizar la contraseña.',
      };
    }
  }

  static Future<Map<String, dynamic>> registerDriverVehicle({
    required int userId, 
    required String type, 
    required String brand,
    required String model,
    required String year,
    required String color,
    required String plate,
    required String soatNumber,
    required String soatDate,
    required String tecnomecanicaNumber,
    required String tecnomecanicaDate,
    required String propertyCardNumber,
    required int companyId, // OBLIGATORIO - ya no permite null
  }) async {
    try {
      // Validar que companyId sea válido
      if (companyId <= 0) {
        return {
          'success': false, 
          'message': 'Debes seleccionar una empresa de transporte. Ya no se permite trabajar como independiente.'
        };
      }
      
      final Map<String, dynamic> body = {
        'conductor_id': userId, 
        'vehiculo_tipo': type,
        'vehiculo_marca': brand,
        'vehiculo_modelo': model,
        'vehiculo_anio': int.tryParse(year) ?? 2024,
        'vehiculo_color': color,
        'vehiculo_placa': plate,
        'soat_numero': soatNumber,
        'soat_vencimiento': soatDate,
        'tecnomecanica_numero': tecnomecanicaNumber,
        'tecnomecanica_vencimiento': tecnomecanicaDate,
        'tarjeta_propiedad_numero': propertyCardNumber,
        'empresa_id': companyId, // Siempre se envía
      };

      final response = await authorizedRequest(
        (authHeaders) => http.post(
        Uri.parse('${AppConfig.conductorServiceUrl}/update_vehicle.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...authHeaders,
        },
        body: jsonEncode(body),
        ).timeout(AppConfig.connectionTimeout),
      );

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      
      if (response.statusCode != 200) {
        return {'success': false, 'message': 'No pudimos guardar el vehículo.'};
      }
      return data;
    } catch (e) {
      print('Error registering vehicle: $e');
      return {'success': false, 'message': 'No pudimos guardar el vehículo. Revisa tu conexión.'};
    }
  }

  static Future<Map<String, dynamic>> uploadVehiclePhoto({
    required int conductorId,
    required String filePath,
  }) async {
    try {
      final filename = await DocumentUploadFile.filenameFor(filePath);
      if (filename.endsWith('.pdf')) {
        return {'success': false, 'message': 'Selecciona una imagen JPG, PNG o WEBP.'};
      }
      final uri = Uri.parse('${AppConfig.conductorServiceUrl}/upload_vehicle_photo.php');
      final response = await authorizedRequest((authHeaders) async {
        final request = http.MultipartRequest('POST', uri)
          ..headers.addAll(authHeaders)
          ..fields['conductor_id'] = conductorId.toString();
        request.files.add(await http.MultipartFile.fromPath('image', filePath, filename: filename));
        return http.Response.fromStream(await request.send());
      }).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      final message = switch (response.statusCode) {
        401 => 'Tu sesión venció. Inicia sesión de nuevo.',
        403 => 'No tienes permiso para guardar la foto.',
        _ => 'No pudimos guardar la foto del vehículo. Inténtalo de nuevo.',
      };
      return {'success': false, 'message': message};
    } on DocumentFileException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (_) {
      return {'success': false, 'message': 'No pudimos subir la foto. Revisa tu conexión e inténtalo de nuevo.'};
    }
  }

  static Future<List<Map<String, dynamic>>> searchCompanies(String query) async {
    try {
      // Permitir una consulta vacía para obtener las empresas
      // if (query.isEmpty) return []; 
      
      final response = await http.get(
        Uri.parse('${AppConfig.conductorServiceUrl}/search_companies.php?query=$query'),
        headers: {
          'Accept': 'application/json',
        },
      );
      
      if (response.statusCode == 200) {
         final data = jsonDecode(response.body) as Map<String, dynamic>;
         if (data['success'] == true && data['data'] != null) {
           return List<Map<String, dynamic>>.from(data['data']);
         }
      }
      return [];
    } catch (e) {
      print('Error searching companies: $e');
      return [];
    }
  }

  static Future<Map<String, dynamic>> registerDriverLicense({
    required int userId,
    required String licenseNumber,
    required String category,
    DateTime? issueDate,
    DateTime? expiryDate,
  }) async {
    try {
      final Map<String, dynamic> body = {
        'conductor_id': userId,
        'licencia_conduccion': licenseNumber,
        'licencia_expedicion': issueDate?.toIso8601String() ?? '2023-01-01',
        'licencia_vencimiento': expiryDate?.toIso8601String() ?? '2028-01-01',
        'licencia_categoria': category,
      };

      final response = await authorizedRequest(
        (authHeaders) => http.post(
        Uri.parse('${AppConfig.conductorServiceUrl}/update_license.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...authHeaders,
        },
        body: jsonEncode(body),
        ).timeout(AppConfig.connectionTimeout),
      );
      
      if (response.statusCode != 200) {
        final message = switch (response.statusCode) {
          401 => 'Tu sesión venció. Inicia sesión de nuevo para guardar la licencia.',
          403 => 'No tienes permiso para guardar la licencia.',
          _ => 'No pudimos guardar la licencia.',
        };
        return {'success': false, 'message': message};
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data;
    } catch (_) {
      return {
        'success': false,
        'message': 'No pudimos guardar la licencia. Revisa tu conexión e inténtalo de nuevo.',
      };
    }
  }

  static Future<List<Map<String, dynamic>>> getVehicleColors() async {
    try {
      final uris = [
        Uri.parse('${AppConfig.conductorServiceUrl}/vehicle_catalog.php?action=colors'),
        Uri.parse('${AppConfig.baseUrl}/utils/get_colors.php'),
      ];

      for (final uri in uris) {
        final response = await http.get(uri, headers: {'Accept': 'application/json'});
        if (response.statusCode != 200) {
          continue;
        }

        final parsed = _parseVehicleColorsResponse(response.body);
        if (parsed.isNotEmpty) {
          return parsed;
        }
      }

      return [];
    } catch (e) {
      print('Error getting colors: $e');
      return [];
    }
  }

  static List<Map<String, dynamic>> _parseVehicleColorsResponse(String body) {
    dynamic payload;
    try {
      payload = jsonDecode(body);
    } catch (_) {
      return [];
    }

    dynamic items;
    if (payload is Map<String, dynamic>) {
      if (payload['success'] == false) {
        return [];
      }
      items = payload['data'] ?? payload['colors'] ?? payload['result'];
    } else if (payload is List) {
      items = payload;
    }

    if (items is! List) {
      return [];
    }

    final normalized = <Map<String, dynamic>>[];
    for (final item in items) {
      if (item is! Map) {
        continue;
      }

      final map = Map<String, dynamic>.from(item);
      final name = (map['nombre'] ?? map['name'] ?? map['color'] ?? '')
          .toString()
          .trim();
      if (name.isEmpty) {
        continue;
      }

      map['name'] = name;
      map['nombre'] = name;
      normalized.add(map);
    }

    return normalized;
  }

  static Future<List<Map<String, dynamic>>> getVehicleBrands({
    required String vehicleType,
  }) async {
    try {
      final uri = Uri.parse('${AppConfig.conductorServiceUrl}/vehicle_catalog.php').replace(
        queryParameters: {
          'action': 'brands',
          'vehicle_type': vehicleType,
        },
      );

      final response = await http.get(uri, headers: {'Accept': 'application/json'});
      if (response.statusCode != 200) return [];

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['success'] == true && data['data'] is List) {
        return List<Map<String, dynamic>>.from(data['data']);
      }
      return [];
    } catch (e) {
      print('Error getting vehicle brands: $e');
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> getVehicleModels({
    required String vehicleType,
    required String brand,
    String? year,
    String? query,
  }) async {
    try {
      final params = <String, String>{
        'action': 'models',
        'vehicle_type': vehicleType,
        'brand': brand,
      };

      if (year != null && year.trim().isNotEmpty) {
        params['year'] = year.trim();
      }

      if (query != null && query.trim().isNotEmpty) {
        params['q'] = query.trim();
      }

      final uri = Uri.parse('${AppConfig.conductorServiceUrl}/vehicle_catalog.php').replace(
        queryParameters: params,
      );

      final response = await http.get(uri, headers: {'Accept': 'application/json'});
      if (response.statusCode != 200) return [];

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (data['success'] == true && data['data'] is List) {
        return List<Map<String, dynamic>>.from(data['data']);
      }
      return [];
    } catch (e) {
      print('Error getting vehicle models: $e');
      return [];
    }
  }




  // Subir documento del conductor
  static Future<Map<String, dynamic>> uploadDriverDocument({
    required int userId,
    required String docType,
    required String filePath,
  }) async {
    try {
      final filename = await DocumentUploadFile.filenameFor(filePath);
      final uri = Uri.parse('${AppConfig.conductorServiceUrl}/upload_documents.php');
      final normalizedType = docType == 'licencia_conduccion' ? 'licencia' : docType;
      final response = await authorizedRequest((authHeaders) async {
        final request = http.MultipartRequest('POST', uri)
          ..headers.addAll(authHeaders)
          ..fields['conductor_id'] = userId.toString()
          ..fields['tipo_documento'] = normalizedType;
        request.files.add(await http.MultipartFile.fromPath(
          'documento', filePath, filename: filename,
        ));
        return http.Response.fromStream(await request.send());
      }).timeout(const Duration(seconds: 60));

      Map<String, dynamic>? body;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } on FormatException {
        // El servidor puede devolver una respuesta sin JSON.
      }
      if (response.statusCode == 200 && body?['success'] == true) {
        return body!;
      }
      final message = switch (response.statusCode) {
        401 => 'Tu sesión venció. Inicia sesión de nuevo para subir el documento.',
        403 => 'No tienes permiso para subir este documento.',
        409 => 'Guarda primero los datos del vehículo.',
        413 => 'El archivo supera el tamaño permitido.',
        415 => 'Usa una imagen JPG, PNG, WEBP o un PDF válido.',
        _ => switch (body?['error_code']) {
          'FILE_MISSING' => 'No se recibió el archivo. Selecciónalo de nuevo.',
          'FILE_TOO_LARGE' => 'El archivo supera el tamaño permitido.',
          'UNSUPPORTED_FORMAT' => 'Usa una imagen JPG, PNG, WEBP o un PDF válido.',
          'STORAGE_UNAVAILABLE' => 'No se pudo almacenar el documento. Inténtalo de nuevo.',
          'DOCUMENT_CONFIGURATION_REQUIRED' => 'El servicio de documentos requiere una actualización. Contacta a soporte.',
          _ => 'No pudimos guardar el documento. Inténtalo de nuevo.',
        },
      };
      return {'success': false, 'message': message};
    } on DocumentFileException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (_) {
      return {
        'success': false,
        'message': 'No pudimos subir el documento. Revisa tu conexión e inténtalo de nuevo.',
      };
    }
  }

  // Verificar biometría
  static Future<Map<String, dynamic>> verifyBiometrics({
    required int userId,
    required String selfiePath,
  }) async {
    try {
      final uri = Uri.parse('${AppConfig.conductorServiceUrl}/verify_biometrics.php');
      final response = await authorizedRequest((headers) async {
        final request = http.MultipartRequest('POST', uri)..headers.addAll(headers);
        request.fields['conductor_id'] = userId.toString();
        request.files.add(await http.MultipartFile.fromPath('selfie', selfiePath));
        return http.Response.fromStream(await request.send());
      }).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {'success': false, 'message': 'No pudimos verificar tu identidad. Revisa tu sesión e inténtalo de nuevo.'};
    } catch (e) {
      print('verifyBiometrics: Exception caught: $e');
      return {'success': false, 'message': 'Error: $e'};
    }
  }
  
  /// Obtiene el perfil y el estado del conductor.
  static Future<Map<String, dynamic>?> getDriverProfile({required int userId}) async {
    try {
      final response = await authorizedRequest(
        (headers) => http.get(
          Uri.parse('${AppConfig.conductorServiceUrl}/get_profile.php?conductor_id=$userId'),
          headers: {'Accept': 'application/json', ...headers},
        ).timeout(const Duration(seconds: 10)),
      );
      
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return data;
      }
      return null;
    } catch (e) {
      print('getDriverProfile error: $e');
      return null;
    }
  }

  /// Actualizar perfil de usuario (nombre, apellido, foto)
  /// 
  /// [userId] - ID del usuario a actualizar
  /// [nombre] - Nuevo nombre (opcional)
  /// [apellido] - Nuevo apellido (opcional)
  /// [fotoPath] - Ruta local del archivo de imagen (opcional)
  /// 
  /// Retorna un Map con 'success', 'message' y 'data' (usuario actualizado)
  static Future<Map<String, dynamic>> updateProfile({
    required int userId,
    String? nombre,
    String? apellido,
    String? fotoPath,
    bool? deletePhoto,
  }) async {
    try {
      final uri = Uri.parse('${AppConfig.authServiceUrl}/update_profile.php');
      
      final response = await authorizedRequest((headers) async {
        final request = http.MultipartRequest('POST', uri)
          ..headers.addAll(headers)
          ..fields['user_id'] = userId.toString();
        if (nombre != null && nombre.isNotEmpty) request.fields['nombre'] = nombre;
        if (apellido != null && apellido.isNotEmpty) request.fields['apellido'] = apellido;
        if (deletePhoto == true) request.fields['delete_foto'] = 'true';
        if (fotoPath != null && fotoPath.isNotEmpty && deletePhoto != true) {
          request.files.add(await http.MultipartFile.fromPath('foto', fotoPath));
        }
        return http.Response.fromStream(await request.send()).timeout(const Duration(seconds: 30));
      });
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        
        // Si la actualización fue exitosa, actualizar también la sesión local
        if (data['success'] == true && data['data']?['user'] != null) {
          final updatedUser = data['data']['user'] as Map<String, dynamic>;
          // Obtener sesión actual y merge con nuevos datos
          final currentSession = await getSavedSession();
          if (currentSession != null) {
            final mergedSession = {
              ...currentSession,
              // Combinar los campos de updatedUser, incluida foto_perfil
              ...updatedUser,
            };
            await saveSession(mergedSession);
          }
        }
        
        return data;
      } else {
        // Intentar parsear error del servidor
        try {
          final errorData = jsonDecode(response.body) as Map<String, dynamic>;
          return {
            'success': false,
            'message': errorData['message'] ?? 'Error del servidor: ${response.statusCode}',
          };
        } catch (_) {
          return {
            'success': false,
            'message': 'Error del servidor: ${response.statusCode}',
          };
        }
      }
    } catch (e) {
      print('updateProfile error: $e');
      return {
        'success': false,
        'message': 'Error de conexión: $e',
      };
    }
  }

  /// Construir URL completa para una imagen de R2
  /// 
  /// [r2Key] - Clave/path de la imagen en R2 (ej: "profile/123_1234567890.jpg")
  /// También maneja URLs legacy con r2_proxy.php de dominios antiguos
  /// Retorna la URL completa para acceder a la imagen via r2_proxy.php
  static String getR2ImageUrl(String? r2Key) {
    if (r2Key == null || r2Key.isEmpty) {
      return '';
    }
    
    String finalKey = r2Key;
    
    // Extraer la clave R2 de las URL antiguas de r2_proxy.php
    if (r2Key.contains('r2_proxy.php') && r2Key.contains('key=')) {
      try {
        final uri = Uri.parse(r2Key);
        final extractedKey = uri.queryParameters['key'];
        if (extractedKey != null && extractedKey.isNotEmpty) {
          finalKey = extractedKey;
        }
      } catch (_) {}
    }
    
    // Si la URL completa es válida y no es local, devolverla
    if (finalKey.startsWith('http') && 
        !finalKey.contains('192.168.') && 
        !finalKey.contains('localhost') &&
        !finalKey.contains('r2_proxy.php')) {
      return finalKey;
    }
    
    // Si es una URL antigua, extraer solo la ruta
    if (finalKey.startsWith('http')) {
      final uri = Uri.tryParse(finalKey);
      if (uri != null && uri.path.isNotEmpty) {
        String path = uri.path;
        // Eliminar el prefijo /viax/backend si está presente
        if (path.startsWith('/viax/backend/')) {
          path = path.substring('/viax/backend/'.length);
        } else if (path.startsWith('/')) {
          path = path.substring(1);
        }
        finalKey = path;
      }
    }
    
    // Eliminar la barra inicial si está presente
    final cleanKey = finalKey.startsWith('/') ? finalKey.substring(1) : finalKey;
    
    // Construir la URL mediante r2_proxy.php
    return '${AppConfig.baseUrl}/r2_proxy.php?key=${Uri.encodeComponent(cleanKey)}';
  }
}
