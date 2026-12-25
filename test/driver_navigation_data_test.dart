import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_provider.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_preferences.dart';
import 'package:viax/src/global/services/mapbox_service.dart';
import 'package:viax/src/theme/navigation_route_colors.dart';

void main() {
  test('lee límites y duraciones solo cuando coinciden con la geometría', () {
    MapboxRoute parse(List<Object?> limits) => MapboxRoute.fromJson({
      'geometry': {
        'coordinates': [
          [-75.56, 6.25],
          [-75.56, 6.251],
          [-75.559, 6.251],
        ],
      },
      'legs': [
        {
          'annotation': {
            'congestion': ['unknown', 'heavy'],
            'congestion_numeric': [null, 82],
            'maxspeed': limits,
            'duration': [12, 18],
          },
        },
      ],
    });
    final route = parse([
      {'speed': 30, 'unit': 'km/h'},
      {'speed': 20, 'unit': 'mph'},
    ]);
    expect(route.speedLimitsKmh!.first, 30);
    expect(route.speedLimitsKmh!.last, closeTo(32.18688, 0.001));
    expect(route.segmentDurations, [12, 18]);
    expect(route.congestionNumeric, [null, 82]);
    expect(
      parse([
        {'unknown': true},
      ]).speedLimitsKmh,
      isNull,
    );
    expect(
      parse([
        {'unknown': true},
        {'none': true},
      ]).speedLimitsKmh,
      [null, null],
    );
    expect(
      route.copyWith(geometry: const [LatLng(0, 0)]).segmentDurations,
      isNull,
    );
  });

  test('lee los carriles del inicio de la maniobra', () {
    final step = MapboxStep.fromJson({
      'maneuver': {'type': 'turn', 'modifier': 'left', 'location': [-75.56, 6.25]},
      'intersections': [
        {
          'location': [-75.56, 6.25],
          'lanes': [
            {
              'valid': true,
              'indications': ['left', 'straight'],
              'valid_indication': 'left',
            },
            {
              'valid': false,
              'indications': ['straight'],
            },
          ],
        },
      ],
    });
    expect(step.lanes.first.valid, isTrue);
    expect(step.lanes.first.validIndication, 'left');
    expect(step.lanes.last.valid, isFalse);
  });

  test('no ofrece una vía fiable con GPS impreciso', () {
    const points = [LatLng(6.25, -75.56), LatLng(6.251, -75.56)];
    final progress = DriverRouteProgress(points, points);
    progress.update(const LatLng(6.2505, -75.56), 80);
    expect(progress.reliableSegment, isNull);
    expect(progress.currentStepIndex, isNull);
  });

  test('conserva preferencias locales de navegación', () async {
    SharedPreferences.setMockInitialValues({});
    final initial = await DriverNavigationPreferences.load();
    expect(initial.traffic, isTrue);
    await initial.copyWith(voice: false, lanes: false).save();
    final restored = await DriverNavigationPreferences.load();
    expect(restored.voice, isFalse);
    expect(restored.lanes, isFalse);
    expect(restored.speedLimit, isTrue);
  });
  test('solo usa carriles y avisos de la intersección de la maniobra', () {
    final step = MapboxStep.fromJson({
      'maneuver': {
        'type': 'roundabout',
        'exit': 2,
        'location': [-75.56, 6.25],
      },
      'intersections': [
        {
          'location': [-75.56, 6.251],
          'stop_sign': true,
          'lanes': [
            {'valid': true, 'indications': ['right']},
          ],
        },
        {
          'location': [-75.56, 6.25],
          'traffic_signal': true,
          'lanes': [
            {'valid': true, 'active': true, 'indications': ['straight']},
          ],
        },
      ],
    });
    expect(step.roundaboutExit, 2);
    expect(step.intersectionWarnings, {'traffic_signal'});
    expect(step.lanes.single.active, isTrue);
    expect(step.lanes.single.indications, ['straight']);
  });

  test('omite intersecciones sin coordenadas fiables', () {
    final step = MapboxStep.fromJson({
      'maneuver': {'location': [-75.56, 6.25]},
      'intersections': [
        {
          'location': [-75.56, 6.251],
          'stop_sign': true,
          'lanes': [
            {'valid': true, 'indications': ['left']},
          ],
        },
      ],
    });
    expect(step.intersectionWarnings, isEmpty);
    expect(step.lanes, isEmpty);
  });

  test('el tráfico periódico es opcional y las unidades se conservan', () async {
    SharedPreferences.setMockInitialValues({});
    final initial = await DriverNavigationPreferences.load();
    expect(initial.liveTraffic, isFalse);
    expect(initial.speedUnit, DriverSpeedUnit.kmh);
    await initial.copyWith(
      liveTraffic: true,
      speedUnit: DriverSpeedUnit.mph,
    ).save();
    final restored = await DriverNavigationPreferences.load();
    expect(restored.liveTraffic, isTrue);
    expect(restored.speedUnit, DriverSpeedUnit.mph);
    expect(100 * restored.speedUnit.fromKmh, closeTo(62.1371, 0.001));
  });

  test('los proveedores omiten índices fuera de la ruta', () {
    const guidance = MapboxDriverGuidanceProvider();
    const speed = MapboxDriverSpeedLimitProvider();
    final step = MapboxStep(distance: 10, duration: 2, instruction: 'Gira');
    final route = MapboxRoute(
      distance: 10,
      duration: 2,
      geometry: const [LatLng(6.25, -75.56), LatLng(6.251, -75.56)],
      steps: [step],
      speedLimitsKmh: [40],
    );
    expect(guidance.stepAt(route.steps, 0), same(step));
    expect(guidance.stepAt(route.steps, -1), isNull);
    expect(speed.limitAt(route, 0), 40);
    expect(speed.limitAt(route, 1), isNull);
    expect(speed.limitAt(null, 0), isNull);
  });

  test('usa el color base cuando el tráfico es desconocido', () {
    expect(NavigationRouteColors.forCongestion('low'), NavigationRouteColors.fill);
    expect(NavigationRouteColors.forCongestion('unknown'), NavigationRouteColors.fill);
    expect(NavigationRouteColors.forCongestion(null), NavigationRouteColors.fill);
    expect(NavigationRouteColors.forCongestion('moderate'), NavigationRouteColors.moderateTraffic);
    expect(NavigationRouteColors.forCongestion('heavy'), NavigationRouteColors.heavyTraffic);
    expect(NavigationRouteColors.forCongestion('severe'), NavigationRouteColors.severeTraffic);
  });

}
