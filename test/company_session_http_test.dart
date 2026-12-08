import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/features/company/data/datasources/company_remote_datasource.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'tarifas y conductores autorizan la consulta y leen sus colecciones',
    () async {
      SharedPreferences.setMockInitialValues({
        'viax_access_token': 'fixture-token',
      });
      final paths = <String>[];
      final client = MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer fixture-token');
        expect(request.url.queryParameters['empresa_id'], '2');
        paths.add(request.url.pathSegments.last);
        final isPricing = request.url.path.endsWith('/pricing.php');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': isPricing
                ? {
                    'precios': [
                      {'tipo_vehiculo': 'moto'},
                    ],
                  }
                : {
                    'conductores': [
                      {'id': 11},
                    ],
                  },
          }),
          200,
          headers: {'Content-Type': 'application/json'},
        );
      });
      addTearDown(client.close);
      final source = CompanyRemoteDataSourceImpl(client: client);
      expect((await source.getPricing(2)).single['tipo_vehiculo'], 'moto');
      expect((await source.getDrivers(2)).single['id'], 11);
      expect(paths, ['pricing.php', 'drivers.php']);
    },
  );
}
