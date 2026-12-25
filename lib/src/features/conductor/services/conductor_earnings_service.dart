import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/config/app_config.dart';
import '../../../global/services/auth/user_service.dart';

/// Modelo para las ganancias
class EarningsModel {
  final double total;
  final double totalCobrado;
  final int totalViajes;
  final double promedioPorViaje;
  final double comisionPeriodo;
  final double comisionAdeudada;
  final double comisionPromedioPorcentaje;
  final List<EarningsDayModel> desgloseDiario;

  EarningsModel({
    required this.total,
    this.totalCobrado = 0,
    required this.totalViajes,
    required this.promedioPorViaje,
    this.comisionPeriodo = 0,
    this.comisionAdeudada = 0,
    this.comisionPromedioPorcentaje = 10.0,
    required this.desgloseDiario,
  });

  factory EarningsModel.fromJson(Map<String, dynamic> json) {
    return EarningsModel(
      total: double.tryParse(json['total']?.toString() ?? '0') ?? 0.0,
      totalCobrado: double.tryParse(json['total_cobrado']?.toString() ?? '0') ?? 0.0,
      totalViajes: int.tryParse(json['total_viajes']?.toString() ?? '0') ?? 0,
      promedioPorViaje: double.tryParse(json['promedio_por_viaje']?.toString() ?? '0') ?? 0.0,
        comisionPeriodo: double.tryParse(
          json['comision_empresa_periodo']?.toString() ??
            json['comision_periodo']?.toString() ??
            '0',
          ) ??
          0.0,
        comisionAdeudada: double.tryParse(
          json['comision_empresa_adeudada']?.toString() ??
            json['comision_adeudada']?.toString() ??
            '0',
          ) ??
          0.0,
        comisionPromedioPorcentaje: double.tryParse(
          json['comision_empresa_promedio_porcentaje']?.toString() ??
            json['comision_promedio_porcentaje']?.toString() ??
            '10',
          ) ??
          10.0,
      desgloseDiario: (json['desglose_diario'] as List?)
          ?.map((item) => EarningsDayModel.fromJson(item))
          .toList() ?? [],
    );
  }

  /// Porcentaje que el conductor recibe (100 - comisión)
  double get porcentajeGanancia => 100.0 - comisionPromedioPorcentaje;
}

/// Modelo para las ganancias por día
class EarningsDayModel {
  final String fecha;
  final double ganancias;
  final double comision;
  final int viajes;

  EarningsDayModel({
    required this.fecha,
    required this.ganancias,
    this.comision = 0,
    required this.viajes,
  });

  factory EarningsDayModel.fromJson(Map<String, dynamic> json) {
    return EarningsDayModel(
      fecha: json['fecha']?.toString() ?? '',
      ganancias: double.tryParse(json['ganancias']?.toString() ?? '0') ?? 0.0,
      comision: double.tryParse(json['comision']?.toString() ?? '0') ?? 0.0,
      viajes: int.tryParse(json['viajes']?.toString() ?? '0') ?? 0,
    );
  }
}

/// Servicio para gestionar las ganancias del conductor
/// 
/// NOTA: Redundante con ConductorRemoteDataSource.
/// Se mantiene por compatibilidad.
class ConductorEarningsService {
  /// URL base del microservicio de conductores
  static String get _baseUrl => AppConfig.baseUrl;

  /// Obtener ganancias del conductor
  static Future<Map<String, dynamic>> getEarnings({
    required int conductorId,
    DateTime? fechaInicio,
    DateTime? fechaFin,
    bool allHistory = false,
  }) async {
    try {
      // Las fechas se envían en formato de calendario.
      final inicio = fechaInicio?.toIso8601String().split('T')[0] ?? 
                     DateTime.now().toIso8601String().split('T')[0];
      final fin = fechaFin?.toIso8601String().split('T')[0] ?? 
                  DateTime.now().toIso8601String().split('T')[0];

      final url = Uri.parse('$_baseUrl/conductor/get_ganancias.php').replace(
        queryParameters: {
          'conductor_id': conductorId.toString(),
          if (allHistory) 'periodo': 'todos',
          if (!allHistory) 'fecha_inicio': inicio,
          if (!allHistory) 'fecha_fin': fin,
        },
      );

      // La sesión puede renovarse y la consulta se reintenta una sola vez si vence.
      final response = await UserService.authorizedRequest(
        (authHeaders) => http.get(
          url,
          headers: {
            'Accept': 'application/json',
            ...authHeaders,
          },
        ).timeout(const Duration(seconds: 15)),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        
        if (data['success'] == true && data['ganancias'] != null) {
          return {
            'success': true,
            'ganancias': EarningsModel.fromJson(data['ganancias']),
            'periodo': data['periodo'],
            'message': data['message'] ?? 'Ganancias obtenidas exitosamente',
          };
        } else {
          return {
            'success': false,
            'ganancias': EarningsModel(
              total: 0,
              totalViajes: 0,
              promedioPorViaje: 0,
              desgloseDiario: [],
            ),
            'message': data['message'] ?? 'Error al obtener ganancias',
          };
        }
      } else {
        return {
          'success': false,
          'ganancias': EarningsModel(
            total: 0,
            totalViajes: 0,
            promedioPorViaje: 0,
            desgloseDiario: [],
          ),
          'message': response.statusCode == 401
              ? 'Tu sesión venció. Inicia sesión para consultar tus comisiones.'
              : 'No pudimos consultar tus comisiones. Inténtalo de nuevo.',
        };
      }
    } catch (_) {
      return {
        'success': false,
        'ganancias': EarningsModel(
          total: 0,
          totalViajes: 0,
          promedioPorViaje: 0,
          desgloseDiario: [],
        ),
        'message': 'No pudimos consultar las ganancias. Inténtalo de nuevo.',
      };
    }
  }

  /// Obtener ganancias para hoy
  static Future<Map<String, dynamic>> getTodayEarnings({
    required int conductorId,
  }) async {
    final today = DateTime.now();
    return await getEarnings(
      conductorId: conductorId,
      fechaInicio: today,
      fechaFin: today,
    );
  }

  /// Obtener ganancias de la semana
  static Future<Map<String, dynamic>> getWeekEarnings({
    required int conductorId,
  }) async {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));
    return await getEarnings(
      conductorId: conductorId,
      fechaInicio: weekAgo,
      fechaFin: now,
    );
  }

  /// Obtener ganancias del mes
  static Future<Map<String, dynamic>> getMonthEarnings({
    required int conductorId,
  }) async {
    final now = DateTime.now();
    final monthAgo = DateTime(now.year, now.month - 1, now.day);
    return await getEarnings(
      conductorId: conductorId,
      fechaInicio: monthAgo,
      fechaFin: now,
    );
  }

  /// Consulta todos los días con ganancias registradas hasta hoy.
  static Future<Map<String, dynamic>> getHistoricalEarnings({
    required int conductorId,
  }) => getEarnings(conductorId: conductorId, allHistory: true);
}
