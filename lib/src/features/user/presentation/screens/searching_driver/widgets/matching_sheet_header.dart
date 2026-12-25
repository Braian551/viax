import 'dart:async';

import 'package:flutter/material.dart';
import 'package:viax/src/theme/app_colors.dart';

import '../matching_status.dart';
import '../searching_driver_state.dart';
import 'matching_activity_indicator.dart';

/// Contenido compacto de la búsqueda. Los cambios de texto se agrupan para
/// evitar parpadeos; los estados finales se muestran inmediatamente.
class MatchingSheetHeader extends StatefulWidget {
  final SearchingDriverState state;
  final Widget trailing;
  final VoidCallback? onExpand;

  const MatchingSheetHeader({
    super.key,
    required this.state,
    required this.trailing,
    required this.onExpand,
  });

  @override
  State<MatchingSheetHeader> createState() => _MatchingSheetHeaderState();
}

class _MatchingSheetHeaderState extends State<MatchingSheetHeader> {
  late MatchingStatus _shown = MatchingStatus.fromState(widget.state);
  DateTime _shownAt = DateTime.now();
  Timer? _pending;

  String _identity(MatchingStatus status) =>
      '${status.message.title}|${status.message.subtitle}|${status.estimateAt}';

  @override
  void didUpdateWidget(covariant MatchingSheetHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = MatchingStatus.fromState(widget.state);
    _pending?.cancel();
    if (_identity(next) == _identity(_shown) ||
        next.critical ||
        matchingReduceMotion(context)) {
      if (_identity(next) != _identity(_shown)) _shownAt = DateTime.now();
      _shown = next;
      return;
    }
    final remaining =
        const Duration(milliseconds: 2200) -
        DateTime.now().difference(_shownAt);
    if (remaining <= Duration.zero) {
      _shown = next;
      _shownAt = DateTime.now();
    } else {
      _pending = Timer(remaining, () {
        if (!mounted) return;
        setState(() {
          _shown = MatchingStatus.fromState(widget.state);
          _shownAt = DateTime.now();
        });
      });
    }
  }

  @override
  void dispose() {
    _pending?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final status = MatchingStatus.fromState(widget.state);
    final duration = matchingReduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 280);
    final estimate = _shown.estimateAt;
    final title = estimate == null
        ? _shown.message.title
        : 'Asignación estimada: ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(estimate * 1000)))}';
    final subtitle = estimate == null
        ? _shown.message.subtitle
        : _shown.message.title;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _MatchingActivityBar(
          stage: status.stage,
          complete: status.critical && status.stage == 3,
          paused: status.critical,
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked =
                constraints.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(18) > 25;
            final message = Semantics(
              liveRegion: true,
              label: '$title. $subtitle',
              child: ExcludeSemantics(
                child: AnimatedSize(
                  duration: duration,
                  alignment: Alignment.topLeft,
                  child: AnimatedSwitcher(
                    duration: duration,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.08),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Column(
                      key: ValueKey('$title|$subtitle'),
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: text.titleLarge?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            fontSize: 18,
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle,
                            style: text.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [message, const SizedBox(height: 8), widget.trailing],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: message),
                const SizedBox(width: 10),
                widget.trailing,
              ],
            );
          },
        ),
        if (widget.onExpand != null)
          TextButton.icon(
            onPressed: widget.onExpand,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 48),
              foregroundColor: colors.primary,
            ),
            icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 20),
            label: const Text('Ver detalles'),
          ),
        AnimatedSize(
          duration: duration,
          alignment: Alignment.topCenter,
          child: status.banner == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: colors.onPrimaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            status.banner!,
                            style: text.bodySmall?.copyWith(
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Los segmentos señalan la fase observada y no un porcentaje de asignación.
class _MatchingActivityBar extends StatefulWidget {
  final int stage;
  final bool complete;
  final bool paused;

  const _MatchingActivityBar({
    required this.stage,
    required this.complete,
    required this.paused,
  });

  @override
  State<_MatchingActivityBar> createState() => _MatchingActivityBarState();
}

class _MatchingActivityBarState extends State<_MatchingActivityBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  void _syncMotion() {
    if (widget.paused || matchingReduceMotion(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _MatchingActivityBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Actividad de búsqueda',
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, _) => Row(
              children: [
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(width: 5),
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: i == widget.stage
                            ? (widget.complete
                                  ? AppColors.success
                                  : Color.lerp(
                                      colors.primary,
                                      colors.primaryContainer,
                                      0.12 + 0.38 * _pulse.value,
                                    )!)
                            : i < widget.stage
                            ? colors.primary
                            : colors.onSurface.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
