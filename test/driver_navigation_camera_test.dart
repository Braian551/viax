import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_camera.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';

void main() {
  final start = DateTime(2026, 1, 1);
  const origin = LatLng(6.25, -75.56);
  const north = LatLng(6.2502, -75.56);
  const east = LatLng(6.2502, -75.5598);

  bool fix(
    DriverNavigationCamera camera,
    LatLng point,
    int second, {
    double speed = 8,
    double accuracy = 5,
    double? bearing,
    double? route,
  }) {
    final time = start.add(Duration(seconds: second));
    return camera.update(
      position: point,
      accuracy: accuracy,
      speed: speed,
      timestamp: time,
      now: time,
      gpsBearing: bearing,
      bearingAccuracy: 10,
      routeBearing: route,
    );
  }

  test('interpolación angular usa el arco corto al cruzar el norte', () {
    expect(interpolateDriverAngle(359, 1, 0.5), closeTo(0, 0.001));
    expect(interpolateDriverAngle(1, 359, 0.5), closeTo(0, 0.001));
    expect(interpolateDriverAngle(0, 90, 0.5), closeTo(45, 0.001));
    expect(interpolateDriverAngle(0, 270, 0.5), closeTo(315, 0.001));
    expect(interpolateDriverAngle(0, 180, 1), closeTo(180, 0.001));
  });

  test('cámara e indicador interpolan la misma posición y el mismo rumbo', () {
    final camera = DriverNavigationCamera();
    expect(fix(camera, origin, 0, route: 0), isTrue);
    expect(fix(camera, north, 1, bearing: 90, route: 90), isTrue);
    final halfway = start.add(const Duration(milliseconds: 1500));
    final view = camera.sample(halfway)!;
    final puck = camera.puckSample(halfway)!;
    expect(view.position.latitude, closeTo(puck.position.latitude, 0.000001));
    expect(view.bearing, closeTo(45, 0.01));
    expect(puck.bearing, closeTo(view.bearing, 0.01));
    expect(fix(camera, east, 2, bearing: 90), isTrue);
    expect(camera.course, 90);
  });

  test(
    'recupera el rumbo por desplazamiento si el GPS informa velocidad cero',
    () {
      final camera = DriverNavigationCamera();
      fix(camera, origin, 0, speed: 0, route: 0);
      fix(camera, const LatLng(6.25, -75.5598), 1, speed: 0);
      expect(camera.course, closeTo(90, 1));
      expect(camera.mode, DriverCameraMode.following);
    },
  );

  test('recorrido simulado sigue giros y retorno sin perder seguimiento', () {
    final camera = DriverNavigationCamera();
    final points = [
      (const LatLng(6.2500, -75.5600), 0.0),
      (const LatLng(6.2501, -75.5600), 0.0),
      (const LatLng(6.2501, -75.5599), 90.0),
      (const LatLng(6.2500, -75.5599), 180.0),
      (const LatLng(6.2500, -75.5600), 270.0),
      (const LatLng(6.2500, -75.5599), 90.0),
    ];
    for (var i = 0; i < points.length; i++) {
      final (point, bearing) = points[i];
      expect(fix(camera, point, i, bearing: bearing), isTrue);
      final time = start.add(Duration(milliseconds: i * 1000 + 1000));
      expect(camera.mode, DriverCameraMode.following);
      expect(camera.sample(time)!.bearing, closeTo(bearing, 0.01));
      expect(camera.puckSample(time)!.bearing, closeTo(bearing, 0.01));
    }
  });

  test(
    'detenido conserva rumbo y rechaza ruido, muestras antiguas e imprecisas',
    () {
      final camera = DriverNavigationCamera();
      fix(camera, origin, 0, route: 90);
      fix(camera, const LatLng(6.25002, -75.56), 1, speed: 0, bearing: 180);
      expect(camera.course, 90);
      expect(camera.target!.position, origin);
      expect(fix(camera, north, 1, bearing: 180), isFalse);
      expect(fix(camera, north, 2, accuracy: 80), isFalse);
      expect(camera.target!.position, origin);
    },
  );

  test('explorar y vista general persisten con GPS hasta recentrar', () {
    final camera = DriverNavigationCamera();
    fix(camera, origin, 0, route: 0);
    camera.explore();
    fix(camera, north, 1, bearing: 0);
    expect(camera.mode, DriverCameraMode.freeExplore);
    camera.overview();
    fix(camera, east, 2, bearing: 90);
    expect(camera.mode, DriverCameraMode.overview);
    final now = start.add(const Duration(seconds: 3));
    camera.recenter(now, from: const DriverCameraPose(origin, 270, 15, 0));
    expect(camera.mode, DriverCameraMode.recentering);
    expect(camera.sample(now)!.zoom, 15);
    camera.sample(now.add(const Duration(milliseconds: 600)));
    expect(camera.mode, DriverCameraMode.following);
  });

  test(
    'la pérdida de señal conserva la pose y se recupera con una muestra válida',
    () {
      final camera = DriverNavigationCamera();
      fix(camera, origin, 0, route: 90);
      camera.locationUnavailable();
      expect(camera.mode, DriverCameraMode.locationUnavailable);
      expect(camera.target!.position, origin);
      expect(fix(camera, north, 1, accuracy: 100), isFalse);
      expect(camera.mode, DriverCameraMode.locationUnavailable);
      fix(camera, north, 2, bearing: 0);
      expect(camera.mode, DriverCameraMode.following);
    },
  );

  test(
    'norte fijo mantiene el rumbo vial del indicador y respeta la perspectiva',
    () {
      final camera = DriverNavigationCamera();
      fix(camera, origin, 0, route: 90);
      camera.configure(zoom: 16, pitch: 52, headingUp: false, now: start);
      final time = start.add(const Duration(milliseconds: 500));
      expect(camera.sample(time)!.bearing, 0);
      expect(camera.sample(time)!.pitch, 52);
      expect(camera.puckSample(time)!.bearing, 90);
    },
  );

  test('brújula inicial provisional no reemplaza el rumbo de la vía', () {
    final camera = DriverNavigationCamera();
    fix(camera, origin, 0);
    expect(camera.seedFromCompass(120, 45, start), isFalse);
    expect(camera.seedFromCompass(120, 10, start), isTrue);
    expect(camera.seedFromCompass(200, 10, start), isFalse);
    camera.alignToRouteIfUnknown(90, start);
    expect(camera.course, 90);
    fix(camera, north, 1, bearing: 180, route: 0);
    expect(camera.course, 0);
  });

  test('filtra saltos GPS hasta confirmarlos', () {
    final camera = DriverNavigationCamera();
    const jump = LatLng(6.26, -75.56);
    fix(camera, origin, 0);
    fix(camera, jump, 1);
    expect(camera.target!.position, origin);
    fix(camera, jump, 2);
    expect(camera.target!.position, jump);
  });

  test('el encuadre reserva espacio para el panel y anticipa la vía', () {
    for (final extent in [0.1, 0.38, 0.6]) {
      final padding = DriverNavigationFraming.padding(800, extent);
      final visibleBottom = 800 - padding.bottom;
      final anchor = DriverNavigationFraming.anchorY(800, extent);
      final visibleTop = (800 * 0.22).clamp(0.0, visibleBottom * 0.65);
      expect(
        (anchor - visibleTop) / (visibleBottom - visibleTop),
        closeTo(0.7, 0.01),
      );
    }
  });
  test('el encuadre considera controles superiores medidos', () {
    final anchor = DriverNavigationFraming.anchorY(800, 0.38, overlayTop: 240);
    final visibleBottom =
        800 - DriverNavigationFraming.padding(800, 0.38).bottom;
    expect((anchor - 240) / (visibleBottom - 240), closeTo(0.7, 0.001));
  });
}
