import 'package:latlong2/latlong.dart';
import 'package:viax/src/global/services/mapbox_service.dart';

/// Fuente de rutas para la navegación interna del conductor.
abstract interface class DriverNavigationProvider {
  Future<MapboxRoute?> route(
    List<LatLng> waypoints, {
    bool refresh = false,
    bool Function()? isCurrent,
  });
}

/// Directions entrega geometría, maniobras y anotaciones de la misma ruta.
class MapboxDriverNavigationProvider implements DriverNavigationProvider {
  const MapboxDriverNavigationProvider();

  @override
  Future<MapboxRoute?> route(
    List<LatLng> waypoints, {
    bool refresh = false,
    bool Function()? isCurrent,
  }) async {
    final traffic = await MapboxService.getRoute(
      waypoints: waypoints,
      profile: 'driving-traffic',
      steps: true,
      forceRefresh: refresh,
    );
    if (traffic != null || (isCurrent != null && !isCurrent())) return traffic;
    return await MapboxService.getRoute(
      waypoints: waypoints,
      profile: 'driving',
      steps: true,
      forceRefresh: refresh,
    );
  }
}
