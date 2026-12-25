import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'driver_navigation_mode.dart';

/// Geometría de maniobras en metros sobre la ruta de Directions.
class DriverRouteGeometry {
  static const _earthRadius = 6371000.0;

  static List<double> coordinate(LatLng p) => [p.longitude, p.latitude];

  static Map<String, Object> collection(List<Map<String, Object?>> features) =>
      {'type': 'FeatureCollection', 'features': features};

  static Map<String, Object?> feature(
    String type,
    Object coordinates, [
    Map<String, Object?> properties = const {},
  ]) => {
    'type': 'Feature',
    'properties': properties,
    'geometry': {'type': type, 'coordinates': coordinates},
  };

  static LatLng _offset(LatLng p, double bearing, double meters) {
    final angle = bearing * math.pi / 180;
    final lat = p.latitude * math.pi / 180;
    final d = meters / _earthRadius;
    final targetLat = math.asin(
      math.sin(lat) * math.cos(d) +
          math.cos(lat) * math.sin(d) * math.cos(angle),
    );
    final lon =
        p.longitude * math.pi / 180 +
        math.atan2(
          math.sin(angle) * math.sin(d) * math.cos(lat),
          math.cos(d) - math.sin(lat) * math.sin(targetLat),
        );
    return LatLng(
      targetLat * 180 / math.pi,
      (lon * 180 / math.pi + 540) % 360 - 180,
    );
  }

  /// El cuerpo sigue los vértices originales y la punta se orienta al último tramo.
  static ({
    Map<String, Object?> body,
    Map<String, Object?> head,
    Map<String, Object?> symbol,
  })? arrow(
    DriverRouteProgress route,
    double offset, {
    double? nextOffset,
  }) {
    final end = math.min(
      route.lengthMeters,
      math.min(
        offset + 12,
        nextOffset == null ? double.infinity : (offset + nextOffset) / 2,
      ),
    );
    final start = math.max(0.0, offset - 22);
    final headLength = math.min(5.0, (end - start) / 3);
    if (headLength < 1.5) return null;
    final tip = route.pointAt(end);
    final base = route.pointAt(end - headLength);
    final bearing = const Distance().bearing(base, tip);
    final left = _offset(base, bearing - 90, headLength * .62);
    final right = _offset(base, bearing + 90, headLength * .62);
    final body = route.section(start, end - headLength + .5);
    if (body.length < 2) return null;
    return (
      body: feature('LineString', body.map(coordinate).toList()),
      head: feature('Polygon', [
        [left, tip, right, left].map(coordinate).toList(),
      ]),
      // El símbolo se dibuja sobre las capas de línea y conserva el rumbo vial.
      symbol: feature('Point', coordinate(tip), {
        'bearing': bearing,
        'scaleAtZoom17':
            headLength * 512 * math.pow(2, 17) /
            (2 * math.pi * _earthRadius *
                math.cos(tip.latitude * math.pi / 180) * 18),
      }),
    );
  }
}
