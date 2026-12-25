import 'package:flutter/material.dart';

enum NavigationApp { googleMaps, waze }

/// Icono de marca de una aplicación de navegación externa.
class NavigationAppIcon extends StatelessWidget {
  final NavigationApp app;
  final double size;

  const NavigationAppIcon({super.key, required this.app, this.size = 20});

  @override
  Widget build(BuildContext context) {
    final asset = switch (app) {
      NavigationApp.googleMaps => 'assets/images/google_maps_icon.jpg',
      NavigationApp.waze => 'assets/images/waze_icon.jpg',
    };

    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
      ),
    );
  }
}
