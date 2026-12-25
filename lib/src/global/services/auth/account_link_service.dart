import 'dart:convert';

import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/core/network/network_request_executor.dart';
import 'package:viax/src/global/services/auth/apple_auth_service.dart';
import 'package:viax/src/global/services/auth/google_auth_service.dart';
import 'package:viax/src/global/services/auth/user_service.dart';

class AccountLinkService {
  static const _network = NetworkRequestExecutor();

  static Future<Map<String, dynamic>> request(
    String action, {
    bool authenticated = false,
    Map<String, dynamic> values = const {},
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (authenticated) ...await UserService.sessionAuthorizationHeaders(),
    };
    if (authenticated && !headers.containsKey('Authorization')) {
      throw const FormatException(
        'Tu sesión venció. Inicia sesión nuevamente.',
      );
    }
    final response = await _network.postJson(
      url: Uri.parse('${AppConfig.authServiceUrl}/methods.php'),
      headers: headers,
      body: jsonEncode({'action': action, ...values}),
      requireDataPayload: false,
    );
    return response.json ??
        {
          'success': false,
          'message': 'No pudimos completar la solicitud. Inténtalo nuevamente.',
        };
  }

  static Future<Map<String, dynamic>?> proof(
    String method, {
    required String challenge,
    required bool authenticated,
    String purpose = 'verify',
  }) async {
    if (method == 'google') return GoogleAuthService.credentialForLinking();
    if (method == 'apple') {
      final response = await request(
        'prepare',
        authenticated: authenticated,
        values: {'challenge': challenge, 'purpose': purpose},
      );
      final nonce = response['data']?['nonce'];
      if (response['success'] != true || nonce is! String) {
        throw FormatException(
          response['message']?.toString() ?? 'No pudimos preparar Apple.',
        );
      }
      return AppleAuthService.credentialForNonce(nonce);
    }
    return null;
  }

  static String message(Map<String, dynamic> result) =>
      result['message']?.toString() ?? 'No pudimos completar la solicitud.';
}
