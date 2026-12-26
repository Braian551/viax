import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/features/conductor/presentation/controllers/active_trip_controller.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';
import 'package:viax/src/global/services/mapbox_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('conserva la preferencia al crear otro controlador de viaje', () async {
    SharedPreferences.setMockInitialValues({});
    ActiveTripController createController() => ActiveTripController(
      origenLat: 6.25,
      origenLng: -75.56,
      destinoLat: 6.26,
      destinoLng: -75.56,
      onStateChanged: () {},
    );
    final first = createController();
    await first.preferencesReady;
    expect(first.navigationMode, DriverNavigationMode.navigation);
    await first.setNavigationMode(DriverNavigationMode.super3D);
    first.dispose();
    final second = createController();
    await second.preferencesReady;
    expect(second.navigationMode, DriverNavigationMode.super3D);
    second.dispose();
  });

  group('Vista de navegación', () {
    test('usa 2.5D cuando no hay una preferencia válida', () {
      expect(
        DriverNavigationMode.fromKey(null),
        DriverNavigationMode.navigation,
      );
      expect(
        DriverNavigationMode.fromKey('desconocido'),
        DriverNavigationMode.navigation,
      );
      for (final mode in DriverNavigationMode.values) {
        expect(DriverNavigationMode.fromKey(mode.key), mode);
      }
    });

    test('ajusta perspectiva y zoom según velocidad y maniobra', () {
      expect(DriverNavigationMode.twoD.pitch, 0);
      expect(DriverNavigationMode.navigation.pitch, 40);
      expect(DriverNavigationMode.threeD.pitch, 52);
      expect(DriverNavigationMode.super3D.pitch, 62);
      expect(DriverNavigationMode.twoD.shows3dObjects, isFalse);
      expect(DriverNavigationMode.navigation.shows3dObjects, isFalse);
      expect(DriverNavigationMode.threeD.shows3dObjects, isTrue);
      expect(DriverNavigationMode.super3D.shows3dObjects, isTrue);
      expect(DriverNavigationMode.super3D.navigationPitch(50), 55);
      final mode = DriverNavigationMode.navigation;
      expect(mode.navigationZoom(0, null), 18.8);
      expect(mode.navigationZoom(110, null), closeTo(17.2, 0.001));
      expect(mode.navigationZoom(0, 0), 19.2);
      expect(mode.navigationZoom(200, null), 17.2);
      expect(
        mode.navigationZoom(100, null),
        lessThan(mode.navigationZoom(10, null)),
      );
      expect(
        mode.navigationZoom(100, 30),
        greaterThan(mode.navigationZoom(100, null)),
      );
      expect(mode.navigationZoom(double.nan, null).isFinite, isTrue);
    });

    test('suaviza el rumbo al cruzar el norte', () {
      expect(smoothDriverBearing(350, 10), closeTo(359, 0.01));
      expect(smoothDriverBearing(10, 350), closeTo(1, 0.01));
    });
  });

  test('estabiliza la cámara detenida y confirma saltos GPS', () {
    final filter = DriverCameraPositionFilter();
    final start = DateTime(2026);
    const first = LatLng(6.25, -75.56);
    const jitter = LatLng(6.25002, -75.56);
    const jump = LatLng(6.26, -75.56);
    expect(filter.update(first, 5, 0, start), first);
    expect(
      filter.update(jitter, 5, 0, start.add(const Duration(seconds: 1))),
      first,
    );
    expect(
      filter.update(jump, 5, 10, start.add(const Duration(seconds: 2))),
      first,
    );
    expect(
      filter.update(jump, 5, 10, start.add(const Duration(seconds: 3))),
      jump,
    );
    filter.reset();
    expect(filter.update(jitter, 5, 0, start), jitter);
  });

  group('Progreso de ruta', () {
    final geometry = [
      const LatLng(6.25, -75.56),
      const LatLng(6.251, -75.56),
      const LatLng(6.252, -75.56),
    ];
    late DriverRouteProgress progress;
    setUp(() => progress = DriverRouteProgress(geometry, geometry));

    test('identifica la siguiente maniobra y avanza', () {
      progress.update(const LatLng(6.2501, -75.56), 5);
      expect(progress.nextManeuverIndex, 1);
      expect(progress.nextManeuverMeters, closeTo(100, 3));
      progress.update(const LatLng(6.2512, -75.56), 5);
      expect(progress.nextManeuverIndex, 2);
    });

    test('no anuncia giros con GPS impreciso o fuera de ruta', () {
      progress.update(const LatLng(6.2501, -75.56), 80);
      expect(progress.nextManeuverIndex, isNull);
      progress.update(const LatLng(6.2501, -75.55), 5);
      expect(progress.nextManeuverMeters, isNull);
    });

    test('solo aproxima a la ruta con rumbo y precisión confiables', () {
      const point = LatLng(6.2505, -75.55998);
      progress.update(point, 5, heading: 0, speed: 10);
      expect(progress.snappedPosition?.longitude, closeTo(-75.56, 0.000001));
      progress.update(point, 5, heading: 90, speed: 10);
      expect(progress.snappedPosition, isNull);
      progress.update(point, 20, heading: 0, speed: 10);
      expect(progress.snappedPosition, isNull);
    });

    test('lee la ubicación y el sentido de la maniobra de Directions', () {
      final step = MapboxStep.fromJson({
        'maneuver': {
          'type': 'turn',
          'modifier': 'left',
          'instruction': 'Gira a la izquierda',
          'location': [-75.56, 6.251],
        },
      });
      expect(step.location, const LatLng(6.251, -75.56));
      expect(step.modifier, 'left');
    });
  });
}
