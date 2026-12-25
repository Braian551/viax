import '../../../core/config/app_config.dart';
import '../../../global/services/auth/user_service.dart';

/// Servicio para subir documentos del conductor
/// Soporta imágenes (jpg, jpeg, png, webp) hasta 5MB y PDFs hasta 10MB
class DocumentUploadService {
  /// Sube un documento/foto al servidor
  /// 
  /// [conductorId] - ID del conductor
  /// [tipoDocumento] - Tipo: 'licencia', 'soat', 'tecnomecanica', 'tarjeta_propiedad', 'seguro'
  /// [imagePath] - Ruta local del archivo a subir (imagen o PDF)
  /// 
  /// Retorna la URL relativa del documento subido o null si hay error
  static Future<String?> uploadDocument({
    required int conductorId,
    required String tipoDocumento,
    required String imagePath,
  }) async {
    final result = await UserService.uploadDriverDocument(
      userId: conductorId,
      docType: tipoDocumento,
      filePath: imagePath,
    );
    final data = result['data'];
    if (result['success'] == true && data is Map) {
      return data['url']?.toString();
    }
    return null;
  }

  /// Retorna un Map con el tipo de documento y su URL
  static Future<Map<String, String?>> uploadMultipleDocuments({
    required int conductorId,
    Map<String, String>? documents,
  }) async {
    final results = <String, String?>{};

    if (documents == null || documents.isEmpty) {
      return results;
    }

    for (final entry in documents.entries) {
      final tipoDocumento = entry.key;
      final imagePath = entry.value;

      final url = await uploadDocument(
        conductorId: conductorId,
        tipoDocumento: tipoDocumento,
        imagePath: imagePath,
      );

      results[tipoDocumento] = url;
      
      // Pausa entre cargas para no saturar el servidor
      await Future.delayed(const Duration(milliseconds: 300));
    }

    return results;
  }

  /// Obtiene la URL completa del documento
  static String getDocumentUrl(String relativeUrl) {
    if (relativeUrl.startsWith('http')) {
      return relativeUrl;
    }

    // Si parece ser un archivo de R2 (profile/, imagenes/, pdfs/), usar el proxy
    if (relativeUrl.startsWith('profile/') || 
        relativeUrl.startsWith('imagenes/') || 
        relativeUrl.startsWith('pdfs/')) {
       // Asegurarse de que no estamos duplicando la query del proxy si ya viene
       if (relativeUrl.contains('r2_proxy.php')) return '${AppConfig.baseUrl}/$relativeUrl';
       
       return '${AppConfig.baseUrl}/r2_proxy.php?key=$relativeUrl';
    }

    return '${AppConfig.baseUrl}/$relativeUrl';
  }

  /// Valida que el tipo de documento sea válido
  static bool isValidDocumentType(String tipo) {
    const validTypes = [
      'licencia',
      'soat',
      'tecnomecanica',
      'tarjeta_propiedad',
    ];
    return validTypes.contains(tipo);
  }
}
