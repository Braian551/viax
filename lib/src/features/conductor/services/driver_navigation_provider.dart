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


/// Actualiza las anotaciones de la ruta original sin combinar geometrías.
abstract interface class DriverTrafficProvider {
  Future<MapboxRoute?> refreshTraffic(List<LatLng> waypoints);
}

class MapboxDriverTrafficProvider implements DriverTrafficProvider {
  const MapboxDriverTrafficProvider();

  @override
  Future<MapboxRoute?> refreshTraffic(List<LatLng> waypoints) =>
      MapboxService.getRoute(
        waypoints: waypoints,
        profile: 'driving-traffic',
        steps: true,
        forceRefresh: true,
      );
}

/// Lee las instrucciones de la respuesta de ruta sin solicitar otra API.
abstract interface class DriverGuidanceProvider {
  MapboxStep? stepAt(List<MapboxStep>? steps, int? index);
}

class MapboxDriverGuidanceProvider implements DriverGuidanceProvider {
  const MapboxDriverGuidanceProvider();

  @override
  MapboxStep? stepAt(List<MapboxStep>? steps, int? index) =>
      steps != null && index != null && index >= 0 && index < steps.length
          ? steps[index] : null;
}

/// Lee el límite de velocidad del segmento de la misma ruta.
abstract interface class DriverSpeedLimitProvider {
  double? limitAt(MapboxRoute? route, int? segment);
}

class MapboxDriverSpeedLimitProvider implements DriverSpeedLimitProvider {
  const MapboxDriverSpeedLimitProvider();

  @override
  double? limitAt(MapboxRoute? route, int? segment) {
    final limits = route?.speedLimitsKmh;
    return limits != null && segment != null && segment >= 0 && segment < limits.length
        ? limits[segment] : null;
  }
}
