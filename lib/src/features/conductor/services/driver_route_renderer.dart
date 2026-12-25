import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:latlong2/latlong.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';
import 'package:viax/src/global/services/mapbox_service.dart';
import 'package:viax/src/theme/navigation_route_colors.dart';

import 'driver_navigation_mode.dart';
import 'driver_route_geometry.dart';

/// Administra las capas nativas de un estilo de Mapbox durante un viaje.
class DriverRouteRenderer {
  DriverRouteRenderer(this.style);

  final StyleManager style;
  bool showTraffic = true;
  static const _prefix = 'viax-navigation-';
  static const _route = '${_prefix}route';
  static const _traffic = '${_prefix}traffic';
  static const _link = '${_prefix}vehicle-link';
  static const _connector = '${_prefix}connector';
  static const _arrows = '${_prefix}arrows';
  static const _heads = '${_prefix}heads';
  static const _markers = '${_prefix}markers';
  static const _labels = '${_prefix}labels';
  static const _casingLayer = '${_prefix}casing';
  static const _fillLayer = '${_prefix}fill';
  static const _trafficLayer = '${_prefix}traffic-line';
  static const _linkCasing = '${_prefix}link-casing';
  static const _linkFill = '${_prefix}link-fill';
  static const _connectorLayer = '${_prefix}connector-line';
  static const _arrowCasing = '${_prefix}arrow-casing';
  static const _arrowFill = '${_prefix}arrow-fill';
  static const _headLayer = '${_prefix}arrow-head';
  static const _markerLayer = '${_prefix}marker-icons';
  static const _fallbackMarkerLayer = '${_prefix}marker-fallback';
  static const _labelLayer = '${_prefix}label-icons';
  static const _pickupIcon = '${_prefix}pickup-icon';
  static const _destinationIcon = '${_prefix}destination-icon';
  static const _arrowIcon = '${_prefix}arrow-icon';
  static const _pickupLabel = '${_prefix}pickup-label';
  static const _destinationLabel = '${_prefix}destination-label';
  static const _maneuverLabel = '${_prefix}maneuver-label';
  static const _sources = [
    _route,
    _traffic,
    _connector,
    _link,
    _arrows,
    _heads,
    _markers,
    _labels,
  ];
  static const _layers = [
    _labelLayer,
    _markerLayer,
    _fallbackMarkerLayer,
    _headLayer,
    _arrowFill,
    _arrowCasing,
    _connectorLayer,
    _linkFill,
    _linkCasing,
    _trafficLayer,
    _fillLayer,
    _casingLayer,
  ];
  static const _empty = '{"type":"FeatureCollection","features":[]}';
  // Mapbox Standard atenúa las capas con la luz nocturna. Conservamos sus colores.
  static const double _routeEmissiveStrength = 1.0;
  static const _width = <Object>[
    'interpolate',
    ['linear'],
    ['zoom'],
    12,
    3,
    14,
    5,
    16,
    8,
    18,
    12,
    20,
    16,
  ];
  static const _outlineWidth = <Object>[
    'interpolate',
    ['linear'],
    ['zoom'],
    12,
    5,
    14,
    7,
    16,
    11,
    18,
    16,
    20,
    21,
  ];
  static const _arrowOutlineWidth = <Object>[
    'interpolate',
    ['linear'],
    ['zoom'],
    15,
    5,
    18,
    8,
    20,
    10,
  ];
  static const _arrowWidth = <Object>[
    'interpolate',
    ['linear'],
    ['zoom'],
    15,
    2,
    18,
    5,
    20,
    7,
  ];

  Future<void> _queue = Future<void>.value();
  bool _closed = false;
  bool _ready = false;
  bool _dark = false;
  final Set<String> _availableImages = {};
  MapboxRoute? _data;
  DriverRouteProgress? _progress;
  String? _lastVisualKey;
  String? _lastLabel;
  String? _lastLink;
  double _lastTrim = -1;
  double _lastTrimMeters = -1;
  double _lastTrafficProgress = -1;
  final List<({double start, double end, String level})> _trafficRuns = [];

  Future<void> _schedule(Future<void> Function() action) {
    final next = _queue
        .then((_) async {
          if (!_closed) await action();
        })
        .catchError((Object e) {
          debugPrint('No se pudieron actualizar las capas de navegación: $e');
        });
    _queue = next;
    return next;
  }

  static String _color(int color) =>
      '#${(color & 0xffffff).toRadixString(16).padLeft(6, '0')}';

  // Las secciones conservan el nivel de tráfico para adaptar su color al cambiar el tema.
  static List<Object> _trafficColors(bool dark) => [
    'match',
    ['get', 'level'],
    for (final level in ['moderate', 'heavy', 'severe']) ...[
      level,
      ['to-color', _color(NavigationRouteColors.forCongestion(level, dark: dark))],
    ],
    ['to-color', _color(NavigationRouteColors.fillFor(dark))],
  ];

  Future<void> initialize({required bool dark}) => _schedule(() async {
    _dark = dark;
    _ready = false;
    _lastLabel = null;
    _lastVisualKey = null;
    _availableImages.clear();
    // El estilo puede recuperarse con identificadores de una carga anterior.
    await _removeResources();
    for (final source in _sources) {
      await style.addSource(
        GeoJsonSource(id: source, data: _empty, lineMetrics: source == _route),
      );
    }
    await _tryAddImage(_pickupIcon, _marker(false));
    await _tryAddImage(_destinationIcon, _marker(true));
    await _tryAddImage(_arrowIcon, _arrowHead());
    await _tryAddImage(
      _pickupLabel,
      _label('Punto de recogida', background: NavigationRouteColors.pickup),
    );
    await _tryAddImage(_destinationLabel, _label('Destino'));
    await style.addLayer(
      LineLayer(
        id: _casingLayer,
        sourceId: _route,
        slot: 'top',
        lineColor: NavigationRouteColors.casingFor(dark),
        lineEmissiveStrength: _routeEmissiveStrength,
        lineWidthExpression: _outlineWidth,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineTrimOffset: [0, 0],
        lineOcclusionOpacity: 0,
        lineElevationReference: LineElevationReference.GROUND,
      ),
    );
    await style.addLayer(
      LineLayer(
        id: _fillLayer,
        sourceId: _route,
        slot: 'top',
        lineColor: NavigationRouteColors.fillFor(dark),
        lineEmissiveStrength: _routeEmissiveStrength,
        lineWidthExpression: _width,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineTrimOffset: [0, 0],
        lineOcclusionOpacity: 0,
        lineElevationReference: LineElevationReference.GROUND,
      ),
    );
    await style.addLayer(
      LineLayer(
        id: _trafficLayer,
        sourceId: _traffic,
        slot: 'top',
        lineColorExpression: _trafficColors(dark),
        lineEmissiveStrength: _routeEmissiveStrength,
        lineWidthExpression: _width,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineOcclusionOpacity: 0,
        lineElevationReference: LineElevationReference.GROUND,
      ),
    );
    // Unir únicamente ajustes de posición confirmados y muy próximos a la vía.
    await style.addLayer(
      LineLayer(
        id: _linkCasing,
        sourceId: _link,
        slot: 'top',
        lineColor: NavigationRouteColors.casingFor(dark),
        lineEmissiveStrength: _routeEmissiveStrength,
        lineWidthExpression: _outlineWidth,
        lineCap: LineCap.ROUND,
        lineElevationReference: LineElevationReference.GROUND,
      ),
    );
    await style.addLayer(
      LineLayer(
        id: _linkFill,
        sourceId: _link,
        slot: 'top',
        lineColor: NavigationRouteColors.fillFor(dark),
        lineEmissiveStrength: _routeEmissiveStrength,
        lineWidthExpression: _width,
        lineCap: LineCap.ROUND,
        lineElevationReference: LineElevationReference.GROUND,
      ),
    );
    await style.addLayer(
      LineLayer(
        id: _connectorLayer,
        sourceId: _connector,
        slot: 'top',
        lineColor: 0xFF8B96A5,
        lineEmissiveStrength: _routeEmissiveStrength,
        lineWidth: 2,
        lineDasharray: [2, 3],
        lineCap: LineCap.ROUND,
      ),
    );
    await style.addLayer(
      LineLayer(
        id: _arrowCasing,
        sourceId: _arrows,
        slot: 'top',
        minZoom: 15.5,
        lineColor: NavigationRouteColors.casing,
        lineEmissiveStrength: _routeEmissiveStrength,
        lineWidthExpression: _arrowOutlineWidth,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineElevationReference: LineElevationReference.GROUND,
      ),
    );
    await style.addLayer(
      LineLayer(
        id: _arrowFill,
        sourceId: _arrows,
        slot: 'top',
        minZoom: 15.5,
        lineColor: NavigationRouteColors.maneuver,
        lineEmissiveStrength: _routeEmissiveStrength,
        lineWidthExpression: _arrowWidth,
        lineCap: LineCap.ROUND,
        lineJoin: LineJoin.ROUND,
        lineElevationReference: LineElevationReference.GROUND,
      ),
    );
    if (_availableImages.contains(_arrowIcon)) {
      // Los símbolos se renderizan sobre las líneas apoyadas en el suelo.
      await style.addLayer(
        SymbolLayer(
          id: _headLayer,
          sourceId: _heads,
          slot: 'top',
          minZoom: 15.5,
          iconImage: _arrowIcon,
          iconAnchor: IconAnchor.TOP,
          iconPitchAlignment: IconPitchAlignment.MAP,
          iconRotationAlignment: IconRotationAlignment.MAP,
          iconRotateExpression: ['get', 'bearing'],
          iconAllowOverlap: true,
          iconIgnorePlacement: true,
          iconOcclusionOpacity: 1,
          iconSizeExpression: [
            'interpolate',
            ['exponential', 2],
            ['zoom'],
            15,
            ['*', ['get', 'scaleAtZoom17'], .25],
            20,
            ['*', ['get', 'scaleAtZoom17'], 8],
          ],
        ),
      );
    } else {
      await style.addLayer(
        FillLayer(
          id: _headLayer,
          sourceId: _heads,
          slot: 'top',
          minZoom: 15.5,
          fillColor: NavigationRouteColors.maneuver,
          fillOutlineColor: NavigationRouteColors.casing,
          fillEmissiveStrength: _routeEmissiveStrength,
        ),
      );
    }
    // Mapbox resuelve colisiones entre etiquetas y marcadores.
    await style.addLayer(
      SymbolLayer(
        id: _labelLayer,
        sourceId: _labels,
        slot: 'top',
        iconImageExpression: ['get', 'icon'],
        iconAnchor: IconAnchor.BOTTOM,
        iconOffset: [0, -25],
        iconAllowOverlap: false,
        iconIgnorePlacement: false,
      ),
    );
    // El círculo nativo mantiene visible el punto si falla una imagen del estilo.
    await style.addLayer(
      CircleLayer(
        id: _fallbackMarkerLayer,
        sourceId: _markers,
        slot: 'top',
        circleRadius: 10,
        circleColorExpression: [
          'case',
          [
            '==',
            ['get', 'icon'],
            _pickupIcon,
          ],
          ['to-color', _color(NavigationRouteColors.pickup)],
          ['to-color', _color(NavigationRouteColors.destination)],
        ],
        circleStrokeColor: 0xFFFFFFFF,
        circleStrokeWidth: 3,
      ),
    );
    await style.addLayer(
      SymbolLayer(
        id: _markerLayer,
        sourceId: _markers,
        slot: 'top',
        filter: [
          '==',
          ['get', 'hasIcon'],
          true,
        ],
        iconImageExpression: ['get', 'icon'],
        iconAnchor: IconAnchor.CENTER,
        iconSizeExpression: [
          'case',
          [
            '==',
            ['get', 'near'],
            true,
          ],
          1.12,
          1.0,
        ],
        iconAllowOverlap: true,
        iconIgnorePlacement: false,
      ),
    );
    _ready = true;
  });

  Future<void> setRoute(MapboxRoute? data, DriverRouteProgress? progress) =>
      _schedule(() async {
        _data = data;
        _progress = progress;
        _lastVisualKey = null;
        _lastTrim = -1;
        _lastTrimMeters = -1;
        _lastLink = null;
        _lastTrafficProgress = -1;
        _trafficRuns.clear();
        if (!_ready) return;
        await style.setStyleLayerProperty(
          _fillLayer, 'line-color',
          _color(NavigationRouteColors.fillFor(_dark)),
        );
        final points = data?.geometry ?? const <LatLng>[];
        await _source(
          _route,
          points.length < 2
              ? _empty
              : DriverRouteGeometry.collection([
                  DriverRouteGeometry.feature(
                    'LineString',
                    points.map(DriverRouteGeometry.coordinate).toList(),
                  ),
                ]),
        );
        await _source(_traffic, _empty);
        await _source(_link, _empty);
        final traffic = showTraffic ? data?.congestion : null;
        if (traffic != null && traffic.length == points.length - 1) {
          var distance = 0.0;
          for (var i = 0; i < traffic.length; i++) {
            final end =
                distance +
                const Distance().as(LengthUnit.Meter, points[i], points[i + 1]);
            final level = switch (traffic[i]) {
              'moderate' || 'heavy' || 'severe' => traffic[i],
              _ => 'low',
            };
            if (end > distance) {
              if (_trafficRuns.isNotEmpty &&
                  _trafficRuns.last.level == level &&
                  (_trafficRuns.last.end - distance).abs() < .1) {
                final previous = _trafficRuns.removeLast();
                _trafficRuns.add((
                  start: previous.start,
                  end: end,
                  level: level,
                ));
              } else {
                _trafficRuns.add((start: distance, end: end, level: level));
              }
            }
            distance = end;
          }
        }
      });

  Future<void> update({
    required LatLng pickup,
    required LatLng destination,
    required bool showingPickup,
    required LatLng? driver,
    required int? nextIndex,
    required double? nextMeters,
  }) => _schedule(() async {
    if (!_ready) return;
    final route = _progress;
    final data = _data;
    final fraction = route?.progressFraction ?? 0;
    if (_lastTrim < 0 ||
        ((route?.progressMeters ?? 0) - _lastTrimMeters).abs() >= 2 ||
        fraction == 1) {
      final value = <double>[0, fraction];
      await style.setStyleLayerProperty(
        _casingLayer,
        'line-trim-offset',
        value,
      );
      await style.setStyleLayerProperty(_fillLayer, 'line-trim-offset', value);
      _lastTrim = fraction;
      _lastTrimMeters = route?.progressMeters ?? 0;
    }
    final progress = route?.progressMeters ?? 0;
    if (_trafficRuns.isNotEmpty &&
        (_lastTrafficProgress < 0 ||
            (progress - _lastTrafficProgress).abs() >= 5)) {
      final features = <Map<String, Object?>>[];
      if (route != null) {
        for (final run in _trafficRuns) {
          if (run.end <= progress) continue;
          final section = route.section(math.max(run.start, progress), run.end);
          if (section.length >= 2) {
            features.add(
              DriverRouteGeometry.feature(
                'LineString',
                section.map(DriverRouteGeometry.coordinate).toList(),
                {'level': run.level},
              ),
            );
          }
        }
      }
      await _source(_traffic, DriverRouteGeometry.collection(features));
      _lastTrafficProgress = progress;
    }

    final snapped = route?.snappedPosition;
    final gapToRoad = driver != null && snapped != null
        ? const Distance().as(LengthUnit.Meter, driver, snapped)
        : 0.0;
    final linkKey = gapToRoad > 1.5 && gapToRoad <= 4
        ? '${driver!.latitude.toStringAsFixed(5)},${driver.longitude.toStringAsFixed(5)}|${snapped!.latitude.toStringAsFixed(5)},${snapped.longitude.toStringAsFixed(5)}'
        : '';
    if (linkKey != _lastLink) {
      await _source(
        _link,
        linkKey.isEmpty
            ? _empty
            : DriverRouteGeometry.collection([
                DriverRouteGeometry.feature(
                  'LineString',
                  [
                    driver!,
                    snapped!,
                  ].map(DriverRouteGeometry.coordinate).toList(),
                ),
              ]),
      );
      _lastLink = linkKey;
    }

    final endpoint = data != null && data.geometry.isNotEmpty
        ? data.geometry.last
        : null;
    final requested = showingPickup ? pickup : destination;
    final nearDestination =
        !showingPickup &&
        driver != null &&
        const Distance().as(LengthUnit.Meter, driver, destination) < 80;
    final markerKey =
        '${showingPickup}_${endpoint?.latitude}_${endpoint?.longitude}_$nearDestination';
    // La conexión representa la diferencia entre la vía y la ubicación solicitada.
    if (_lastVisualKey == null || !_lastVisualKey!.startsWith('$markerKey|')) {
      final gap = endpoint == null
          ? 0.0
          : const Distance().as(LengthUnit.Meter, endpoint, requested);
      await _source(
        _connector,
        gap > 8 && gap < 150
            ? DriverRouteGeometry.collection([
                DriverRouteGeometry.feature(
                  'LineString',
                  [
                    endpoint!,
                    requested,
                  ].map(DriverRouteGeometry.coordinate).toList(),
                ),
              ])
            : _empty,
      );
      await _source(
        _markers,
        DriverRouteGeometry.collection([
          DriverRouteGeometry.feature(
            'Point',
            DriverRouteGeometry.coordinate(requested),
            {
              'icon': showingPickup ? _pickupIcon : _destinationIcon,
              'hasIcon': _availableImages.contains(
                showingPickup ? _pickupIcon : _destinationIcon,
              ),
              'near': nearDestination,
            },
          ),
        ]),
      );
    }
    final nearPickup =
        showingPickup &&
        driver != null &&
        const Distance().as(LengthUnit.Meter, driver, pickup) < 120;
    final showManeuver =
        route != null &&
        data?.steps != null &&
        nextIndex != null &&
        nextIndex < data!.steps!.length &&
        nextMeters != null &&
        nextMeters <= 220 &&
        route.maneuverOffset(nextIndex) != null;
    final second = showManeuver && nextIndex + 1 < data.steps!.length
        ? route.maneuverOffset(nextIndex + 1)
        : null;
    final showSecond =
        second != null &&
        second - progress < 100 &&
        second - (route!.maneuverOffset(nextIndex!) ?? 0) > 25;
    final showLabel = showManeuver && nextMeters > 25;
    final key =
        '$markerKey|$nextIndex|$showManeuver|$showSecond|$nearPickup|$showLabel';
    if (key == _lastVisualKey) return;
    final bodies = <Map<String, Object?>>[];
    final heads = <Map<String, Object?>>[];
    final labels = <Map<String, Object?>>[];
    if ((nearPickup || !showingPickup) &&
        _availableImages.contains(
          showingPickup ? _pickupLabel : _destinationLabel,
        )) {
      labels.add(
        DriverRouteGeometry.feature(
          'Point',
          DriverRouteGeometry.coordinate(requested),
          {'icon': showingPickup ? _pickupLabel : _destinationLabel},
        ),
      );
    }
    if (showManeuver) {
      for (final index in [nextIndex, if (showSecond) nextIndex + 1]) {
        final offset = route.maneuverOffset(index);
        final step = data.steps![index];
        if (offset == null ||
            step.maneuver == 'arrive' ||
            step.maneuver == 'depart') {
          continue;
        }
        final arrow = DriverRouteGeometry.arrow(
          route,
          offset,
          nextOffset: route.maneuverOffset(index + 1),
        );
        if (arrow != null) {
          bodies.add(arrow.body);
          heads.add(
            _availableImages.contains(_arrowIcon) ? arrow.symbol : arrow.head,
          );
        }
        if (index == nextIndex && showLabel && step.location != null) {
          final name = step.name?.trim();
          final reference = step.roadReference?.trim();
          final street = name != null && name.isNotEmpty
              ? name
              : step.instruction.trim();
          final text =
              reference != null &&
                  reference.isNotEmpty &&
                  !street.contains(reference)
              ? '$street · $reference'
              : street;
          if (text.isNotEmpty) {
            final labelKey = '$text|${step.modifier}|${step.maneuver}';
            if (_lastLabel != labelKey) {
              if (_lastLabel != null) {
                try {
                  await style.removeStyleImage(_maneuverLabel);
                } catch (_) {}
                _availableImages.remove(_maneuverLabel);
                _lastLabel = null;
              }
              if (await _tryAddImage(
                _maneuverLabel,
                _label(text, modifier: step.modifier, maneuver: step.maneuver),
              )) {
                _lastLabel = labelKey;
              }
            }
            if (_lastLabel == labelKey) {
              labels.add(
                DriverRouteGeometry.feature(
                  'Point',
                  DriverRouteGeometry.coordinate(step.location!),
                  {'icon': _maneuverLabel},
                ),
              );
            }
          }
        }
      }
    }
    await _source(_arrows, DriverRouteGeometry.collection(bodies));
    await _source(_heads, DriverRouteGeometry.collection(heads));
    await _source(_labels, DriverRouteGeometry.collection(labels));
    _lastVisualKey = key;
  });

  Future<void> setDark(bool dark) => _schedule(() async {
    _dark = dark;
    if (!_ready) return;
    await style.setStyleLayerProperty(
      _casingLayer,
      'line-color',
      _color(NavigationRouteColors.casingFor(dark)),
    );
    await style.setStyleLayerProperty(
      _linkCasing,
      'line-color',
      _color(NavigationRouteColors.casingFor(dark)),
    );
    await style.setStyleLayerProperty(
      _linkFill,
      'line-color',
      _color(NavigationRouteColors.fillFor(dark)),
    );
    await style.setStyleLayerProperty(
      _fillLayer,
      'line-color',
      _color(NavigationRouteColors.fillFor(dark)),
    );
    await style.setStyleLayerProperty(
      _trafficLayer,
      'line-color',
      jsonEncode(_trafficColors(dark)),
    );
  });

  Future<void> _source(String id, Object data) => style.setStyleSourceProperty(
    id,
    'data',
    data is String ? data : jsonEncode(data),
  );

  Future<bool> _tryAddImage(
    String id,
    ({int width, int height, dynamic picture}) image,
  ) async {
    try {
      await _addImage(id, image);
      _availableImages.add(id);
      return true;
    } catch (e) {
      debugPrint('No se pudo registrar la imagen de navegación $id: $e');
      return false;
    }
  }

  Future<void> _addImage(
    String id,
    ({int width, int height, dynamic picture}) image,
  ) async {
    final bitmap = await (image.picture as ui.Picture).toImage(
      image.width,
      image.height,
    );
    try {
      // Los SDK nativos decodifican los bytes de imagen como PNG.
      final bytes = await bitmap.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw StateError('Imagen de navegación vacía');
      await style.addStyleImage(
        id,
        2,
        MbxImage(
          width: image.width,
          height: image.height,
          data: bytes.buffer.asUint8List(
            bytes.offsetInBytes,
            bytes.lengthInBytes,
          ),
        ),
        false,
        [],
        [],
        null,
      );
    } finally {
      bitmap.dispose();
      (image.picture as ui.Picture).dispose();
    }
  }

  static ({int width, int height, dynamic picture}) _arrowHead() {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(2);
    final shape = ui.Path()
      ..moveTo(12, 1)
      ..lineTo(23, 17)
      ..lineTo(12, 14)
      ..lineTo(1, 17)
      ..close();
    canvas.drawPath(
      shape,
      ui.Paint()..color = ui.Color(NavigationRouteColors.maneuver),
    );
    canvas.drawPath(
      shape,
      ui.Paint()
        ..color = ui.Color(NavigationRouteColors.casing)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeJoin = ui.StrokeJoin.round,
    );
    return (width: 48, height: 36, picture: recorder.endRecording());
  }

  static ({int width, int height, dynamic picture}) _marker(bool destination) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(2);
    final shadow = ui.Paint()
      ..color = const ui.Color(0x35000000)
      ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2);
    canvas.drawCircle(const ui.Offset(18, 19), 14, shadow);
    canvas.drawCircle(
      const ui.Offset(18, 18),
      15,
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    canvas.drawCircle(
      const ui.Offset(18, 18),
      12,
      ui.Paint()
        ..color = ui.Color(
          destination
              ? NavigationRouteColors.destination
              : NavigationRouteColors.pickup,
        ),
    );
    final white = ui.Paint()..color = const ui.Color(0xFFFFFFFF);
    if (destination) {
      white
        ..strokeWidth = 2
        ..strokeCap = ui.StrokeCap.round;
      canvas.drawLine(const ui.Offset(14, 24), const ui.Offset(14, 12), white);
      canvas.drawPath(
        ui.Path()
          ..moveTo(15, 12)
          ..lineTo(23, 12)
          ..lineTo(21, 16)
          ..lineTo(23, 19)
          ..lineTo(15, 19)
          ..close(),
        white,
      );
    } else {
      canvas.drawCircle(const ui.Offset(18, 18), 5, white);
    }
    return (width: 72, height: 72, picture: recorder.endRecording());
  }

  static ({int width, int height, dynamic picture}) _label(
    String text, {
    String? modifier,
    String? maneuver,
    int? background,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: ui.Color(0xFFFFFFFF),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 150);
    final hasArrow =
        modifier != null ||
        const {
          'roundabout',
          'rotary',
          'roundabout turn',
          'continue',
          'new name',
        }.contains(maneuver);
    final width = (painter.width + (hasArrow ? 40 : 20)).ceil().clamp(38, 190);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)..scale(2);
    // El borde blanco separa la recogida de la ruta cuando coinciden.
    if (background != null) {
      canvas.translate(2, 2);
      final border = ui.Paint()..color = const ui.Color(0xFFFFFFFF);
      canvas.drawRRect(
        ui.RRect.fromRectAndRadius(
          ui.Rect.fromLTWH(-1.5, -1.5, width + 3.0, 33),
          const ui.Radius.circular(11.5),
        ),
        border,
      );
      canvas.drawPath(
        ui.Path()
          ..moveTo(width / 2 - 8, 28)
          ..lineTo(width / 2, 37)
          ..lineTo(width / 2 + 8, 28)
          ..close(),
        border,
      );
    }
    final paint = ui.Paint()
      ..color = ui.Color(background ?? NavigationRouteColors.label);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(0, 0, width.toDouble(), 30),
        const ui.Radius.circular(10),
      ),
      paint,
    );
    canvas.drawPath(
      ui.Path()
        ..moveTo(width / 2 - 6, 28)
        ..lineTo(width / 2, 35)
        ..lineTo(width / 2 + 6, 28)
        ..close(),
      paint,
    );
    if (hasArrow) {
      _maneuverIcon(canvas, modifier, maneuver);
    }
    painter.paint(
      canvas,
      ui.Offset(hasArrow ? 30 : 10, (30 - painter.height) / 2),
    );
    painter.dispose();
    return (
      width: (width + (background == null ? 0 : 4)) * 2,
      height: background == null ? 70 : 78,
      picture: recorder.endRecording(),
    );
  }

  // El símbolo resume el tipo de instrucción recibido de Directions.
  static void _maneuverIcon(ui.Canvas canvas, String? modifier, String? type) {
    final stroke = ui.Paint()
      ..color = const ui.Color(0xFFFFFFFF)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = ui.StrokeCap.round
      ..strokeJoin = ui.StrokeJoin.round;
    final path = ui.Path();
    if (const {'roundabout', 'rotary', 'roundabout turn'}.contains(type)) {
      path
        ..moveTo(15, 24)
        ..lineTo(15, 21)
        ..cubicTo(7, 19, 8, 9, 15, 9)
        ..cubicTo(20, 9, 21, 13, 24, 13)
        ..moveTo(21, 10)
        ..lineTo(24, 13)
        ..lineTo(21, 16);
    } else if (modifier == 'uturn' || modifier == 'u-turn') {
      path
        ..moveTo(19, 23)
        ..lineTo(19, 12)
        ..cubicTo(19, 6, 10, 6, 10, 12)
        ..lineTo(10, 19)
        ..moveTo(7, 16)
        ..lineTo(10, 19)
        ..lineTo(13, 16);
    } else if (modifier != null &&
        (modifier.contains('left') || modifier.contains('right'))) {
      final sign = modifier.contains('left') ? -1.0 : 1.0;
      path
        ..moveTo(15, 23)
        ..lineTo(15, 14)
        ..quadraticBezierTo(15, 10, 15 + sign * 7, 10)
        ..moveTo(15 + sign * 3, 7)
        ..lineTo(15 + sign * 7, 10)
        ..lineTo(15 + sign * 3, 13);
    } else if (modifier == 'straight' ||
        type == 'continue' ||
        type == 'new name') {
      path
        ..moveTo(15, 23)
        ..lineTo(15, 8)
        ..moveTo(11, 12)
        ..lineTo(15, 8)
        ..lineTo(19, 12);
    }
    canvas.drawPath(path, stroke);
  }

  Future<void> _removeResources() async {
    for (final layer in _layers) {
      try {
        await style.removeStyleLayer(layer);
      } catch (_) {}
    }
    for (final source in _sources) {
      try {
        await style.removeStyleSource(source);
      } catch (_) {}
    }
    for (final image in [
      _pickupIcon,
      _destinationIcon,
      _arrowIcon,
      _pickupLabel,
      _destinationLabel,
      _maneuverLabel,
    ]) {
      try {
        await style.removeStyleImage(image);
      } catch (_) {}
    }
  }

  Future<void> dispose() {
    _closed = true;
    return _queue.then((_) => _removeResources());
  }
}
