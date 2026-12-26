import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Preferencia de visualización independiente del estado del viaje.
enum DriverNavigationMode {
  twoD('2d'),
  navigation('2.5d'),
  threeD('3d'),
  super3D('super3d');

  const DriverNavigationMode(this.key);
  final String key;

  /// Mantiene una vista cercana al detenerse y limita la apertura en carretera.
  static const double stoppedZoom = 18.8;
  static const double fastRoadZoom = 17.2;
  static const double maneuverZoom = 19.2;

  static DriverNavigationMode fromKey(String? key) =>
      values.firstWhere((mode) => mode.key == key, orElse: () => navigation);

  /// Las perspectivas 3D muestran edificios elevados.
  bool get shows3dObjects => this == threeD || this == super3D;

  double get pitch => switch (this) {
    twoD => 0,
    navigation => 40,
    threeD => 52,
    super3D => 62,
  };

  double navigationPitch(double? maneuverMeters) =>
      this == super3D && maneuverMeters != null && maneuverMeters < 100
      ? 55
      : pitch;

  double navigationZoom(double speedKmh, double? maneuverMeters) {
    final speed = speedKmh.isFinite ? speedKmh.clamp(0, 110) : 0;
    final cruising = stoppedZoom + (fastRoadZoom - stoppedZoom) * (speed / 110);
    if (maneuverMeters == null ||
        !maneuverMeters.isFinite ||
        maneuverMeters >= 250) {
      return cruising;
    }
    final proximity = (1 - maneuverMeters.clamp(0, 250) / 250).toDouble();
    return cruising + (maneuverZoom - cruising) * proximity;
  }
}

/// Encuadre compartido por la cámara y el indicador del conductor.
class DriverNavigationFraming {
  static ({double top, double bottom}) padding(
    double height, double extent, {double? overlayTop}
  ) {
    if (height <= 0) return (top: 0, bottom: 0);
    final bottom = (height * extent + 44).clamp(0.0, height * 0.68).toDouble();
    final visibleBottom = height - bottom;
    final visibleTop = math.min(
      overlayTop ?? height * 0.22, visibleBottom * 0.8,
    );
    // Situar el indicador al 70 % del área visible para mostrar la vía siguiente.
    final anchor = visibleTop + (visibleBottom - visibleTop) * 0.70;
    final top = (2 * anchor - visibleBottom)
        .clamp(0.0, math.max(0.0, visibleBottom - 1))
        .toDouble();
    return (top: top, bottom: bottom);
  }

  static double anchorY(double height, double extent, {double? overlayTop}) {
    final insets = padding(height, extent, overlayTop: overlayTop);
    return (height + insets.top - insets.bottom) / 2;
  }
}

/// Progreso sobre la geometría de Directions, usado solo para orientar la vista.
/// Nunca modifica las coordenadas GPS usadas para registrar el viaje.
class DriverRouteProgress {
  DriverRouteProgress(List<LatLng> geometry, List<LatLng?> maneuvers)
    : _geometry = List.of(geometry) {
    if (_geometry.length < 2) return;
    for (var i = 1; i < _geometry.length; i++) {
      _lengths.add(_lengths.last + _distance(_geometry[i - 1], _geometry[i]));
    }
    var start = 0;
    for (var i = 0; i < maneuvers.length; i++) {
      final point = maneuvers[i];
      if (point == null) continue;
      final match = _nearest(point, start, _geometry.length - 2);
      if (match == null || match.distance > 35) continue;
      start = match.segment;
      if (i > 0) _maneuvers.add((index: i, offset: match.offset));
    }
  }

  final List<LatLng> _geometry;
  final List<double> _lengths = [0];
  final List<({int index, double offset})> _maneuvers = [];
  int _segment = 0;
  int? _matchedSegment;
  double _progress = 0;
  LatLng? _lastAcceptedPosition;
  DateTime? _lastMatchAt;
  int? nextManeuverIndex;
  double? nextManeuverMeters;
  LatLng? snappedPosition;
  double? distanceToRoute;

  double get lengthMeters => _lengths.last;
  double get progressMeters => _progress;
  int? get matchedSegment => _matchedSegment;
  int? get reliableSegment => snappedPosition == null ? null : _matchedSegment;

  double get segmentFraction {
    final index = _matchedSegment;
    if (index == null) return 0;
    final span = _lengths[index + 1] - _lengths[index];
    return span > 0 ? ((_progress - _lengths[index]) / span).clamp(0.0, 1.0).toDouble() : 0;
  }

  int? get currentStepIndex {
    if (reliableSegment == null) return null;
    var index = 0;
    for (final maneuver in _maneuvers) {
      if (maneuver.offset > _progress) break;
      index = maneuver.index;
    }
    return index;
  }
  double get progressFraction => lengthMeters > 0
      ? (_progress / lengthMeters).clamp(0.0, 1.0).toDouble()
      : 0;

  double? maneuverOffset(int index) {
    for (final maneuver in _maneuvers) {
      if (maneuver.index == index) return maneuver.offset;
    }
    return null;
  }

  /// Interpola sobre la vía sin suavizar ni cortar sus curvas.
  LatLng pointAt(double meters) {
    if (_geometry.isEmpty) throw StateError('Ruta vacía');
    if (_geometry.length == 1 || meters <= 0) return _geometry.first;
    if (meters >= lengthMeters) return _geometry.last;
    final low = _segmentAt(meters);
    final high = low + 1;
    final span = _lengths[high] - _lengths[low];
    final t = span == 0 ? 0.0 : (meters - _lengths[low]) / span;
    final a = _geometry[low];
    final b = _geometry[high];
    return LatLng(a.latitude + (b.latitude - a.latitude) * t,
        a.longitude + (b.longitude - a.longitude) * t);
  }

  int _segmentAt(double meters) {
    var low = 0;
    var high = _lengths.length - 1;
    while (high - low > 1) {
      final mid = (low + high) ~/ 2;
      if (_lengths[mid] <= meters) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return low;
  }

  List<LatLng> section(double start, double end) {
    if (_geometry.length < 2 || end <= start) return [];
    final from = start.clamp(0.0, lengthMeters).toDouble();
    final to = end.clamp(from, lengthMeters).toDouble();
    if (to <= from) return [];
    return [
      pointAt(from),
      for (var i = _segmentAt(from) + 1;
          i < _geometry.length - 1 && _lengths[i] < to;
          i++)
        if (_lengths[i] > from && _lengths[i] < to) _geometry[i],
      pointAt(to),
    ];
  }

  static double _distance(LatLng a, LatLng b) =>
      const Distance().as(LengthUnit.Meter, a, b);

  // Proyectar sobre segmentos próximos conserva el orden incluso en cruces.
  ({int segment, double distance, double offset})? _nearest(
    LatLng point,
    int first,
    int last,
  ) {
    if (_lengths.length != _geometry.length || first > last) return null;
    ({int segment, double distance, double offset})? best;
    final scale = math.cos(point.latitude * math.pi / 180);
    const metersPerDegree = 111195.0;
    for (var i = first; i <= last; i++) {
      final a = _geometry[i];
      final b = _geometry[i + 1];
      final dx = (b.longitude - a.longitude) * scale;
      final dy = b.latitude - a.latitude;
      final px = (point.longitude - a.longitude) * scale;
      final py = point.latitude - a.latitude;
      final denominator = dx * dx + dy * dy;
      final t = denominator == 0
          ? 0.0
          : ((px * dx + py * dy) / denominator).clamp(0.0, 1.0);
      final ex = px - dx * t;
      final ey = py - dy * t;
      final distance = math.sqrt(ex * ex + ey * ey) * metersPerDegree;
      if (best == null || distance < best.distance) {
        best = (
          segment: i,
          distance: distance,
          offset: _lengths[i] + (_lengths[i + 1] - _lengths[i]) * t,
        );
        if (distance < 0.5) break;
      }
    }
    return best;
  }

  void update(
    LatLng position,
    double accuracy, {
    double? heading,
    double? speed,
  }) {
    snappedPosition = null;
    _matchedSegment = null;
    distanceToRoute = null;
    final previousManeuver = nextManeuverIndex;
    final previousMeters = nextManeuverMeters;
    nextManeuverIndex = null;
    nextManeuverMeters = null;
    if (!accuracy.isFinite ||
        accuracy <= 0 ||
        accuracy > 30 ||
        !position.latitude.isFinite ||
        !position.longitude.isFinite ||
        _geometry.length < 2) {
      // Una lectura imprecisa aislada no debe borrar la última indicación confirmada.
      if (_lastMatchAt != null &&
          DateTime.now().difference(_lastMatchAt!) < const Duration(seconds: 10)) {
        nextManeuverIndex = previousManeuver;
        nextManeuverMeters = previousMeters;
      }
      return;
    }
    // La ventana se mide en metros para rutas con muchos vértices próximos.
    final displacement = _distance(_lastAcceptedPosition ?? _geometry.first, position);
    final endOffset = math.min(lengthMeters, _progress + math.max(120, displacement * 2 + 40));
    final lastSegment = math.min(
      _geometry.length - 2,
      math.min(_segment + 2000, math.max(_segment + 50, _segmentAt(endOffset))),
    );
    final match = _nearest(
      position,
      math.max(0, _segment - 3),
      lastSegment,
    );
    distanceToRoute = match?.distance;
    if (match == null ||
        match.distance > math.min(35, math.max(15, accuracy * 1.5)) ||
        match.offset < _progress - 12) {
      return;
    }
    // Un cruce cercano no debe adelantar el progreso a otra vuelta de la ruta.
    if (match.offset - _progress > displacement * 2 + 40) return;
    _segment = math.max(_segment, match.segment);
    _matchedSegment = _segment;
    _progress = math.max(_progress, match.offset);
    _lastAcceptedPosition = position;
    _lastMatchAt = DateTime.now();
    // Solo acercar la vista a la vía con precisión y rumbo suficientes.
    if (accuracy <= 6 &&
        speed != null &&
        speed >= 2 &&
        heading != null &&
        heading.isFinite &&
        heading >= 0 &&
        heading <= 360 &&
        match.distance <= math.min(4, accuracy * 0.65)) {
      final a = _geometry[match.segment];
      final b = _geometry[match.segment + 1];
      final scale = math.cos(position.latitude * math.pi / 180);
      final dx = (b.longitude - a.longitude) * scale;
      final dy = b.latitude - a.latitude;
      final lengthSquared = dx * dx + dy * dy;
      final bearing = (math.atan2(dx, dy) * 180 / math.pi + 360) % 360;
      final angle = ((heading - bearing + 540) % 360 - 180).abs();
      final before = match.segment > 2
          ? _nearest(
              position,
              math.max(0, match.segment - 12),
              match.segment - 3,
            )
          : null;
      final after =
          match.segment + 3 <=
              math.min(_geometry.length - 2, match.segment + 12)
          ? _nearest(
              position,
              match.segment + 3,
              math.min(_geometry.length - 2, match.segment + 12),
            )
          : null;
      final ambiguous = [
        before,
        after,
      ].any((other) => other != null && other.distance <= match.distance + 3);
      if (lengthSquared > 0 && angle <= 15 && !ambiguous) {
        final px = (position.longitude - a.longitude) * scale;
        final py = position.latitude - a.latitude;
        final t = ((px * dx + py * dy) / lengthSquared).clamp(0.0, 1.0);
        snappedPosition = LatLng(
          a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t,
        );
      }
    }
    for (final maneuver in _maneuvers) {
      if (maneuver.offset > _progress - 5) {
        nextManeuverIndex = maneuver.index;
        nextManeuverMeters = math.max(0.0, maneuver.offset - _progress);
        break;
      }
    }
  }
}

/// Suaviza el rumbo por el arco más corto al cruzar el norte.
double smoothDriverBearing(double previous, double incoming) {
  final delta = (incoming - previous + 540) % 360 - 180;
  return (previous + delta * 0.45 + 360) % 360;
}

/// Filtra el centro de cámara sin alterar el GPS que se registra para el viaje.
class DriverCameraPositionFilter {
  LatLng? _accepted;
  DateTime? _lastObservation;
  LatLng? _pending;

  LatLng update(
    LatLng point,
    double accuracy,
    double speed,
    DateTime timestamp,
  ) {
    final previous = _accepted;
    final lastTime = _lastObservation;
    _lastObservation = timestamp;
    if (previous == null || lastTime == null) {
      _accepted = point;
      return point;
    }
    const distance = Distance();
    final displacement = distance.as(LengthUnit.Meter, previous, point);
    final seconds = math.max(
      1.0,
      timestamp.difference(lastTime).inMilliseconds / 1000,
    );
    if (!accuracy.isFinite || accuracy <= 0 || accuracy > 50) return previous;
    if (displacement > math.max(100, seconds * 65 + accuracy * 2)) {
      final pending = _pending;
      if (pending == null ||
          distance.as(LengthUnit.Meter, pending, point) > 35) {
        _pending = point;
        return previous;
      }
    } else if (speed.isFinite &&
        speed >= 0 &&
        speed < 1 &&
        displacement < math.max(10, accuracy * 1.5)) {
      _pending = null;
      return previous;
    }
    _pending = null;
    _accepted = point;
    return point;
  }

  void reset() {
    _accepted = null;
    _lastObservation = null;
    _pending = null;
  }
}
