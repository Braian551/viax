import 'package:flutter/material.dart';
import '../../../../../theme/app_colors.dart';
import 'user_trip_accepted_colors.dart';

class UserTripAcceptedHeader extends StatelessWidget {
  final bool isDark;
  final String tripState;
  final String statusText;
  final String direccionOrigen;
  final VoidCallback onClose;
  final bool isSoundMuted;
  final VoidCallback onToggleSound;

  const UserTripAcceptedHeader({
    super.key,
    required this.isDark,
    required this.tripState,
    required this.statusText,
    required this.direccionOrigen,
    required this.onClose,
    required this.isSoundMuted,
    required this.onToggleSound,
  });

  @override
  Widget build(BuildContext context) {
    final arrived = tripState == 'conductor_llego';
    final statusColor = arrived || tripState == 'en_curso'
        ? AppColors.primary
        : UserTripAcceptedColors.successText(isDark);
    final statusIcon = arrived
        ? Icons.pin_drop_rounded
        : tripState == 'en_curso'
        ? Icons.navigation_rounded
        : Icons.check_circle_rounded;

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          children: [
            Row(
              children: [
                _HeaderButton(
                  icon: Icons.close_rounded,
                  tooltip: 'Cancelar viaje',
                  isDark: isDark,
                  onTap: onClose,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: UserTripAcceptedColors.surface(isDark),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: UserTripAcceptedColors.border(isDark),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(statusIcon, color: statusColor, size: 18),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            statusText,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: arrived || tripState == 'en_curso'
                                  ? UserTripAcceptedColors.text(isDark)
                                  : statusColor,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _HeaderButton(
                  icon: isSoundMuted
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                  tooltip: isSoundMuted ? 'Activar sonido' : 'Silenciar sonido',
                  isDark: isDark,
                  onTap: onToggleSound,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: UserTripAcceptedColors.surface(isDark),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: UserTripAcceptedColors.border(isDark),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: UserTripAcceptedColors.secondarySurface(isDark),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.directions_walk_rounded,
                      color: AppColors.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dirígete al punto de encuentro',
                          style: TextStyle(
                            color: UserTripAcceptedColors.text(isDark),
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          direccionOrigen,
                          style: TextStyle(
                            color: UserTripAcceptedColors.secondaryText(isDark),
                            fontSize: 14,
                            height: 1.3,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.tooltip,
    required this.isDark,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool isDark;
  final VoidCallback onTap;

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
        tooltip: tooltip,
        onPressed: onTap,
        style: ButtonStyle(
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStatePropertyAll(
            UserTripAcceptedColors.secondarySurface(isDark),
          ),
        ),
        icon: Icon(icon, color: UserTripAcceptedColors.text(isDark)),
      ),
    );
  }
}
