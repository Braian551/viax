import 'package:flutter/material.dart';

import '../../../../../theme/app_colors.dart';

/// Colores sólidos para los controles sobre el mapa del viaje del cliente.
class UserTripAcceptedColors {
  const UserTripAcceptedColors._();

  static Color surface(bool dark) =>
      dark ? AppColors.darkSurface : AppColors.lightSurface;

  static Color secondarySurface(bool dark) =>
      dark ? AppColors.darkCard : AppColors.lightBackground;

  static Color border(bool dark) =>
      dark ? AppColors.darkDivider : AppColors.lightDivider;

  static Color text(bool dark) =>
      dark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;

  static Color secondaryText(bool dark) =>
      dark ? AppColors.darkTextSecondary : const Color(0xFF595959);

  static Color successText(bool dark) =>
      dark ? const Color(0xFF81C784) : const Color(0xFF2E7D32);
}
