import 'package:shared_preferences/shared_preferences.dart';

/// Preferencias locales de navegación del conductor.
class DriverNavigationPreferences {
  final bool traffic;
  final bool lanes;
  final bool speedLimit;
  final bool roadName;
  final bool voice;
  final bool speedAlerts;

  const DriverNavigationPreferences({
    this.traffic = true,
    this.lanes = true,
    this.speedLimit = true,
    this.roadName = true,
    this.voice = true,
    this.speedAlerts = true,
  });

  DriverNavigationPreferences copyWith({
    bool? traffic,
    bool? lanes,
    bool? speedLimit,
    bool? roadName,
    bool? voice,
    bool? speedAlerts,
  }) => DriverNavigationPreferences(
    traffic: traffic ?? this.traffic,
    lanes: lanes ?? this.lanes,
    speedLimit: speedLimit ?? this.speedLimit,
    roadName: roadName ?? this.roadName,
    voice: voice ?? this.voice,
    speedAlerts: speedAlerts ?? this.speedAlerts,
  );

  static Future<DriverNavigationPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    bool read(String key) => prefs.getBool('driver_nav_$key') ?? true;
    return DriverNavigationPreferences(
      traffic: read('traffic'),
      lanes: read('lanes'),
      speedLimit: read('speed_limit'),
      roadName: read('road_name'),
      voice: read('voice'),
      speedAlerts: read('speed_alerts'),
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool('driver_nav_traffic', traffic),
      prefs.setBool('driver_nav_lanes', lanes),
      prefs.setBool('driver_nav_speed_limit', speedLimit),
      prefs.setBool('driver_nav_road_name', roadName),
      prefs.setBool('driver_nav_voice', voice),
      prefs.setBool('driver_nav_speed_alerts', speedAlerts),
    ]);
  }
}
