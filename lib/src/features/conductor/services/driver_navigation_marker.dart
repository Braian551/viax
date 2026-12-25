import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:viax/src/theme/app_colors.dart';

/// Imágenes del indicador direccional utilizadas por el indicador nativo de Mapbox.
class DriverNavigationMarker {
  DriverNavigationMarker._();

  static Future<({Uint8List arrow, Uint8List transparent})>? _images;

  static Future<({Uint8List arrow, Uint8List transparent})> images() =>
      _images ??= _createImages();

  static Future<({Uint8List arrow, Uint8List transparent})>
  _createImages() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final path = ui.Path()
      ..moveTo(32, 7)
      ..lineTo(53, 51)
      ..quadraticBezierTo(54, 55, 49, 53)
      ..lineTo(32, 44)
      ..lineTo(15, 53)
      ..quadraticBezierTo(10, 55, 11, 51)
      ..close();
    canvas.drawPath(
      path,
      ui.Paint()
        ..color = const ui.Color(0xFFFFFFFF)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeJoin = ui.StrokeJoin.round,
    );
    canvas.drawPath(path, ui.Paint()..color = AppColors.primaryDark);
    final picture = recorder.endRecording();
    final image = await picture.toImage(64, 64);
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
