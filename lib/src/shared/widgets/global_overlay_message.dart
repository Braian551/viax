import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Presenta los avisos temporales por encima de las rutas y sus diálogos.
class GlobalOverlayMessage {
  static final ValueNotifier<_Notice?> _current = ValueNotifier(null);

  static void showSuccess(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!context.mounted) return;
    _showMessage(
      message,
      const Color(0xFF1F8A3B),
      Icons.check_circle_rounded,
      duration,
    );
  }

  static void showError(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 4),
  }) {
    if (!context.mounted) return;
    _showMessage(
      message,
      const Color(0xFFB00020),
      Icons.error_rounded,
      duration,
    );
  }

  static void _showMessage(
    String message,
    Color color,
    IconData icon,
    Duration duration,
  ) {
    showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: color,
        duration: duration,
      ),
    );
  }

  /// Conserva el contenido y las acciones de las barras existentes.
  static void showSnackBar(SnackBar snackBar) {
    final notice = _Notice(snackBar);
    void show() => _current.value = notice;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) => show());
    } else {
      show();
    }
  }

  static void hide() => _current.value = null;
}

class _Notice {
  final SnackBar snackBar;
  const _Notice(this.snackBar);
}

/// Se coloca fuera del navegador para permanecer sobre rutas y modales.
class GlobalOverlayMessageHost extends StatefulWidget {
  final Widget child;

  const GlobalOverlayMessageHost({super.key, required this.child});

  @override
  State<GlobalOverlayMessageHost> createState() =>
      _GlobalOverlayMessageHostState();
}

class _GlobalOverlayMessageHostState extends State<GlobalOverlayMessageHost> {
  Timer? _timer;
  _Notice? _notice;
  _Notice? _visibleNotice;

  @override
  void initState() {
    super.initState();
    GlobalOverlayMessage._current.addListener(_updateNotice);
    _notice = GlobalOverlayMessage._current.value;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    final notice = _notice;
    if (notice == null) return;
    if (!notice.snackBar.persist &&
        !(MediaQuery.maybeOf(context)?.accessibleNavigation ?? false)) {
      _timer = Timer(notice.snackBar.duration, () => _dismiss(notice));
    }
    if (notice.snackBar.onVisible != null &&
        !identical(_visibleNotice, notice)) {
      _visibleNotice = notice;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && identical(_notice, notice)) notice.snackBar.onVisible!();
      });
    }
  }

  void _updateNotice() {
    if (!mounted) return;
    setState(() => _notice = GlobalOverlayMessage._current.value);
    _startTimer();
  }

  void _dismiss(_Notice notice) {
    if (identical(GlobalOverlayMessage._current.value, notice)) {
      GlobalOverlayMessage.hide();
    }
  }

  @override
  void dispose() {
    GlobalOverlayMessage._current.removeListener(_updateNotice);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notice = _notice;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                reverseDuration: const Duration(milliseconds: 180),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.topCenter,
                  children: [...previous, ?current],
                ),
                transitionBuilder: (child, animation) => SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -1.5),
                    end: Offset.zero,
                  ).animate(animation),
                  child: FadeTransition(opacity: animation, child: child),
                ),
                child: notice == null
                    ? const SizedBox.shrink()
                    : Align(
                        key: ValueKey(notice),
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 600),
                          child: GestureDetector(
                            onVerticalDragEnd: (details) {
                              if ((details.primaryVelocity ?? 0) < -150) {
                                _dismiss(notice);
                              }
                            },
                            child: _NoticeCard(
                              snackBar: notice.snackBar,
                              onDismiss: () => _dismiss(notice),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final SnackBar snackBar;
  final VoidCallback onDismiss;

  const _NoticeCard({required this.snackBar, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background =
        snackBar.backgroundColor ??
        theme.snackBarTheme.backgroundColor ??
        (theme.brightness == Brightness.dark
            ? const Color(0xFFE5E5E5)
            : const Color(0xFF303030));
    final foreground =
        ThemeData.estimateBrightnessForColor(background) == Brightness.dark
        ? Colors.white
        : const Color(0xFF202124);
    final action = snackBar.action;
    final actionButton = action == null
        ? null
        : TextButton(
            onPressed: () {
              onDismiss();
              action.onPressed();
            },
            style: TextButton.styleFrom(
              foregroundColor: action.textColor ?? foreground,
            ),
            child: Text(action.label),
          );
    final closeButton = (snackBar.showCloseIcon ?? snackBar.persist)
        ? IconButton(
            onPressed: onDismiss,
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            color: snackBar.closeIconColor ?? foreground,
            icon: const Icon(Icons.close),
          )
        : null;
    final content = DefaultTextStyle.merge(
      style: TextStyle(
        color: foreground,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: foreground),
        child: snackBar.content,
      ),
    );

    return Semantics(
      liveRegion: true,
      child: Material(
        color: background,
        elevation: snackBar.elevation ?? 6,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 340 && actionButton != null) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    content,
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [actionButton, ?closeButton],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: content),
                  ?actionButton,
                  ?closeButton,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
