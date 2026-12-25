import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/core/network/network_request_executor.dart';
import 'package:viax/src/core/network/app_network_exception.dart';
import 'package:viax/src/global/services/auth/user_service.dart';

/// Servicio para autenticación con Google OAuth
///
/// Implementa flujo de autenticación nativo con Google Sign-In SDK
/// compatible con Android, iOS y Web.
class GoogleAuthService {
  static const NetworkRequestExecutor _network = NetworkRequestExecutor();

  // Google OAuth Configuration - Web Client ID (para serverClientId en el SDK)
  // Este es el client ID del tipo "Web application" de Google Cloud Console
  // Se usa para obtener el id_token que el backend puede verificar
  static String? _cachedWebClientId;

  /// Obtiene el Web Client ID desde el backend o usa el fallback
  static Future<String> _getWebClientId() async {
    if (_cachedWebClientId != null) {
      return _cachedWebClientId!;
    }

    try {
      final result = await _network.getJson(
        url: Uri.parse('${AppConfig.authServiceUrl}/google/client_config.php'),
        headers: {'Accept': 'application/json'},
        timeout: const Duration(seconds: 5),
      );

      if (result.success && result.json != null) {
        final data = result.json!;
        if (data['success'] == true &&
            data['config'] != null &&
            data['config']['web_client_id'] != null) {
          _cachedWebClientId = data['config']['web_client_id'].toString();
          debugPrint('Web Client ID cargado desde backend');
          return _cachedWebClientId!;
        }
      }
    } catch (e) {
      debugPrint('Error cargando config de Google: $e');
    }

    // Fallback hardcodeado (por si el backend no está disponible)
    // Web Client ID del proyecto viax-81a5e
    _cachedWebClientId =
        '879318355876-ii7g05sqsun2fijeqe9mik186a3fbisb.apps.googleusercontent.com';
    return _cachedWebClientId!;
  }

  /// Crea instancia de Google Sign-In con el client ID configurado
  static Future<GoogleSignIn> _getGoogleSignIn() async {
    final webClientId = await _getWebClientId();
    return GoogleSignIn(
      scopes: ['email', 'profile', 'openid'],
      serverClientId: webClientId,
    );
  }

  /// Solicita una identidad para verificar o vincular una cuenta.
  static Future<Map<String, dynamic>?> credentialForLinking() async {
    final signIn = await _getGoogleSignIn();
    await signIn.signOut();
    final account = await _requestAccount(signIn);
    if (account == null) return null;
    final token = (await account.authentication).idToken;
    if (token == null || token.isEmpty) return null;
    return {'id_token': token};
  }

  /// Reconoce la cancelación o el rechazo explícito del consentimiento.
  static bool isSignInCancellation(PlatformException error) {
    final code = error.code.trim().toLowerCase();
    if (const {
      'sign_in_canceled',
      'sign_in_cancelled',
      'access_denied',
    }.contains(code)) {
      return true;
    }
    if (code != 'sign_in_failed') return false;
    final details = error.details;
    return (details is String && details.trim().toLowerCase() == 'access_denied') ||
        error.message?.trim().toLowerCase() == 'access_denied';
  }

  // El SDK puede informar una cancelación como excepción en iOS.
  static Future<GoogleSignInAccount?> _requestAccount(GoogleSignIn signIn) async {
    try {
      return await signIn.signIn();
    } on PlatformException catch (error) {
      if (isSignInCancellation(error)) return null;
      rethrow;
    }
  }

  /// Inicia sesión con Google usando el SDK nativo
  /// Retorna un Map con la información del usuario si es exitoso
  static Future<Map<String, dynamic>> signInWithGoogle({
    String? deviceUuid,
  }) async {
    try {
      // Obtener instancia de Google Sign-In
      final googleSignIn = await _getGoogleSignIn();

      // Cerrar sesión previa si existe (para permitir cambiar de cuenta)
      await googleSignIn.signOut();

      // Iniciar flujo de Google Sign-In
      final GoogleSignInAccount? googleUser = await _requestAccount(googleSignIn);

      if (googleUser == null) {
        // Usuario canceló el login
        return {
          'success': false,
          'message': 'Inicio de sesión cancelado',
          'cancelled': true,
        };
      }

      // Obtener tokens de autenticación
      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final String? idToken = googleAuth.idToken;

      debugPrint('ID Token obtenido: ${idToken != null ? 'Sí' : 'No'}');

      if (idToken == null || idToken.isEmpty) {
        return {
          'success': false,
          'message': 'No se pudo obtener el token de autenticación',
        };
      }

      // Enviar token al backend para verificación y registro/login
      final result = await _sendTokenToBackend(
        idToken: idToken,
        deviceUuid: deviceUuid,
      );

      if (result['success'] != true) {
        return {...result, 'email': googleUser.email, 'id_token': idToken};
      }

      return result;
    } on PlatformException catch (error) {
      debugPrint('Error de Google Sign-In: ${error.code}');
      return {
        'success': false,
        'message': 'No pudimos iniciar sesión con Google. Inténtalo nuevamente.',
      };
    } catch (e) {
      debugPrint('Error en Google Sign-In: ${e.runtimeType}');
      final networkError = AppNetworkException.fromError(e);
      final message = networkError.type == AppNetworkErrorType.business ||
              networkError.type == AppNetworkErrorType.unknown
          ? 'No pudimos iniciar sesión con Google. Inténtalo nuevamente.'
          : networkError.userMessage;
      return {'success': false, 'message': message};
    }
  }

  /// Envía el token al backend para verificación
  static Future<Map<String, dynamic>> _sendTokenToBackend({
    required String idToken,
    String? deviceUuid,
  }) async {
    try {
      final body = <String, dynamic>{'id_token': idToken};
      if (deviceUuid != null) {
        body['device_uuid'] = deviceUuid;
      }

      final result = await _network.postJson(
        url: Uri.parse('${AppConfig.authServiceUrl}/google/callback.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: jsonEncode(body),
        timeout: AppConfig.connectionTimeout,
        requireDataPayload: false,
      );

      if (result.json != null) {
        final data = result.json!;

        if (data['success'] == true && data['data'] != null) {
          final userData = data['data'];
          final user = userData['user'];
          Map<String, dynamic>? sessionData;

          if (user != null) {
            sessionData = Map<String, dynamic>.from(user);
            for (final key in ['access_token', 'refresh_token', 'expires_in']) {
              if (userData[key] != null) {
                sessionData[key] = userData[key];
              }
            }
          }

          return {
            'success': true,
            'message': data['message'] ?? 'Autenticación exitosa',
            'user': user,
            'session_data': sessionData,
            'is_new_user': userData['is_new_user'] ?? false,
            'requires_phone':
                userData['requires_phone'] ??
                user?['requiere_telefono'] ??
                false,
            'error_code': data['error_code']?.toString(),
            'data': userData,
          };
        }

        return {
          'success': false,
          'message':
              data['message']?.toString() ??
              result.error?.userMessage ??
              'No fue posible validar tu cuenta de Google.',
          'error_code': data['error_code']?.toString(),
          'data': data['data'],
        };
      }

      if (!result.success) {
        return {
          'success': false,
          'message':
              result.error?.userMessage ??
              'No fue posible validar tu cuenta de Google.',
        };
      }

      return {
        'success': false,
        'message': 'No fue posible validar tu cuenta de Google.',
      };
    } catch (e) {
      debugPrint('Error enviando token al backend: $e');
      final networkError = AppNetworkException.fromError(e);
      return {'success': false, 'message': networkError.userMessage};
    }
  }

  /// Cierra la sesión de Google
  static Future<void> signOut() async {
    try {
      final googleSignIn = await _getGoogleSignIn();
      await googleSignIn.signOut();
    } catch (e) {
      debugPrint('Error cerrando sesión de Google: $e');
    }
  }

  /// Verifica si hay una sesión de Google activa
  static Future<bool> isSignedIn() async {
    final googleSignIn = await _getGoogleSignIn();
    return await googleSignIn.isSignedIn();
  }

  /// Actualiza el número de teléfono del usuario
  /// Requerido después del registro con Google si no tiene teléfono
  static Future<Map<String, dynamic>> updatePhone({
    required int userId,
    required String phone,
  }) async {
    try {
      final session = await UserService.getSavedSession();
      final token = session?['access_token']?.toString();
      if (token == null || token.isEmpty) {
        return {
          'success': false,
          'message': 'Vuelve a iniciar sesión para completar tu teléfono.',
        };
      }
      final result = await _network.postJson(
        url: Uri.parse('${AppConfig.authServiceUrl}/update_phone.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
        },
        body: jsonEncode({'user_id': userId, 'phone': phone}),
        timeout: AppConfig.connectionTimeout,
        requireDataPayload: false,
      );

      if (!result.success || result.json == null) {
        return {
          'success': false,
          'message':
              result.error?.userMessage ??
              'No pudimos actualizar tu teléfono. Intenta nuevamente.',
        };
      }

      final data = result.json!;

      if (data['success'] == true && data['data'] != null) {
        final user = data['data']['user'];

        if (user != null) {
          final sessionData = Map<String, dynamic>.from(user);
          for (final key in ['access_token', 'refresh_token', 'expires_in']) {
            if (data['data'][key] != null) {
              sessionData[key] = data['data'][key];
            }
          }
          await UserService.saveSession(sessionData);
        }

        return {
          'success': true,
          'message': data['message'] ?? 'Teléfono actualizado',
          'user': user,
        };
      }

      return {
        'success': false,
        'message':
            data['message'] ??
            'No pudimos actualizar tu teléfono. Intenta nuevamente.',
      };
    } catch (e) {
      debugPrint('Error actualizando teléfono: $e');
      final networkError = AppNetworkException.fromError(e);
      return {'success': false, 'message': networkError.userMessage};
    }
  }

  /// Verifica si el usuario actual necesita ingresar su teléfono
  static Future<bool> checkRequiresPhone() async {
    try {
      final session = await UserService.getSavedSession();
      if (session == null) return false;

      // Si ya tiene teléfono en la sesión local, no requiere
      if (session['telefono'] != null &&
          session['telefono'].toString().isNotEmpty) {
        return false;
      }

      // Verificar en el servidor
      final profile = await UserService.getProfile(
        userId: session['id'] as int?,
        email: session['email'] as String?,
      );

      if (profile != null && profile['user'] != null) {
        final user = profile['user'];
        final telefono = user['telefono'];
        return telefono == null || telefono.toString().isEmpty;
      }

      return true;
    } catch (e) {
      debugPrint('Error verificando teléfono requerido: $e');
      return false;
    }
  }
}
