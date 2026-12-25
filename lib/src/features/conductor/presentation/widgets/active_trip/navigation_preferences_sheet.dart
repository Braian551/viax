import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:viax/src/theme/theme_provider.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_preferences.dart';

/// Ajustes de navegación disponibles durante el viaje.
class NavigationPreferencesSheet extends StatefulWidget {
  final DriverNavigationPreferences preferences;
  final ValueChanged<DriverNavigationPreferences> onChanged;
  final DriverNavigationMode mode;
  final ValueChanged<DriverNavigationMode> onModeChanged;

  const NavigationPreferencesSheet({
    super.key,
    required this.preferences,
    required this.onChanged,
    required this.mode,
    required this.onModeChanged,
  });

  @override
  State<NavigationPreferencesSheet> createState() =>
      _NavigationPreferencesSheetState();
}

class _NavigationPreferencesSheetState
    extends State<NavigationPreferencesSheet> {
  late DriverNavigationPreferences preferences = widget.preferences;
  late DriverNavigationMode mode = widget.mode;

  void update(DriverNavigationPreferences value) {
    setState(() => preferences = value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Navegación', style: Theme.of(context).textTheme.titleLarge),
            ListTile(
              title: const Text('Modo del mapa'),
              trailing: DropdownButton<DriverNavigationMode>(
                value: mode,
                items: const [
                  DropdownMenuItem(
                    value: DriverNavigationMode.twoD,
                    child: Text('2D'),
                  ),
                  DropdownMenuItem(
                    value: DriverNavigationMode.navigation,
                    child: Text('2.5D'),
                  ),
                  DropdownMenuItem(
                    value: DriverNavigationMode.super3D,
                    child: Text('Super 3D'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    widget.onModeChanged(value);
                    setState(() => mode = value);
                  }
                },
              ),
            ),
            Consumer<ThemeProvider>(
              builder: (context, theme, _) => ListTile(
                title: const Text('Apariencia de la app'),
                trailing: DropdownButton<ThemeMode>(
                  value: theme.themeMode,
                  items: const [
                    DropdownMenuItem(
                      value: ThemeMode.system,
                      child: Text('Automática'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.light,
                      child: Text('Clara'),
                    ),
                    DropdownMenuItem(
                      value: ThemeMode.dark,
                      child: Text('Oscura'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) theme.setThemeMode(value);
                  },
                ),
              ),
            ),
            SwitchListTile(
              title: const Text('Tráfico en la ruta'),
              value: preferences.traffic,
              onChanged: (v) => update(preferences.copyWith(traffic: v)),
            ),
            SwitchListTile(
              title: const Text('Actualizar tráfico cada 10 minutos'),
              subtitle: const Text(
                'Puede generar solicitudes adicionales de Directions. '
                'La tarifa pública tras el tramo gratuito comienza en USD 2 por 1.000.',
              ),
              value: preferences.liveTraffic && preferences.traffic,
              onChanged: preferences.traffic
                  ? (v) => update(preferences.copyWith(liveTraffic: v))
                  : null,
            ),
            ListTile(
              title: const Text('Unidad de velocidad'),
              trailing: DropdownButton<DriverSpeedUnit>(
                value: preferences.speedUnit,
                items: [
                  for (final unit in DriverSpeedUnit.values)
                    DropdownMenuItem(value: unit, child: Text(unit.label)),
                ],
                onChanged: (unit) {
                  if (unit != null) update(preferences.copyWith(speedUnit: unit));
                },
              ),
            ),
            SwitchListTile(
              title: const Text('Asistencia de carriles'),
              value: preferences.lanes,
              onChanged: (v) => update(preferences.copyWith(lanes: v)),
            ),
            SwitchListTile(
              title: const Text('Límite de velocidad'),
              value: preferences.speedLimit,
              onChanged: (v) => update(preferences.copyWith(speedLimit: v)),
            ),
            SwitchListTile(
              title: const Text('Nombre de la vía'),
              value: preferences.roadName,
              onChanged: (v) => update(preferences.copyWith(roadName: v)),
            ),
            SwitchListTile(
              title: const Text('Instrucciones por voz'),
              value: preferences.voice,
              onChanged: (v) => update(preferences.copyWith(voice: v)),
            ),
            SwitchListTile(
              title: const Text('Alertas de velocidad'),
              value: preferences.speedAlerts,
              onChanged: (v) => update(preferences.copyWith(speedAlerts: v)),
            ),
          ],
        ),
      ),
    );
  }
}
