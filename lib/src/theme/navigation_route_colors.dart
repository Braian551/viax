import 'app_colors.dart';

/// Colores de las capas de navegación del conductor.
abstract final class NavigationRouteColors {
  static final int fill = AppColors.primary.toARGB32(); // Azul principal VIAX.
  static const int nightFill = 0xFF368AFF;
  static const int casing = 0xFF1257B8;
  static const int nightCasing = 0xFF103A78;
  static const int maneuver = 0xFFFFFFFF;
  static const int unknownTraffic = 0xFF527FA8;
  static const int moderateTraffic = 0xFFFFC107;
  static const int heavyTraffic = 0xFFF57C00;
  static const int intenseTraffic = 0xFFE53935;
  static const int severeTraffic = 0xFF9F1239;
  static const int pickup = 0xFF007A55;
  static const int destination = 0xFF263445;
  static final int label = fill;
  static const int labelText = 0xFFFFFFFF;
}
