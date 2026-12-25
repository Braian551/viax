import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Configura las ubicaciones que el usuario mantiene activas durante un viaje
/// o una sesión de ubicación compartida.
LocationSettings trackingLocationSettings({
  required LocationAccuracy accuracy,
  required int distanceFilter,
  bool navigation = false,
}) {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    return AppleSettings(
      accuracy: accuracy,
      distanceFilter: distanceFilter,
      activityType: navigation
          ? ActivityType.automotiveNavigation
          : ActivityType.other,
      allowBackgroundLocationUpdates: true,
      showBackgroundLocationIndicator: true,
    );
  }

  return LocationSettings(accuracy: accuracy, distanceFilter: distanceFilter);
}
