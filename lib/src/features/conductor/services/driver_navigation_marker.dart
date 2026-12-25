import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:viax/src/theme/app_colors.dart';

/// Imágenes del indicador direccional utilizadas por el indicador nativo de Mapbox.
class DriverNavigationMarker {
  DriverNavigationMarker._();

  static const double arrowSize = 48;

  static Future<({Uint8List arrow, Uint8List transparent})>? _images;

  static Future<({Uint8List arrow, Uint8List transparent})> images() =>
      _images ??= _createImages();

  /// Dibuja la misma flecha en la vista de conducción y en el mapa libre.
  static void paintArrow(ui.Canvas canvas, {bool shadow = false}) {
    // La cara inferior y las dos caras superiores dan volumen a la flecha.
    final path = ui.Path()
      ..moveTo(28, 16)
      ..quadraticBezierTo(32, 11, 36, 16)
      ..lineTo(57, 40)
      ..quadraticBezierTo(60, 44, 55, 44)
      ..lineTo(35, 40)
      ..quadraticBezierTo(32, 39, 29, 40)
      ..lineTo(9, 44)
      ..quadraticBezierTo(4, 44, 7, 40)
      ..close();
    if (shadow) {
      canvas.save();
      canvas.translate(0, 4);
      canvas.drawShadow(path, const ui.Color(0x66000000), 3, true);
      canvas.restore();
    }
    canvas.save();
    canvas.translate(0, 4);
    canvas.drawPath(path, ui.Paint()..color = const ui.Color(0xFFB0BEC5));
    canvas.restore();
    canvas.drawPath(path, ui.Paint()..color = AppColors.primary);
    canvas.save();
    canvas.clipPath(path);
    final leftFace = ui.Path()
      ..moveTo(0, 0)
      ..lineTo(32, 0)
      ..lineTo(32, 39)
      ..lineTo(0, 48)
      ..close();
    canvas.drawPath(
      leftFace,
      ui.Paint()
        ..color = ui.Color.lerp(
          AppColors.primary,
          const ui.Color(0xFFFFFFFF),
          0.25,
        )!,
    );
    canvas.restore();
    canvas.drawPath(
      path,
      ui.Paint()
        ..color = const ui.Color(0xFFFFFFFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 2.6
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
