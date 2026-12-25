import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';
import 'package:viax/src/features/conductor/services/driver_route_geometry.dart';
import 'package:viax/src/global/services/mapbox_service.dart';

void main() {
  // Geometría sintética cerca de Medellín para comprobar giros sin consultar una API.
  const points = [
    LatLng(6.2500, -75.5600),
    LatLng(6.2505, -75.5600),
    LatLng(6.2510, -75.5600),
    LatLng(6.2510, -75.5595),
    LatLng(6.2510, -75.5590),
    LatLng(6.2515, -75.5590),
  ];

  test('el progreso no retrocede por ruido ni avanza con GPS impreciso', () {
    final route = DriverRouteProgress(points, [
      points.first,
      points[2],
      points[4],
    ]);
    route.update(points[1], 5);
    final progress = route.progressMeters;
    expect(progress, greaterThan(0));
    expect(route.nextManeuverIndex, 1);
    route.update(points.first, 5);
    expect(route.progressMeters, progress);
    route.update(points[3], 80);
    expect(route.progressMeters, progress);
    expect(route.nextManeuverIndex, isNull);
    route.update(points[3], 5);
    expect(route.progressMeters, greaterThan(progress));
    expect(route.nextManeuverIndex, 2);
  });

  test('la sección y la flecha conservan los vértices del giro', () {
    final route = DriverRouteProgress(points, [
      points.first,
      points[2],
      points[4],
    ]);
    final turn = route.maneuverOffset(1)!;
    final following = route.maneuverOffset(2)!;
    final section = route.section(turn - 20, turn + 12);
    expect(section, contains(points[2]));
    final arrow = DriverRouteGeometry.arrow(
      route,
      turn,
      nextOffset: following,
    )!;
    expect(arrow.body['geometry'], isA<Map>());
    expect((arrow.body['geometry'] as Map)['type'], 'LineString');
    expect((arrow.head['geometry'] as Map)['type'], 'Polygon');
    expect((arrow.symbol['geometry'] as Map)['type'], 'Point');
    final properties = arrow.symbol['properties'] as Map;
    expect(properties['bearing'], inInclusiveRange(-180, 360));
    expect(properties['scaleAtZoom17'], greaterThan(0));
    expect(DriverRouteGeometry.arrow(route, 0, nextOffset: 1), isNull);
  });

  test('omite anotaciones que no coinciden con los segmentos', () {
    MapboxRoute parse(List<String> traffic) => MapboxRoute.fromJson({
      'geometry': {
        'coordinates': [
          for (final p in points) [p.longitude, p.latitude],
        ],
      },
      'legs': [
        {
          'annotation': {'congestion': traffic},
        },
      ],
    });
    final route = parse(['low', 'moderate', 'heavy', 'unknown', 'low']);
    expect(route.congestion, hasLength(points.length - 1));
    expect(parse(['heavy']).congestion, isNull);
    expect(route.copyWith(geometry: points).congestion, isNull);
  });

  test('conserva la referencia vial de Directions', () {
    final step = MapboxStep.fromJson({
      'name': 'Calle de prueba',
      'ref': 'R-1',
      'maneuver': {
        'type': 'turn',
        'modifier': 'right',
        'location': [points[2].longitude, points[2].latitude],
      },
    });
    expect(step.roadReference, 'R-1');
    expect(step.modifier, 'right');
    expect(step.location, points[2]);
  });
}
