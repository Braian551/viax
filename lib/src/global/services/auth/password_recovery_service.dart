import 'dart:convert';

import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/core/network/network_request_executor.dart';

class PasswordRecoveryService {
  static const _network = NetworkRequestExecutor();

  static Future<Map<String, dynamic>> request(
    String action,
    Map<String, dynamic> values,
  ) async {
    final response = await _network.postJson(
      url: Uri.parse('${AppConfig.authServiceUrl}/password_reset.php'),
      headers: const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
      body: jsonEncode({'action': action, ...values}),
    );
    return response.json ??
        {
          'success': false,
          'message': 'Servicio no disponible. Intenta nuevamente.',
        };
  }
}
