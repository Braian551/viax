import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:viax/src/theme/app_colors.dart';

/// Acción principal del viaje, compartida por ambas vistas del mapa.
class TripPrimaryActionButton extends StatelessWidget {
  static const double verticalExtent = 78;

  final bool toPickup;
  final bool arrivedAtPickup;
  final bool isLoading;
  final VoidCallback onArrivedPickup;
  final VoidCallback onStartTrip;
  final VoidCallback onFinishTrip;

  const TripPrimaryActionButton({
    super.key,
    required this.toPickup,
    required this.arrivedAtPickup,
    required this.isLoading,
    required this.onArrivedPickup,
    required this.onStartTrip,
    required this.onFinishTrip,
  });

  @override
  Widget build(BuildContext context) {
    // Determinar texto, acción y estilo según el estado actual
    String buttonText;
    VoidCallback buttonAction;
    IconData buttonIcon;

    if (toPickup) {
      // Estado 1: En camino al punto de recogida
      buttonText = 'Llegué al punto';
      buttonAction = onArrivedPickup;
      buttonIcon = Icons.check_circle_rounded;
    } else if (arrivedAtPickup) {
      // Estado 2: Llegó al punto, esperando al cliente
      buttonText = 'Comenzar viaje';
      buttonAction = onStartTrip;
      buttonIcon = Icons.play_arrow_rounded;
    } else {
      // Estado 3: Viaje en curso, hacia el destino
      buttonText = 'Finalizar viaje';
      buttonAction = onFinishTrip;
      buttonIcon = Icons.flag_rounded;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton(
          onPressed: isLoading
              ? null
              : () {
                  HapticFeedback.mediumImpact();
                  buttonAction();
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFF56616F),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 4,
          ),
          child: isLoading
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2.5,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(buttonIcon, size: 22),
                    const SizedBox(width: 8),
                    Text(
                      buttonText,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
