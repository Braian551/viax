import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/conductor_profile_model.dart';
import '../models/driver_license_model.dart';
import '../models/vehicle_model.dart';
import 'document_upload_service.dart';
import '../../../core/config/app_config.dart';
import '../../../global/services/auth/user_service.dart';

class ConductorProfileSessionException implements Exception {
  const ConductorProfileSessionException();
}

/// Servicio para gestiÃ³n de perfil de conductor
/// 
/// NOTA: Este servicio es redundante con ConductorRemoteDataSource.
/// Se mantiene por compatibilidad con cÃ³digo legacy.
class ConductorProfileService {
  /// URL base del microservicio de conductores
  static String get baseUrl => AppConfig.conductorServiceUrl;

  /// Obtener perfil completo del conductor
  static Future<ConductorProfileModel?> getProfile(int conductorId) async {
    try {
      final response = await UserService.authorizedRequest(
        (headers) => http.get(
          Uri.parse('$baseUrl/get_profile.php?conductor_id=$conductorId'),
          headers: {'Accept': 'application/json', ...headers},
        ).timeout(AppConfig.connectionTimeout),
      );

      if (response.statusCode == 401) {
        throw const ConductorProfileSessionException();
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['success'] == true && data['profile'] != null) {
          return ConductorProfileModel.fromJson(data['profile']);
        }
      }
      return null;
    } on ConductorProfileSessionException {
      rethrow;
    } catch (e) {
      print('Error obteniendo perfil del conductor: $e');
      return null;
    }
  }

  /// Actualizar perfil completo
  static Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> data) async {
    try {
      final response = await UserService.authorizedRequest((headers) => http.post(
        Uri.parse('$baseUrl/update_profile.php'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...headers,
        },
        body: jsonEncode(data),
      ).timeout(AppConfig.connectionTimeout));


      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'success': false, 'message': 'No pudimos guardar los cambios. Inténtalo de nuevo.'};
    } catch (e) {
      print('Error actualizando perfil: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Registrar o actualizar licencia de conducciÃ³n
  static Future<Map<String, dynamic>> updateLicense({
    required int conductorId,
    required DriverLicenseModel license,
  }) async {
    try {
      final response = await UserService.authorizedRequest(
        (authHeaders) => http.post(
          Uri.parse('$baseUrl/update_license.php'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            ...authHeaders,
          },
          body: jsonEncode({
            'conductor_id': conductorId,
            ...license.toJson(),
          }),
        ).timeout(AppConfig.connectionTimeout),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return _writeFailure(response.statusCode);
    } catch (_) {
      return {
        'success': false,
        'message': 'No pudimos guardar los cambios. Revisa tu conexión e inténtalo de nuevo.',
      };
    }
  }

  /// Registrar o actualizar vehículo
  static Future<Map<String, dynamic>> updateVehicle({
    required int conductorId,
    required VehicleModel vehicle,
  }) async {
    try {
      final empresaId = vehicle.empresaId ?? await UserService.getCurrentEmpresaId();

      if (empresaId == null || empresaId <= 0) {
        return {
          'success': false,
          'message': 'Debes seleccionar una empresa de transporte'
        };
      }

      final payload = {
        'conductor_id': conductorId,
        ...vehicle.toJson(),
        'empresa_id': empresaId,
      };

      final response = await UserService.authorizedRequest(
        (authHeaders) => http.post(
          Uri.parse('$baseUrl/update_vehicle.php'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
            ...authHeaders,
          },
          body: jsonEncode(payload),
        ).timeout(AppConfig.connectionTimeout),
      );

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return _writeFailure(response.statusCode);
    } catch (_) {
      return {
        'success': false,
        'message': 'No pudimos guardar los cambios. Revisa tu conexión e inténtalo de nuevo.',
      };
    }
  }

  static Map<String, dynamic> _writeFailure(int statusCode) {
    final message = switch (statusCode) {
      401 => 'Tu sesión venció. Inicia sesión de nuevo para guardar los cambios.',
      403 => 'No tienes permiso para guardar estos cambios.',
      _ => 'No pudimos guardar los cambios. Inténtalo de nuevo.',
    };
    return {'success': false, 'message': message};
  }

  /// Subir foto de documento
  static Future<Map<String, dynamic>> uploadDocument({
    required int conductorId,
    required String documentType,
    required File imageFile,
  }) async {
    try {
      final url = await DocumentUploadService.uploadDocument(
        conductorId: conductorId,
        tipoDocumento: documentType == 'licencia_conduccion' ? 'licencia' : documentType,
        imagePath: imageFile.path,
      );
      return url == null
          ? {'success': false, 'message': 'No pudimos subir el documento.'}
          : {'success': true, 'file_url': url};
    } catch (e) {
      print('Error subiendo documento: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Enviar perfil para verificaciÃ³n
  static Future<Map<String, dynamic>> submitForVerification(int conductorId) async {
    try {
      final response = await UserService.authorizedRequest(
        (headers) => http.post(
          Uri.parse('$baseUrl/submit_verification.php'),
          headers: {'Content-Type': 'application/json', 'Accept': 'application/json', ...headers},
          body: jsonEncode({'conductor_id': conductorId}),
        ).timeout(AppConfig.connectionTimeout),
      );
      if (response.statusCode == 200 || response.statusCode == 422) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return _writeFailure(response.statusCode);
    } catch (e) {
      print('Error enviando para verificaciÃ³n: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Obtener estado de verificaciÃ³n
  static Future<Map<String, dynamic>> getVerificationStatus(int conductorId) async {
    try {
      final response = await UserService.authorizedRequest(
        (headers) => http.get(
          Uri.parse('$baseUrl/get_verification_status.php?conductor_id=$conductorId'),
          headers: {'Accept': 'application/json', ...headers},
        ).timeout(AppConfig.connectionTimeout),
      );

      print('Verification status response (${response.statusCode}): ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          return data;
        }
      }
      return {'success': false};
    } catch (e) {
      print('Error obteniendo estado de verificaciÃ³n: $e');
      return {'success': false};
    }
  }

  /// Verificar si el conductor tiene perfil completo
  static Future<bool> hasCompleteProfile(int conductorId) async {
    try {
      final profile = await getProfile(conductorId);
      return profile?.isProfileComplete ?? false;
    } catch (e) {
      print('Error verificando perfil completo: $e');
      return false;
    }
  }

  /// Obtener documentos pendientes
  static Future<List<String>> getPendingDocuments(int conductorId) async {
    try {
      final profile = await getProfile(conductorId);
      return profile?.documentosPendientes ?? [];
    } catch (e) {
      print('Error obteniendo documentos pendientes: $e');
      return [];
    }
  }

  /// Obtener detalles de la empresa vinculada
  static Future<Map<String, dynamic>?> getCompanyDetails(int empresaId) async {
    try {
      final response = await http.post(
        Uri.parse('${AppConfig.baseUrl}/user/get_company_details.php'),
        headers: {'Accept': 'application/json', 'Content-Type': 'application/json'},
        body: jsonEncode({'empresa_id': empresaId}),
      ).timeout(AppConfig.connectionTimeout);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['success'] == true) {
          final company = data['data'] ?? data['empresa'];
          if (company is Map) return Map<String, dynamic>.from(company);
        }
      }
      return null;
    } catch (e) {
      print('Error obteniendo detalles de empresa: $e');
      return null;
    }
  }
}
