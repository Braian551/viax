import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/global/services/auth/user_service.dart';

enum LegalStatus { idle, checking, accepted, notAccepted, errorFallback }

class LegalProvider extends ChangeNotifier {
  LegalStatus _status = LegalStatus.idle;
  String? _currentRequiredVersion;
  String? _lastAcceptedVersion;
  String? _lastError;
  bool _initialized = false;
  bool _hasAcceptedAnyVersion = false;
  bool _sessionExpired = false;

  LegalStatus get status => _status;
  String? get currentRequiredVersion => _currentRequiredVersion;
  String? get lastAcceptedVersion => _lastAcceptedVersion;
  String? get lastError => _lastError;
  bool get hasAcceptedAnyVersion => _hasAcceptedAnyVersion;
  bool get isAccepted => _status == LegalStatus.accepted;
  bool get isChecking => _status == LegalStatus.checking;
  bool get initialized => _initialized;
  bool get sessionExpired => _sessionExpired;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    notifyListeners();
  }

  /// Verifica la versión contra el backend
  Future<LegalStatus> checkLegalStatus({
    required String role,
    required int userId,
  }) async {
    _status = LegalStatus.checking;
    _lastError = null;
    _sessionExpired = false;
    _currentRequiredVersion = null;
    _lastAcceptedVersion = null;
    _hasAcceptedAnyVersion = false;
    notifyListeners();

    try {
      Future<http.Response> request() async => http
          .get(
            Uri.parse(
              '${AppConfig.baseUrl}/legal/current_version.php',
            ).replace(queryParameters: {'role': role, 'user_id': '$userId'}),
            headers: await UserService.sessionAuthorizationHeaders(),
          )
          .timeout(const Duration(seconds: 4));

      var response = await request();
      if (response.statusCode == 401 &&
          await UserService.refreshAuthorization()) {
        response = await request();
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _currentRequiredVersion = data['current_version'];
          _lastAcceptedVersion = data['last_accepted_version']?.toString();
          _hasAcceptedAnyVersion =
              data['has_any_acceptance'] == true ||
              (_lastAcceptedVersion != null &&
                  _lastAcceptedVersion!.isNotEmpty);
          if (data['accepted_current_version'] is! bool) {
            _currentRequiredVersion = null;
            _sessionExpired = true;
            _status = LegalStatus.errorFallback;
            _lastError = 'No pudimos validar tu sesión. Intenta nuevamente.';
          } else {
            _status = data['accepted_current_version'] == true
                ? LegalStatus.accepted
                : LegalStatus.notAccepted;
          }
        } else {
          _status = LegalStatus.errorFallback;
          _lastError = data['message']?.toString();
        }
      } else {
        _status = LegalStatus.errorFallback;
        _sessionExpired = response.statusCode == 401;
        _lastError = _sessionExpired
            ? 'No pudimos validar tu sesión. Intenta nuevamente.'
            : 'No se pudo validar el estado legal (HTTP ${response.statusCode}).';
      }
    } catch (e) {
      debugPrint('[LegalProvider] Network Error: $e');
      _status = LegalStatus.errorFallback;
      _lastError = 'Error de red al validar estado legal.';
    }

    notifyListeners();
    return _status;
  }

  /// Obtiene la versión legal vigente por rol sin cambiar el estado del provider.
  Future<String?> fetchCurrentVersion({required String role}) async {
    try {
      final response = await http
          .get(
            Uri.parse(
              '${AppConfig.baseUrl}/legal/current_version.php',
            ).replace(queryParameters: {'role': role}),
          )
          .timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data['success'] == true) {
        final version = data['current_version']?.toString();
        if (version != null && version.isNotEmpty) {
          _currentRequiredVersion = version;
          return version;
        }
      }
      return null;
    } catch (e) {
      debugPrint('[LegalProvider] Version Error: $e');
      return null;
    }
  }

  /// Registra la aceptación en el backend.
  Future<bool> acceptTerms({
    required int userId,
    required String role,
    required String deviceId,
    required String version,
  }) async {
    _status = LegalStatus.checking;
    _lastError = null;
    _sessionExpired = false;
    notifyListeners();

    try {
      Future<http.Response> request() async => http
          .post(
            Uri.parse('${AppConfig.baseUrl}/legal/accept.php'),
            headers: {
              'Content-Type': 'application/json',
              ...await UserService.sessionAuthorizationHeaders(),
            },
            body: jsonEncode({
              'user_id': userId,
              'role': role,
              'version': version,
              'device_id': deviceId,
            }),
          )
          .timeout(const Duration(seconds: 10));

      var response = await request();
      if (response.statusCode == 401 &&
          await UserService.refreshAuthorization()) {
        response = await request();
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['accepted'] == true) {
          _currentRequiredVersion = version;
          _lastAcceptedVersion = version;
          _hasAcceptedAnyVersion = true;
          _status = LegalStatus.accepted;
          notifyListeners();
          return true;
        }
        _lastError =
            data['message']?.toString() ??
            'No se pudo registrar la aceptación.';
      } else {
        try {
          final data = jsonDecode(response.body);
          _lastError = data['message']?.toString();
          _sessionExpired = response.statusCode == 401;
          if (_sessionExpired || response.statusCode == 409) {
            _currentRequiredVersion = null;
          }
        } catch (_) {
          _lastError =
              'No se pudo registrar la aceptación (HTTP ${response.statusCode}).';
        }
      }
    } catch (e) {
      debugPrint('[LegalProvider] Accept Error: $e');
      _lastError = 'Error de red al registrar aceptación.';
    }

    _status = LegalStatus.notAccepted;
    notifyListeners();
    return false;
  }

  /// Permite resetear el estado (ej: logout)
  void reset() {
    _status = LegalStatus.idle;
    _currentRequiredVersion = null;
    _lastAcceptedVersion = null;
    _lastError = null;
    _hasAcceptedAnyVersion = false;
    _initialized = false;
    _sessionExpired = false;
    notifyListeners();
  }
}
