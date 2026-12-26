import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_puck_renderer.dart';

void main() {
  test('la flecha usa la misma escala y rotación en el respaldo nativo', () {
    expect(DriverNavigationPuckRenderer.viewportScale, [10, 10, 10]);
    expect(DriverNavigationPuckRenderer.nativeRotation, [0, 0, 90]);
    expect(DriverNavigationPuckRenderer.rotationForBearing(0), 90);
    expect(DriverNavigationPuckRenderer.rotationForBearing(90), 180);
    expect(DriverNavigationPuckRenderer.rotationForBearing(270), 0);
    expect(DriverNavigationPuckRenderer.rotationForBearing(359), 89);
  });
}
