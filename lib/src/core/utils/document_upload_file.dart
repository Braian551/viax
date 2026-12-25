import 'dart:io';

class DocumentFileException implements Exception {
  const DocumentFileException(this.message);

  final String message;
}

/// Prepara un nombre coherente con el contenido que valida el servidor.
class DocumentUploadFile {
  static Future<String> filenameFor(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const DocumentFileException(
        'El archivo seleccionado ya no está disponible. Selecciónalo de nuevo.',
      );
    }

    final length = await file.length();
    if (length == 0) {
      throw const DocumentFileException('El archivo seleccionado está vacío.');
    }
    final reader = await file.open();
    late final List<int> header;
    try {
      header = await reader.read(12);
    } finally {
      await reader.close();
    }

    final extension = extensionForHeader(header);
    if (extension == null) {
      throw const DocumentFileException(
        'Usa una imagen JPG, PNG, WEBP o un PDF válido.',
      );
    }
    final limit = (extension == 'pdf' ? 10 : 5) * 1024 * 1024;
    if (length > limit) {
      throw DocumentFileException(
        extension == 'pdf'
            ? 'El PDF supera el límite de 10 MB.'
            : 'La imagen supera el límite de 5 MB.',
      );
    }
    return 'documento.$extension';
  }

  static String? extensionForHeader(List<int> bytes) {
    bool startsWith(List<int> signature) {
      if (bytes.length < signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[i] != signature[i]) return false;
      }
      return true;
    }

    if (startsWith([0xff, 0xd8, 0xff])) return 'jpg';
    if (startsWith([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))
      return 'png';
    if (bytes.length >= 12 &&
        startsWith([0x52, 0x49, 0x46, 0x46]) &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'webp';
    }
    if (startsWith([0x25, 0x50, 0x44, 0x46, 0x2d])) return 'pdf';
    return null;
  }
}
