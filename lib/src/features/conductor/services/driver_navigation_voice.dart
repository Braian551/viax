import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Reproduce instrucciones locales con el sistema de voz del dispositivo.
class DriverNavigationVoice {
  static const _channel = MethodChannel('com.viax.app/navigation_voice');
  int? _announcementRoute;
  final Map<int, int> _announcedThresholds = {};
  bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void maneuver(int route, int index, double meters, String instruction) {
    if (!_supported || instruction.trim().isEmpty || !meters.isFinite) return;
    final threshold = meters <= 30
        ? 30
        : meters <= 100
        ? 100
        : meters <= 300
        ? 300
        : null;
    if (threshold == null) return;
    if (_announcementRoute != route) {
      _announcementRoute = route;
      _announcedThresholds.clear();
    }
    // El GPS puede oscilar alrededor de un umbral ya anunciado.
    final previous = _announcedThresholds[index];
    if (previous != null && previous <= threshold) return;
    _announcedThresholds[index] = threshold;
    final prefix = threshold == 30 ? '' : 'En ${meters.round()} metros, ';
    unawaited(_speak('$prefix$instruction'));
  }

  void message(String text) {
    if (_supported) unawaited(_speak(text));
  }

  Future<void> _speak(String text) async {
    try {
      await _channel.invokeMethod<void>('speak', {'text': text});
    } on MissingPluginException {
      // El dispositivo no ofrece el canal de voz.
    } on PlatformException {
      // La voz es opcional y no interrumpe el viaje.
    }
  }

  void stop() {
    _announcementRoute = null;
    _announcedThresholds.clear();
    if (!_supported) return;
    unawaited(_stop());
  }

  Future<void> _stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // El dispositivo no ofrece el canal de voz.
    } on PlatformException {
      // La sesión de audio puede haber terminado.
    }
  }
}
