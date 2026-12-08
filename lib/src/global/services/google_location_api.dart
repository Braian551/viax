import 'dart:convert';

import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/core/network/network_request_executor.dart';

import 'auth/user_service.dart';

class GoogleLocationApi {
  static const _network = NetworkRequestExecutor();

  static Future<NetworkRequestResult> query(
    String operation,
    Map<String, dynamic> params,
  ) async {
    Future<NetworkRequestResult> send() async => _network.postJson(
      url: Uri.parse('${AppConfig.baseUrl}/geo/google.php'),
      headers: {
        'Content-Type': 'application/json',
        ...await UserService.sessionAuthorizationHeaders(),
      },
      body: jsonEncode({'operation': operation, 'params': params}),
      timeout: const Duration(seconds: 8),
    );

    final result = await send();
    if (result.statusCode == 401 && await UserService.refreshAuthorization()) {
      return send();
    }
    return result;
  }
}
