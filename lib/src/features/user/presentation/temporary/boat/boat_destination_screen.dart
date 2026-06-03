import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../screens/enhanced_destination_screen.dart';

/// Envoltorio temporal para el flujo Lancha.
///
/// Para remover la prueba: borrar esta carpeta y quitar las referencias a
/// `temporaryBoatMode` usadas por Home/Router/Preview.
class BoatDestinationScreen extends StatelessWidget {
  const BoatDestinationScreen({
    super.key,
    this.initialSelection,
    this.preloadedPosition,
  });

  final String? initialSelection;
  final Position? preloadedPosition;

  @override
  Widget build(BuildContext context) {
    return EnhancedDestinationScreen(
      initialSelection: initialSelection,
      preloadedPosition: preloadedPosition,
      temporaryBoatMode: true,
    );
  }
}
