import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_marker.dart';

/// Indicador situado en el centro proyectado de la cámara de navegación.
class DriverNavigationArrow extends StatefulWidget {
  const DriverNavigationArrow({super.key, required this.bearing});

  final double bearing;

  @override
  State<DriverNavigationArrow> createState() => _DriverNavigationArrowState();
}

class _DriverNavigationArrowState extends State<DriverNavigationArrow> {
  late double _turns = widget.bearing / 360;

  @override
  void didUpdateWidget(covariant DriverNavigationArrow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final delta = (widget.bearing - oldWidget.bearing + 540) % 360 - 180;
    _turns += delta / 360;
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedRotation(
        turns: _turns,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        child: CustomPaint(
          size: const Size.square(DriverNavigationMarker.arrowSize),
          painter: const _ArrowPainter(),
        ),
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  const _ArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(math.min(size.width, size.height) / 64);
    DriverNavigationMarker.paintArrow(canvas, shadow: true);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ArrowPainter oldDelegate) => false;
}
