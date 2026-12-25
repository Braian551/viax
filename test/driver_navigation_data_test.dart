import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_preferences.dart';
import 'package:viax/src/global/services/mapbox_service.dart';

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
      'maneuver': {'type': 'turn', 'modifier': 'left'},
      'intersections': [
        {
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
}
