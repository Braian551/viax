import 'dart:convert';

import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'driver_navigation_camera.dart';

/// Indicador 3D alimentado por las mismas muestras que la cámara.
class DriverNavigationPuckRenderer {
  DriverNavigationPuckRenderer(this.style);

  final StyleManager style;

  /// Escala uniforme en pantalla para mantener la flecha proporcionada a la ruta.
  static const List<double> viewportScale = [16.0, 16.0, 16.0];

  /// Corrige el frente del GLB para alinearlo con el rumbo de avance.
  static const double forwardOffsetDegrees = -90.0;

  static double rotationForBearing(double bearing) =>
      (bearing + forwardOffsetDegrees + 360) % 360;

  static const List<double> nativeRotation = [0.0, 0.0, forwardOffsetDegrees];
  static const _source = 'viax-driver-puck-source';
  static const _layer = 'viax-driver-puck-layer';
  bool _ready = false;

  bool get ready => _ready;

  Future<void> initialize() async {
    await style.addSource(
      GeoJsonSource(
        id: _source,
        data: '{"type":"FeatureCollection","features":[]}',
      ),
    );
    try {
      await style.addLayer(
        ModelLayer(
          id: _layer,
          sourceId: _source,
          slot: 'top',
          modelId: 'asset://assets/models/driver_navigation_puck_contact.glb',
          modelType: ModelType.LOCATION_INDICATOR,
          modelScaleMode: ModelScaleMode.VIEWPORT,
          modelScale: viewportScale,
          modelRotationExpression: ['get', 'rotation'],
          modelTranslation: [0.0, 0.0, 0.5],
          modelElevationReference: ModelElevationReference.GROUND,
          modelCastShadows: false,
          modelReceiveShadows: false,
          modelEmissiveStrength: 1.0,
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
    final rotation = rotationForBearing(pose.bearing);
    await style.setStyleSourceProperty(
      _source,
      'data',
      jsonEncode({
        'type': 'Feature',
        'geometry': {
          'type': 'Point',
          'coordinates': [pose.position.longitude, pose.position.latitude],
        },
        'properties': {
          'rotation': [0.0, 0.0, rotation],
        },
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
  }
}
