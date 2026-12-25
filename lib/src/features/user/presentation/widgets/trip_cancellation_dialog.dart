import 'package:flutter/material.dart';

import '../../../../theme/app_colors.dart';

/// Confirmación compartida para cerrar la búsqueda o cancelar un viaje.
class TripCancellationDialog extends StatelessWidget {
  const TripCancellationDialog({
    super.key,
    required this.title,
    required this.message,
    required this.continueLabel,
    required this.confirmLabel,
    this.icon = Icons.warning_amber_rounded,
  });

  final String title;
  final String message;
  final String continueLabel;
  final String confirmLabel;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    final primary = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.error,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        shape: shape,
      ),
      onPressed: () => Navigator.pop(context, true),
      child: Text(confirmLabel, textAlign: TextAlign.center),
    );
    final secondary = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: AppColors.lightTextPrimary,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        shape: shape,
      ),
      onPressed: () => Navigator.pop(context, false),
      child: Text(continueLabel, textAlign: TextAlign.center),
    );

    // El texto ampliado necesita acciones apiladas para conservar su legibilidad.
    final narrow =
        MediaQuery.sizeOf(context).width < 288 ||
        MediaQuery.textScalerOf(context).scale(14) >= 20;
    final actions = narrow
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [primary, const SizedBox(height: 12), secondary],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: primary),
                const SizedBox(width: 12),
                Expanded(child: secondary),
              ],
            ),
          );

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 400),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      scrollable: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      icon: Icon(icon, color: AppColors.error, size: 32),
      title: Text(title),
      content: Text(message),
      actions: [actions],
    );
  }
}
