import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:viax/src/theme/app_colors.dart';

/// Imágenes del indicador direccional utilizadas por el indicador nativo de Mapbox.
class DriverNavigationMarker {
  DriverNavigationMarker._();

  static const double arrowSize = 64;

  static Future<({Uint8List arrow, Uint8List transparent})>? _images;

  static Future<({Uint8List arrow, Uint8List transparent})> images() =>
      _images ??= _createImages();

  /// Dibuja la misma flecha en la vista de conducción y en el mapa libre.
  static void paintArrow(ui.Canvas canvas, {bool shadow = false}) {
    final path = ui.Path()
      ..moveTo(30, 7)
      ..quadraticBezierTo(32, 4, 34, 7)
      ..lineTo(59, 50)
      ..quadraticBezierTo(61, 55, 56, 54)
      ..lineTo(32, 48)
      ..lineTo(8, 54)
      ..quadraticBezierTo(3, 55, 5, 50)
      ..close();
    if (shadow) canvas.drawShadow(path, const ui.Color(0x66000000), 3, true);
    canvas.drawPath(path, ui.Paint()..color = AppColors.primary);
    canvas.drawPath(
      path,
      ui.Paint()
        ..color = const ui.Color(0xFFFFFFFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeJoin = ui.StrokeJoin.round,
    );
  }

  static Future<({Uint8List arrow, Uint8List transparent})>
  _createImages() async {
    final recorder = ui.PictureRecorder();
    // Mapbox interpreta los píxeles de la imagen según la densidad de pantalla.
    final views = ui.PlatformDispatcher.instance.views;
    final density = views.isEmpty ? 1.0 : views.first.devicePixelRatio;
    final pixels = (arrowSize * density).round();
    final canvas = ui.Canvas(recorder)..scale(pixels / 64);
    paintArrow(canvas, shadow: true);
    final picture = recorder.endRecording();
    final image = await picture.toImage(pixels, pixels);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();

    final emptyRecorder = ui.PictureRecorder();
    ui.Canvas(emptyRecorder);
    final emptyPicture = emptyRecorder.endRecording();
    final emptyImage = await emptyPicture.toImage(1, 1);
    final emptyData = await emptyImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    emptyImage.dispose();
    emptyPicture.dispose();
    if (data == null || emptyData == null) {
      throw StateError('No se pudo crear el indicador del conductor');
    }
    return (
      arrow: data.buffer.asUint8List(),
      transparent: emptyData.buffer.asUint8List(),
    );
  }
}
