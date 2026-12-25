/// Colores de navegación según la iluminación del mapa.
abstract final class NavigationRouteColors {
  static const int fill = 0xFF3064F5;
  static const int casing = 0xFF46515E;
  static const int darkFill = 0xFF55BFFF;
  static const int darkCasing = 0xFF202934;
  static const int maneuver = 0xFFFFFFFF;
  static const int unknownTraffic = fill;
  static const int moderateTraffic = 0xFFFF8E00;
  static const int heavyTraffic = 0xFFFF3543;
  static const int severeTraffic = 0xFF9C1447;
  static const int darkModerateTraffic = 0xFFFFB64D;
  static const int darkHeavyTraffic = 0xFFFF5964;
  static const int darkSevereTraffic = 0xFFFF63A5;
  static const int pickup = 0xFF007A55;
  static const int destination = 0xFF263445;
  static const int label = fill;
  static const int labelText = 0xFFFFFFFF;

  static int fillFor(bool dark) => dark ? darkFill : fill;
  static int casingFor(bool dark) => dark ? darkCasing : casing;

  // La ausencia de datos conserva el color base de la ruta.
  static int forCongestion(String? level, {bool dark = false}) =>
      switch (level) {
        'moderate' => dark ? darkModerateTraffic : moderateTraffic,
        'heavy' => dark ? darkHeavyTraffic : heavyTraffic,
        'severe' => dark ? darkSevereTraffic : severeTraffic,
        _ => fillFor(dark),
      };
}
