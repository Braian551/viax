import 'package:flutter/material.dart';

/// Representa actividad de búsqueda y candidatos anónimos confirmados.
class MatchingActivityIndicator extends StatefulWidget {
  final int? candidates;

  const MatchingActivityIndicator({super.key, this.candidates});

  @override
  State<MatchingActivityIndicator> createState() => _MatchingActivityIndicatorState();
}

class _MatchingActivityIndicatorState extends State<MatchingActivityIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = !MediaQuery.disableAnimationsOf(context) &&
        (widget.candidates ?? 0) == 0;
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate) {
      _controller.stop();
    }
  }

  @override
  void didUpdateWidget(covariant MatchingActivityIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.candidates != widget.candidates) {
      if ((widget.candidates ?? 0) > 0 || MediaQuery.disableAnimationsOf(context)) {
        _controller.stop();
      } else if (!_controller.isAnimating) {
        _controller.repeat();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final count = widget.candidates ?? 0;
    return ExcludeSemantics(
      child: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero : const Duration(milliseconds: 260),
        child: count > 0
            ? SizedBox(
                key: ValueKey('candidates-$count'),
                height: 44,
                width: count == 1 ? 42 : (count == 2 ? 74 : 108),
                child: Stack(
                  children: [
                    for (var i = 0; i < count.clamp(1, 3); i++)
                      Positioned(
                        left: i * 30.0,
                        child: Container(
                          width: 42, height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.primaryContainer,
                            border: Border.all(color: colors.surface, width: 2),
                          ),
                          child: Icon(Icons.person_rounded, color: colors.onPrimaryContainer, size: 23),
                        ),
                      ),
                    if (count > 3)
                      Positioned(
                        left: 72, bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: colors.primary,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: colors.surface, width: 1.5),
                          ),
                          child: Text('+${count - 3}', style: TextStyle(
                            color: colors.onPrimary, fontSize: 10, fontWeight: FontWeight.w700,
                          )),
                        ),
                      ),
                  ],
                ),
              )
            : SizedBox(
                key: const ValueKey('radar'),
                width: 48, height: 48,
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) => CustomPaint(
                    painter: _RadarPainter(_controller.value, colors.primary),
                  ),
                ),
              ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final double progress;
  final Color color;
  const _RadarPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, 22, Paint()..color = color.withValues(alpha: 0.10));
    for (final offset in [0.0, 0.5]) {
      final wave = (progress + offset) % 1;
      canvas.drawCircle(center, 5 + 17 * wave, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = color.withValues(alpha: (1 - wave) * 0.65));
    }
    canvas.drawCircle(center, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
