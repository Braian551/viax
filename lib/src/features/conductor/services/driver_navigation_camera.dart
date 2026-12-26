import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'driver_navigation_mode.dart';

/// Estado del encuadre durante la navegación del conductor.
enum DriverCameraMode {
  following,
  freeExplore,
  overview,
  recentering,
  locationUnavailable,
}

/// Parámetros coordinados de la cámara en un instante.
class DriverCameraPose {
  final LatLng position;
  final double bearing;
  final double zoom;
  final double pitch;

  const DriverCameraPose(this.position, this.bearing, this.zoom, this.pitch);

  DriverCameraPose interpolate(DriverCameraPose end, double t) {
    final fraction = t.clamp(0.0, 1.0).toDouble();
    final longitudeDelta =
        (end.position.longitude - position.longitude + 540) % 360 - 180;
    return DriverCameraPose(
      LatLng(
        position.latitude +
            (end.position.latitude - position.latitude) * fraction,
        (position.longitude + longitudeDelta * fraction + 540) % 360 - 180,
      ),
      interpolateDriverAngle(bearing, end.bearing, fraction),
      zoom + (end.zoom - zoom) * fraction,
      pitch + (end.pitch - pitch) * fraction,
    );
  }
}

/// Interpola por el arco corto, incluso al cruzar el norte.
double interpolateDriverAngle(double from, double to, double t) {
  final delta = (to - from + 540) % 360 - 180;
  return (from + delta * t.clamp(0.0, 1.0) + 360) % 360;
}

/// Coordina los cambios de cámara a partir de muestras GPS reales.
/// No extrapola desplazamientos ni toma el rumbo de la orientación del teléfono.
class DriverNavigationCamera {
  final DriverCameraPositionFilter _filter = DriverCameraPositionFilter();
  DriverCameraMode mode = DriverCameraMode.following;
  bool headingUp = true;
  DriverCameraPose? _start;
  DriverCameraPose? _target;
  DateTime? _startedAt;
  Duration _duration = Duration.zero;
  DateTime? _lastFixAt;
  LatLng? _lastCoursePoint;
  DateTime? _lastCourseTime;
  double _course = 0;
  bool _hasCourse = false;
  bool _usedCompass = false;
  double _zoom = DriverNavigationMode.stoppedZoom;
  double _pitch = 40;
  DriverCameraPose? _puckStart;
  DriverCameraPose? _puckTarget;
  DateTime? _puckAt;
  Duration _puckDuration = Duration.zero;

  double get course => _course;
  bool get hasCourse => _hasCourse;
  DriverCameraPose? get target => _target;
  bool get follows =>
      mode == DriverCameraMode.following ||
      mode == DriverCameraMode.recentering;
  bool get hasTarget => _target != null;

  /// Acepta curso de la vía solo cuando el consumidor confirmó la coincidencia.
  bool update({
    required LatLng position,
    required double accuracy,
    required double speed,
    required DateTime timestamp,
    required DateTime now,
    double? gpsBearing,
    double? bearingAccuracy,
    double? routeBearing,
    LatLng? matchedPosition,
  }) {
    if (!position.latitude.isFinite ||
        !position.longitude.isFinite ||
        position.latitude.abs() > 90 ||
        position.longitude.abs() > 180 ||
        !accuracy.isFinite ||
        accuracy <= 0 ||
        accuracy > 50 ||
        (_lastFixAt != null && !timestamp.isAfter(_lastFixAt!))) {
      return false;
    }
    final previousTime = _lastFixAt;
    final filtered = _filter.update(position, accuracy, speed, timestamp);
    _lastFixAt = timestamp;
    final point =
        matchedPosition != null &&
            accuracy <= 12 &&
            filtered == position &&
            const Distance().as(LengthUnit.Meter, filtered, matchedPosition) <=
                8
        ? matchedPosition
        : filtered;

    final previousPuck = _puckTarget;
    final moved =
        previousPuck == null ||
        const Distance().as(
              LengthUnit.Meter,
              previousPuck.position,
              filtered,
            ) >=
            2;
    final lastCoursePoint = _lastCoursePoint;
    final lastCourseTime = _lastCourseTime;
    final courseDistance = lastCoursePoint == null
        ? 0.0
        : const Distance().as(LengthUnit.Meter, lastCoursePoint, point);
    final elapsedSeconds = lastCourseTime == null
        ? 0.0
        : timestamp.difference(lastCourseTime).inMilliseconds / 1000;
    // Algunos dispositivos entregan velocidad cero aun cuando cambia la posición.
    final displacementCourse =
        elapsedSeconds > 0 &&
        elapsedSeconds <= 10 &&
        courseDistance >= math.max(12, accuracy * 2) &&
        courseDistance / elapsedSeconds >= 1.5 &&
        courseDistance / elapsedSeconds <= 65;
    final gpsMoving = speed.isFinite && speed >= 1.5 && moved;
    if (!_hasCourse && routeBearing != null && routeBearing.isFinite) {
      _course = (routeBearing + 360) % 360;
      _hasCourse = true;
    } else if (gpsMoving || displacementCourse) {
      if (routeBearing != null && routeBearing.isFinite) {
        _course = (routeBearing + 360) % 360;
        _hasCourse = true;
      } else if (gpsMoving &&
          gpsBearing != null &&
          gpsBearing.isFinite &&
          gpsBearing >= 0 &&
          gpsBearing <= 360 &&
          (bearingAccuracy == null ||
              !bearingAccuracy.isFinite ||
              bearingAccuracy <= 0 ||
              bearingAccuracy <= 45)) {
        _course = gpsBearing % 360;
        _hasCourse = true;
      } else if (lastCoursePoint != null &&
          courseDistance >= math.max(5, accuracy)) {
        _course = const Distance().bearing(lastCoursePoint, point);
        _hasCourse = true;
      }
      _lastCoursePoint = point;
      _lastCourseTime = timestamp;
    }
    if (_lastCoursePoint == null ||
        _lastCourseTime == null ||
        elapsedSeconds > 10) {
      _lastCoursePoint = point;
      _lastCourseTime = timestamp;
    }
    if (mode == DriverCameraMode.locationUnavailable) {
      mode = DriverCameraMode.following;
    }
    final pose = DriverCameraPose(
      point,
      headingUp ? _course : 0,
      _zoom,
      _pitch,
    );
    final interval = previousTime == null
        ? 0
        : timestamp.difference(previousTime).inMilliseconds;
    final duration = Duration(milliseconds: interval.clamp(350, 1400));
    _puckStart = puckSample(now) ?? pose;
    _puckTarget = DriverCameraPose(point, _course, _zoom, _pitch);
    _puckAt = now;
    _puckDuration = previousTime == null ? Duration.zero : duration;
    _retarget(pose, now, duration);
    return true;
  }

  void configure({
    required double zoom,
    required double pitch,
    required DateTime now,
    bool? headingUp,
  }) {
    final nextHeadingUp = headingUp ?? this.headingUp;
    if ((_zoom - zoom).abs() < 0.15 &&
        (_pitch - pitch).abs() < 0.5 &&
        nextHeadingUp == this.headingUp) {
      return;
    }
    _zoom = zoom;
    _pitch = pitch;
    this.headingUp = nextHeadingUp;
    final target = _target;
    if (target == null) return;
    _retarget(
      DriverCameraPose(
        target.position,
        this.headingUp ? _course : 0,
        zoom,
        pitch,
      ),
      now,
      const Duration(milliseconds: 500),
    );
  }

  void explore() => mode = DriverCameraMode.freeExplore;
  void overview() => mode = DriverCameraMode.overview;

  /// La vía puede aportar un rumbo inicial aunque el vehículo esté detenido.
  void alignToRouteIfUnknown(double bearing, DateTime now) {
    if (_hasCourse || !bearing.isFinite) return;
    _course = (bearing + 360) % 360;
    _hasCourse = true;
    final target = _target;
    final puck = _puckTarget;
    if (target == null || puck == null) return;
    _puckStart = puckSample(now) ?? puck;
    _puckTarget = DriverCameraPose(
      puck.position,
      _course,
      puck.zoom,
      puck.pitch,
    );
    _puckAt = now;
    _puckDuration = const Duration(milliseconds: 500);
    _retarget(
      DriverCameraPose(
        target.position,
        headingUp ? _course : 0,
        target.zoom,
        target.pitch,
      ),
      now,
      const Duration(milliseconds: 500),
    );
  }

  /// La brújula solo aporta un rumbo inicial provisional y nunca sigue el teléfono.
  bool seedFromCompass(double trueHeading, double accuracy, DateTime now) {
    if (_hasCourse ||
        _usedCompass ||
        !trueHeading.isFinite ||
        trueHeading < 0 ||
        trueHeading >= 360 ||
        !accuracy.isFinite ||
        accuracy <= 0 ||
        accuracy > 20) {
      return false;
    }
    _usedCompass = true;
    alignToRouteIfUnknown(trueHeading, now);
    _hasCourse = false;
    return true;
  }

  void locationUnavailable() {
    if (follows) mode = DriverCameraMode.locationUnavailable;
  }

  /// Reanuda desde la cámara real después de una exploración o vista general.
  void recenter(DateTime now, {DriverCameraPose? from}) {
    if (_target == null) {
      mode = DriverCameraMode.locationUnavailable;
      return;
    }
    final current = from ?? sample(now) ?? _target;
    mode = DriverCameraMode.recentering;
    _start = current;
    _startedAt = now;
    _duration = const Duration(milliseconds: 600);
  }

  void _retarget(DriverCameraPose target, DateTime now, Duration duration) {
    final previousStart = _startedAt;
    final previousDuration = _duration;
    final current = sample(now);
    _start = current ?? target;
    _target = target;
    _startedAt = now;
    _duration = current == null ? Duration.zero : duration;
    if (mode == DriverCameraMode.recentering && previousStart != null) {
      final remaining = previousDuration - now.difference(previousStart);
      _duration = remaining > Duration.zero ? remaining : Duration.zero;
    }
  }

  /// El indicador conserva el rumbo vial aunque la cámara mire al norte.
  DriverCameraPose? puckSample(DateTime now) {
    final start = _puckStart;
    final target = _puckTarget;
    final at = _puckAt;
    if (start == null ||
        target == null ||
        at == null ||
        _puckDuration == Duration.zero) {
      return target;
    }
    final t = (now.difference(at).inMicroseconds / _puckDuration.inMicroseconds)
        .clamp(0.0, 1.0)
        .toDouble();
    return start.interpolate(target, t * t * (3 - 2 * t));
  }

  bool puckAnimating(DateTime now) =>
      _puckAt != null && now.difference(_puckAt!) < _puckDuration;

  DriverCameraPose? finish() {
    _start = _target;
    _duration = Duration.zero;
    _puckStart = _puckTarget;
    _puckDuration = Duration.zero;
    if (mode == DriverCameraMode.recentering) mode = DriverCameraMode.following;
    return _target;
  }

  bool animating(DateTime now) {
    final start = _startedAt;
    return follows && start != null && now.difference(start) < _duration;
  }

  DriverCameraPose? sample(DateTime now) {
    final start = _start;
    final target = _target;
    final time = _startedAt;
    if (start == null ||
        target == null ||
        time == null ||
        _duration == Duration.zero) {
      if (mode == DriverCameraMode.recentering) {
        mode = DriverCameraMode.following;
      }
      return target;
    }
    final t = (now.difference(time).inMicroseconds / _duration.inMicroseconds)
        .clamp(0.0, 1.0)
        .toDouble();
    if (t >= 1 && mode == DriverCameraMode.recentering) {
      mode = DriverCameraMode.following;
    }
    // Interpolación continua entre muestras, con desaceleración suave al final.
    return start.interpolate(target, t * t * (3 - 2 * t));
  }
}
