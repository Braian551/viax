import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';

void main() {
  test('recupera el avance en rutas con muchos vértices cercanos', () {
    final geometry = [
      for (var i = 0; i <= 200; i++) LatLng(6.25 + i * 0.000005, -75.56),
    ];
    final progress = DriverRouteProgress(
      geometry,
      [geometry.first, geometry[150], geometry.last],
    );

    progress.update(geometry[100], 5);

    expect(progress.matchedSegment, isNotNull);
    expect(progress.progressMeters, greaterThan(50));
    expect(progress.nextManeuverIndex, 1);
  });

  test('conserva brevemente la indicación ante una lectura GPS imprecisa', () {
    const geometry = [
      LatLng(6.25, -75.56),
      LatLng(6.251, -75.56),
      LatLng(6.252, -75.56),
    ];
    final progress = DriverRouteProgress(geometry, geometry);
    progress.update(const LatLng(6.2501, -75.56), 5);
    final distance = progress.nextManeuverMeters;

    progress.update(const LatLng(6.2501, -75.56), 80);

    expect(progress.nextManeuverIndex, 1);
    expect(progress.nextManeuverMeters, distance);
    expect(progress.matchedSegment, isNull);

    progress.update(const LatLng(6.2501, -75.55), 5);
    expect(progress.nextManeuverIndex, isNull);
  });
}
