import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_puck_renderer.dart';

void main() {
  test('el indicador conserva el rumbo geográfico al cruzar el norte', () {
    expect(DriverNavigationPuckRenderer.rotationForBearing(0), 0);
    expect(DriverNavigationPuckRenderer.rotationForBearing(90), 90);
    expect(DriverNavigationPuckRenderer.rotationForBearing(270), 270);
    expect(DriverNavigationPuckRenderer.rotationForBearing(360), 0);
    expect(DriverNavigationPuckRenderer.rotationForBearing(-1), 359);
    expect(DriverNavigationPuckRenderer.rotationForBearing(double.nan), 0);
  });
}
