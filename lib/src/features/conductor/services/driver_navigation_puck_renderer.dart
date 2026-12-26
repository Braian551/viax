import 'dart:convert';
import 'dart:ui' as ui;

import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'driver_navigation_camera.dart';

/// Indicador gráfico alimentado por las mismas muestras que la cámara.
class DriverNavigationPuckRenderer {
  DriverNavigationPuckRenderer(this.style);

  final StyleManager style;

  static const _source = 'viax-driver-puck-source';
  static const _layer = 'viax-driver-puck-layer';
  static const _image = 'viax-driver-puck-image';
  bool _ready = false;

  bool get ready => _ready;

  /// El dibujo apunta al norte y gira según el rumbo geográfico.
  static double rotationForBearing(double bearing) =>
      bearing.isFinite ? bearing % 360 : 0;

  /// La sombra y la flecha se dibujan juntas para compartir cada movimiento.
  static Future<MbxImage> _createImage() async {
    const size = 128;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final outline = ui.Path()
      ..moveTo(60, 17)
      ..quadraticBezierTo(64, 11, 68, 17)
      ..lineTo(109, 94)
      ..quadraticBezierTo(113, 102, 104, 100)
      ..lineTo(67, 89)
      ..quadraticBezierTo(64, 88, 61, 89)
      ..lineTo(24, 100)
      ..quadraticBezierTo(15, 102, 19, 94)
      ..close();

    canvas.save();
    canvas.translate(1, 6);
    canvas.drawPath(outline, ui.Paint()..color = const ui.Color(0x66000000));
    canvas.restore();
    canvas.save();
    canvas.translate(0, 3);
    canvas.drawPath(outline, ui.Paint()..color = const ui.Color(0xFFBCC7D3));
    canvas.restore();
    canvas.drawPath(outline, ui.Paint()..color = const ui.Color(0xFFF5F8FC));

    final center = ui.Path()
      ..moveTo(62, 22)
      ..quadraticBezierTo(64, 18, 66, 22)
      ..lineTo(103, 92)
      ..lineTo(67, 83)
      ..quadraticBezierTo(64, 82, 61, 83)
      ..lineTo(25, 92)
      ..close();
    canvas.drawPath(center, ui.Paint()..color = const ui.Color(0xFF2196F3));

    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(size, size);
      try {
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (bytes == null) throw StateError('No se pudo crear el indicador');
        return MbxImage(
          width: size,
          height: size,
          data: bytes.buffer.asUint8List(),
        );
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  Future<void> initialize() async {
    try {
      final image = await _createImage();
      await style.addStyleImage(_image, 2.0, image, false, [], [], null);
      await style.addSource(
        GeoJsonSource(
          id: _source,
          data: '{"type":"FeatureCollection","features":[]}',
        ),
      );
      // El símbolo permanece visible sobre edificios y no depende de cargar un GLB.
      await style.addLayer(
        SymbolLayer(
          id: _layer,
          sourceId: _source,
          slot: 'top',
          iconImage: _image,
          iconSize: 1,
          iconAnchor: IconAnchor.CENTER,
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          iconKeepUpright: false,
          iconPitchAlignment: IconPitchAlignment.VIEWPORT,
          iconRotationAlignment: IconRotationAlignment.MAP,
          iconRotateExpression: ['get', 'bearing'],
          iconEmissiveStrength: 1,
        ),
      );
      _ready = true;
    } catch (_) {
      await dispose();
      rethrow;
    }
  }

  Future<void> update(DriverCameraPose pose) async {
    if (!_ready) return;
    await style.setStyleSourceProperty(
      _source,
      'data',
      jsonEncode({
        'type': 'Feature',
        'geometry': {
          'type': 'Point',
          'coordinates': [pose.position.longitude, pose.position.latitude],
        },
        'properties': {'bearing': rotationForBearing(pose.bearing)},
      }),
    );
  }

  Future<void> dispose() async {
    _ready = false;
    try {
      await style.removeStyleLayer(_layer);
    } catch (_) {}
    try {
      await style.removeStyleSource(_source);
    } catch (_) {}
    try {
      await style.removeStyleImage(_image);
    } catch (_) {}
  }
}
