/// Colores de navegación basados en el ejemplo de Mapbox Navigation.
abstract final class NavigationRouteColors {
  static const int fill = 0xFF3064F5;
  static const int casing = 0xFF1247B2;
  static const int maneuver = 0xFFFFFFFF;
  static const int unknownTraffic = fill;
  static const int moderateTraffic = 0xFFFF8E00;
  static const int heavyTraffic = 0xFFFF3543;
  static const int severeTraffic = 0xFF9C1447;
  static const int pickup = 0xFF007A55;
  static const int destination = 0xFF263445;
  static const int label = fill;
  static const int labelText = 0xFFFFFFFF;

  // La ausencia de datos conserva el color base de la ruta.
  static int forCongestion(String? level) => switch (level) {
    'low' => fill,
    'moderate' => moderateTraffic,
    'heavy' => heavyTraffic,
    'severe' => severeTraffic,
    _ => unknownTraffic,
  };
}
