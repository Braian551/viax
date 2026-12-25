import 'package:viax/src/global/services/active_trip_navigation_service.dart';
import 'package:viax/src/global/services/auth/user_service.dart';
import 'package:viax/src/global/services/biometric_preferences_service.dart';
import 'package:viax/src/global/services/trip_persistence_service.dart';

/// Decide cuándo bloquear la app y aplaza el bloqueo durante viajes activos.
class AppLockController {
  DateTime? _backgroundAt;

  void onBackground() => _backgroundAt ??= DateTime.now();

  void discardBackground() => _backgroundAt = null;

  static bool isDue({
    required bool coldStart,
    required DateTime? backgroundAt,
    required DateTime now,
    required int idleMinutes,
  }) =>
      coldStart ||
      (backgroundAt != null &&
          now.difference(backgroundAt) >= Duration(minutes: idleMinutes));

  Future<bool> shouldLock({required bool coldStart}) async {
    final backgroundAt = _backgroundAt;
    _backgroundAt = null;
    if (await UserService.getActiveSession() == null) return false;
    if (ActiveTripNavigationService().hasActiveTrip ||
        await TripPersistenceService().getActiveTrip() != null) {
      return false;
    }
    final preferences = await BiometricPreferencesService.load();
    if (!preferences.enabled || !preferences.appLock) return false;
    return isDue(
      coldStart: coldStart,
      backgroundAt: backgroundAt,
      now: DateTime.now(),
      idleMinutes: preferences.idleMinutes,
    );
  }
}
