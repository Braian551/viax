import 'package:flutter/material.dart';
import 'package:viax/src/theme/app_colors.dart';

class PickupHeader extends StatelessWidget {
  final bool isDark;
  final VoidCallback onBack;

  const PickupHeader({super.key, required this.isDark, required this.onBack});

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? AppColors.darkCard : AppColors.lightSurface;
    final accent = isDark ? AppColors.primaryLight : AppColors.primary;

    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Material(
                color: surface,
                elevation: 2,
                shape: const CircleBorder(),
                child: SizedBox.square(
                  dimension: 52,
                  child: IconButton(
                    tooltip: 'Volver',
                    onPressed: onBack,
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: isDark
                          ? AppColors.darkTextPrimary
                          : AppColors.lightTextPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Material(
                    color: surface,
                    elevation: 2,
                    shape: StadiumBorder(
                      side: BorderSide(
                        color: isDark ? AppColors.primary : AppColors.blue100,
                      ),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.location_on_rounded,
                              color: accent,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Selecciona punto de encuentro',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: accent,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
