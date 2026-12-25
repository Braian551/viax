import 'package:flutter/material.dart';
import '../../../../../theme/app_colors.dart';
import 'user_trip_accepted_colors.dart';

class UserTripAcceptedFocusButton extends StatelessWidget {
  final bool isDark;
  final bool isFocusedOnClient;
  final VoidCallback onTap;

  const UserTripAcceptedFocusButton({
    super.key,
    required this.isDark,
    required this.isFocusedOnClient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: UserTripAcceptedColors.surface(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: UserTripAcceptedColors.border(isDark)),
      ),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: isFocusedOnClient
            ? 'Ver toda la ruta'
            : 'Centrar en mi ubicación',
        onPressed: onTap,
        style: ButtonStyle(
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStatePropertyAll(
            UserTripAcceptedColors.secondarySurface(isDark),
          ),
        ),
        icon: Icon(
          isFocusedOnClient ? Icons.zoom_out_map : Icons.my_location,
          color: AppColors.primary,
          size: 24,
        ),
      ),
    );
  }
}
