import 'package:flutter/material.dart';
import 'package:viax/src/global/services/auth/user_service.dart';

/// Las animaciones decorativas respetan ambas opciones de movimiento reducido.
bool matchingReduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .reduceMotion;

Widget _matchingTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation,
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.85, end: 1).animate(animation),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.15, 0),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    ),
  );
}

/// Avatares anónimos de conductores que abrieron la tarjeta.
class MatchingActivityIndicator extends StatefulWidget {
  final int? candidates;
  final String? photo;

  const MatchingActivityIndicator({super.key, this.candidates, this.photo});

  @override
  State<MatchingActivityIndicator> createState() =>
      _MatchingActivityIndicatorState();
}

class _MatchingActivityIndicatorState extends State<MatchingActivityIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  void _syncMotion() {
    if (!matchingReduceMotion(context) && (widget.candidates ?? 0) == 0) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant MatchingActivityIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final count = (widget.candidates ?? 0).clamp(0, 1000000);
    final duration = matchingReduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    final visible = count.clamp(0, 3);
    final width = count == 0
        ? 48.0
        : count > 3
        ? 108.0
        : 40.0 + (visible - 1) * 25;

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedSize(
          duration: duration,
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: width,
            height: 44,
            child: AnimatedSwitcher(
              duration: duration,
              transitionBuilder: _matchingTransition,
              child: count == 0
                  ? SizedBox(
                      key: const ValueKey('radar'),
                      width: 44,
                      height: 44,
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) => CustomPaint(
                          painter: _RadarPainter(
                            _controller.value,
                            colors.primary,
                          ),
                        ),
                      ),
                    )
                  : Stack(
                      key: const ValueKey('avatars'),
                      clipBehavior: Clip.none,
                      children: [
                        for (var i = 0; i < 3; i++)
                          Positioned(
                            left: i * 25.0,
                            top: 2,
                            child: AnimatedSwitcher(
                              duration: duration,
                              transitionBuilder: _matchingTransition,
                              child: i < visible
                                  ? Container(
                                      key: ValueKey('avatar-$i-${i == 0 ? widget.photo : null}'),
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: colors.primaryContainer,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: colors.surface,
                                          width: 2,
                                        ),
                                      ),
                                      padding: const EdgeInsets.all(2),
                                      child: ClipOval(
                                        child: i == 0 && widget.photo != null
                                            ? Image.network(
                                                UserService.getR2ImageUrl(widget.photo),
                                                fit: BoxFit.cover,
                                                errorBuilder: (context, error, stack) => Icon(
                                                  Icons.person_rounded,
                                                  color: colors.onPrimaryContainer,
                                                  size: 22,
                                                ),
                                              )
                                            : Icon(
                                                Icons.person_rounded,
                                                color: colors.onPrimaryContainer,
                                                size: 22,
                                              ),
                                      ),
                                    )
                                  : SizedBox(
                                      key: ValueKey('empty-$i'),
                                      width: 40,
                                      height: 40,
                                    ),
                            ),
                          ),
                        if (count > 3)
                          Positioned(
                            left: 75,
                            top: 6,
                            child: AnimatedSwitcher(
                              duration: duration,
                              transitionBuilder: _matchingTransition,
                              child: Container(
                                key: ValueKey(count),
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colors.surface,
                                    width: 2,
                                  ),
                                ),
                                child: Text(
                                  '+${count - 3}',
                                  style: TextStyle(
                                    color: colors.onPrimary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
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
    canvas.drawCircle(
      center,
      21,
      Paint()..color = color.withValues(alpha: 0.10),
    );
    for (final offset in [0.0, 0.5]) {
      final wave = (progress + offset) % 1;
      canvas.drawCircle(
        center,
        5 + 16 * wave,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color.withValues(alpha: (1 - wave) * 0.65),
      );
    }
    canvas.drawCircle(center, 4, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color;
}
