import 'package:http/http.dart' as http;
import 'package:viax/src/core/config/app_config.dart';
import 'package:viax/src/global/services/auth/user_service.dart';

class CompanySessionHttp {
  static Future<http.Response> get(Uri uri, {http.Client? client}) async {
    final send = client?.get ?? http.get;

    Future<http.Response> request() async => send(
      uri,
      headers: {
        'Accept': 'application/json',
        ...await UserService.sessionAuthorizationHeaders(),
      },
    ).timeout(AppConfig.connectionTimeout);

    final response = await request();
    if (response.statusCode == 401 &&
        await UserService.refreshAuthorization()) {
      return request();
    }
    return response;
  }
}
