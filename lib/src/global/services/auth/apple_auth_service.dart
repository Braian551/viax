import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/core/network/network_request_executor.dart';
import 'package:viax/src/global/services/auth/user_service.dart';

class AppleAuthService {
  static const _channel = MethodChannel('com.viaxtechnology.viax/apple_sign_in');
  static const _network = NetworkRequestExecutor();

  static bool get isAvailable =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static Future<Map<String, dynamic>?> credentialForNonce(String nonce) async {
    if (!isAvailable) return null;
    try {
      return await _channel.invokeMapMethod<String, dynamic>('authorize', {'nonce': nonce});
    } on PlatformException catch (error) {
      if (error.code == 'cancelled') return null;
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> signIn({
    String? deviceUuid,
    bool link = false,
  }) async {
    if (!isAvailable) {
      return {'success': false, 'message': 'Apple no está disponible en este dispositivo.'};
    }
    try {
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (link) ...await UserService.sessionAuthorizationHeaders(),
      };
      if (link && !headers.containsKey('Authorization')) {
        return {'success': false, 'message': 'Vuelve a iniciar sesión antes de vincular Apple.'};
      }
      final intent = link ? 'link' : 'login';
      final challenge = await _network.postJson(
        url: Uri.parse('${AppConfig.authServiceUrl}/apple/challenge.php'),
        headers: headers,
        body: jsonEncode({'intent': intent}),
      );
      final data = challenge.json?['data'];
      if (!challenge.success || data is! Map ||
          data['challenge_id'] is! String || data['nonce'] is! String) {
        return {
          'success': false,
          'message': challenge.json?['message'] ?? 'El acceso con Apple no está disponible.',
        };
      }
      final credential = await _channel.invokeMapMethod<String, dynamic>(
        'authorize', {'nonce': data['nonce']},
      );
      if (credential == null) {
        return {'success': false, 'message': 'Apple no devolvió credenciales.'};
      }
      final response = await _network.postJson(
        url: Uri.parse('${AppConfig.authServiceUrl}/apple/callback.php'),
        headers: headers,
        body: jsonEncode({
          'intent': intent,
          'challenge_id': data['challenge_id'],
          'identity_token': credential['identity_token'],
          'authorization_code': credential['authorization_code'],
          'name': {'given': credential['given'], 'family': credential['family']},
          if (deviceUuid != null) 'device_uuid': deviceUuid,
        }),
      );
      final body = response.json;
      if (!response.success || body == null || body['success'] != true) {
        return {
          'success': false,
          'message': body?['message'] ?? 'No pudimos completar el acceso con Apple.',
          'error_code': body?['error_code'],
          'data': body?['data'],
        };
      }
      if (link) return {'success': true, 'message': body['message']};
      final payload = body['data'];
      if (payload is! Map || payload['user'] is! Map) {
        return {'success': false, 'message': 'La respuesta del servidor es inválida.'};
      }
      final user = Map<String, dynamic>.from(payload['user'] as Map);
      final session = <String, dynamic>{
        ...user,
        for (final key in ['access_token', 'refresh_token', 'expires_in'])
          if (payload[key] != null) key: payload[key],
      };
      return {
        'success': true,
        'user': user,
        'session_data': session,
        'is_new_user': payload['is_new_user'] == true,
        'requires_phone': payload['requires_phone'] == true,
      };
    } on PlatformException catch (error) {
      if (error.code == 'cancelled') return {'success': false, 'cancelled': true};
      return {'success': false, 'message': error.message ?? 'No se pudo abrir Apple.'};
    } catch (_) {
      return {'success': false, 'message': 'No pudimos completar el acceso con Apple.'};
    }
  }

  static Future<void> endSession() async {
    await UserService.clearSession();
  }
}
