import 'dart:convert';

import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'driver_navigation_camera.dart';

/// Indicador 3D alimentado por las mismas muestras que la cámara.
class DriverNavigationPuckRenderer {
  DriverNavigationPuckRenderer(this.style);

  final StyleManager style;

  /// Escala uniforme en pantalla para mantener la flecha proporcionada a la ruta.
  static const List<double> viewportScale = [24.0, 24.0, 24.0];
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
          modelId: 'asset://assets/models/driver_navigation_puck.glb',
          modelType: ModelType.LOCATION_INDICATOR,
          modelScaleMode: ModelScaleMode.VIEWPORT,
          modelScale: viewportScale,
          modelRotationExpression: ['get', 'rotation'],
          modelTranslation: [0.0, 0.0, 0.5],
          modelElevationReference: ModelElevationReference.GROUND,
          modelCastShadows: true,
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
    // El frente del modelo VIAX apunta al eje X local.
    final rotation = (pose.bearing - 90 + 360) % 360;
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
