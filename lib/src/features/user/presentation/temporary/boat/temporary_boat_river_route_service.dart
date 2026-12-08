import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Servicio temporal para pintar rutas fluviales usando geometria de agua OSM.
///
/// Es intencionalmente local al experimento Lancha: si se elimina la carpeta
/// `temporary/boat`, desaparece todo este comportamiento sin tocar el flujo vial.
class TemporaryBoatRiverRouteService {
  TemporaryBoatRiverRouteService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;
  static const _distance = Distance();
  static const double _maxSingleSnapMeters = 6500;
  static const double _maxCombinedSnapMeters = 11000;
  static const double _maxSegmentJoinMeters = 650;
  static const double _corridorPartTargetMeters = 30000;
  static const double _corridorPaddingMeters = 6500;
  static const _overpassEndpoints = [
    'https://overpass-api.de/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
    'https://overpass.openstreetmap.ru/api/interpreter',
  ];

  // Para evitar bloqueos de CORS en endpoints públicos, se usan queries POST con
  static const _overpassHeaders = {
    // Estos headers son necesarios para evitar bloqueos CORS en algunos endpoints
    'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8',
    'Accept': 'application/json',
    'User-Agent': 'Viax-Fluvial-Route-Debug/1.0',
  };
  static final Map<String, List<_WaterwayFeature>> _cache = {};
  String _lastConnectedFailReason = 'not_started';
  String _lastMaskFailReason = 'not_started';
  String _lastOverpassFailReason = 'not_started';
  String _lastFinalFailReason = 'not_started';
  bool _lastNetworkHadPartialTemporaryError = false;

  Future<List<LatLng>?> buildRiverRoute(List<LatLng> waypoints) async {
    final result = await buildRiverRouteResult(waypoints);
    return result?.route;
  }

  String get lastFinalFailReason => _lastFinalFailReason;

  Future<TemporaryBoatRiverRouteResult?> buildRiverRouteResult( //evidencia: no es necesario que el resultado incluya las razones de fallo, pero se deja para facilitar debug y análisis de resultados
    List<LatLng> waypoints, {
    String? originDisplayAddress,
    String? destinationDisplayAddress,
  }) async {
    if (waypoints.length < 2) return null;
    _lastFinalFailReason = 'not_started';

    final waterways = await _loadWaterways(waypoints);
    debugPrint('[BoatRoute] overpass_features=${waterways.length}');
    if (waterways.isEmpty) {
      debugPrint('[BoatRoute] final_source=none');
      debugPrint('[BoatRoute] final_points=0');
      debugPrint('[BoatRoute] final_reason=$_lastOverpassFailReason');
      _lastFinalFailReason = _lastOverpassFailReason;
      return null;
    }

    final allSegments = _waterSegments(waterways);
    debugPrint('[BoatRoute] water_segments=${allSegments.length}');
    debugPrint(
      '[BoatRoute] start_nearest_water_m=${_nearestSegmentDistance(waypoints.first, allSegments).toStringAsFixed(1)}',
    );
    debugPrint(
      '[BoatRoute] end_nearest_water_m=${_nearestSegmentDistance(waypoints.last, allSegments).toStringAsFixed(1)}',
    );

    final snappedWaypoints = _snapFluvialWaypoints(
      waypoints: waypoints,
      segments: allSegments,
      originDisplayAddress: originDisplayAddress,
      destinationDisplayAddress: destinationDisplayAddress,
    );
    if (snappedWaypoints == null) {
      debugPrint('[BoatRoute] final_source=none');
      debugPrint('[BoatRoute] final_points=0');
      debugPrint('[BoatRoute] final_reason=$_lastFinalFailReason');
      return null;
    }

    final route = <LatLng>[];
    var finalReason = 'ok';
    for (var i = 0; i < snappedWaypoints.finalWaypoints.length - 1; i++) {
      final segment = _buildPaintedWaterway(
        start: snappedWaypoints.finalWaypoints[i],
        end: snappedWaypoints.finalWaypoints[i + 1],
        waterways: waterways,
      );

      if (segment == null || segment.length < 2) {
        finalReason = _lastNetworkHadPartialTemporaryError
            ? 'overpass_partial_temporary_error'
            : 'segment_${i}_no_path';
        debugPrint('[BoatRoute] final_source=none');
        debugPrint('[BoatRoute] final_points=0');
        debugPrint('[BoatRoute] final_reason=$finalReason');
        _lastFinalFailReason = finalReason;
        return null;
      }
      if (route.isNotEmpty) {
        route.addAll(segment.skip(1));
      } else {
        route.addAll(segment);
      }
    }

    final result = route.length > 1 ? route : null;
    _lastFinalFailReason = result == null ? 'empty_route' : finalReason;
    debugPrint(
      '[BoatRoute] final_source=${result == null ? 'none' : 'temporary_boat_osm_waterway'}',
    );
    debugPrint('[BoatRoute] final_points=${result?.length ?? 0}');
    debugPrint('[BoatRoute] final_reason=$_lastFinalFailReason');
    if (result == null) return null;

    return TemporaryBoatRiverRouteResult(
      route: result,
      finalWaypoints: snappedWaypoints.finalWaypoints,
      originSnap: snappedWaypoints.originSnap,
      destinationSnap: snappedWaypoints.destinationSnap,
    );
  }

  Future<List<_WaterwayFeature>> _loadWaterways(List<LatLng> waypoints) async {
    final corridorParts = _corridorBounds(waypoints);
    debugPrint('[BoatNetwork] corridor_parts=${corridorParts.length}');
    _lastOverpassFailReason = 'not_started';
    _lastNetworkHadPartialTemporaryError = false;

    final merged = <String, _WaterwayFeature>{};
    var hadTemporaryError = false;
    var hadRejectedQuery = false;

    for (var i = 0; i < corridorParts.length; i++) {
      final bounds = corridorParts[i];
      debugPrint('[BoatNetwork] part=${i + 1} bounds=${bounds.cacheKey}');
      final result = await _loadWaterwaysForBounds(bounds);
      if (result.temporaryError) hadTemporaryError = true;
      if (result.reason == 'overpass_rejected_query') hadRejectedQuery = true;

      debugPrint(
        '[BoatNetwork] part=${i + 1} features=${result.features.length}',
      );
      debugPrint('[BoatNetwork] part=${i + 1} part_status=${result.status}');
      for (final feature in result.features) {
        merged[_featureCacheKey(feature)] = feature;
      }
    }

    final features = merged.values.toList();
    debugPrint('[BoatNetwork] merged_features=${features.length}');
    debugPrint('[BoatNetwork] partial_failure=$hadTemporaryError');
    if (features.isNotEmpty) {
      _lastNetworkHadPartialTemporaryError = hadTemporaryError;
      _lastOverpassFailReason = hadTemporaryError
          ? 'overpass_partial_temporary_error'
          : 'ok';
      debugPrint('[BoatNetwork] final_reason=$_lastOverpassFailReason');
      return features;
    }

    if (hadTemporaryError) {
      _lastOverpassFailReason = 'overpass_temporary_error';
      debugPrint('[BoatNetwork] final_reason=$_lastOverpassFailReason');
      return const [];
    }
    if (hadRejectedQuery) {
      _lastOverpassFailReason = 'overpass_rejected_query';
      debugPrint('[BoatNetwork] final_reason=$_lastOverpassFailReason');
      return const [];
    }

    _lastOverpassFailReason = 'overpass_empty_or_parse_empty';
    debugPrint('[BoatNetwork] final_reason=$_lastOverpassFailReason');
    return const [];
  }

  Future<_OverpassLoadResult> _loadWaterwaysForBounds(_Bounds bounds) async {
    final cacheKey = bounds.cacheKey;
    final cached = _cache[cacheKey];
    debugPrint('[BoatRoute] overpass_bounds=$cacheKey');
    if (cached != null) {
      debugPrint('[BoatRoute] overpass_cache_hit=true');
      return _OverpassLoadResult(
        features: cached,
        reason: cached.isEmpty ? 'overpass_empty_or_parse_empty' : 'ok',
      );
    }

    var hadRejectedQuery = false;
    var hadTemporaryError = false;
    for (final phase in _overpassQueryPhases(bounds)) {
      var phaseHadTransportError = false;
      for (final endpoint in _overpassEndpoints) {
        debugPrint('[BoatRoute] overpass_endpoint=$endpoint');
        debugPrint('[BoatRoute] overpass_method=POST');
        debugPrint('[BoatRoute] overpass_query_phase=${phase.name}');
        final response = await _postOverpassQuery(endpoint, phase.query);
        if (response == null) {
          phaseHadTransportError = true;
          hadTemporaryError = true;
          continue;
        }

        debugPrint('[BoatRoute] overpass_status=${response.statusCode}');
        debugPrint('[BoatRoute] overpass_body_length=${response.body.length}');
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final parsed = _parseWaterways(response.body);
          debugPrint(
            '[BoatRoute] overpass_features=${parsed.length} phase=${phase.name}',
          );
          if (parsed.isNotEmpty) {
            _cache[cacheKey] = parsed;
            return _OverpassLoadResult(
              features: parsed,
              reason: hadTemporaryError ? 'ok_after_temporary_error' : 'ok',
              temporaryError: hadTemporaryError,
            );
          }

          break;
        }

        debugPrint(
          '[BoatRoute] overpass_response_preview=${_responsePreview(response.body)}',
        );
        if (response.statusCode == 406) {
          hadRejectedQuery = true;
          phaseHadTransportError = true;
          continue;
        }
        if (_isRetriableOverpassStatus(response.statusCode)) {
          hadTemporaryError = true;
          phaseHadTransportError = true;
          continue;
        }

        final reason = 'overpass_status_${response.statusCode}';
        return _OverpassLoadResult(features: const [], reason: reason);
      }

      if (phaseHadTransportError) continue;
    }

    if (hadRejectedQuery) {
      return const _OverpassLoadResult(
        features: [],
        reason: 'overpass_rejected_query',
      );
    }
    if (hadTemporaryError) {
      return const _OverpassLoadResult(
        features: [],
        reason: 'overpass_temporary_error',
        temporaryError: true,
      );
    }

    _cache[cacheKey] = const [];
    return const _OverpassLoadResult(
      features: [],
      reason: 'overpass_empty_or_parse_empty',
    );
  }

  _SnappedFluvialWaypoints? _snapFluvialWaypoints({
    required List<LatLng> waypoints,
    required List<_WaterSegment> segments,
    String? originDisplayAddress,
    String? destinationDisplayAddress,
  }) {
    final finalWaypoints = <LatLng>[];
    TemporaryBoatWaterSnap? originSnap;
    TemporaryBoatWaterSnap? destinationSnap;

    for (var i = 0; i < waypoints.length; i++) {
      final raw = waypoints[i];
      final snap = _snapPointToWater(raw, segments);
      final isOrigin = i == 0;
      final isDestination = i == waypoints.length - 1;

      if (isOrigin) {
        _logOriginSnap(
          raw: raw,
          displayAddress: originDisplayAddress,
          snap: snap,
        );
      } else if (isDestination) {
        _logDestinationSnap(raw: raw, snap: snap);
      }

      if (snap == null) {
        _lastFinalFailReason = isOrigin
            ? 'origin_far_from_water'
            : isDestination
            ? 'destination_far_from_water'
            : 'stop_far_from_water';
        return null;
      }

      finalWaypoints.add(snap.snapped);
      if (isOrigin) originSnap = snap;
      if (isDestination) destinationSnap = snap;
    }

    if (originSnap == null || destinationSnap == null) {
      _lastFinalFailReason = 'snap_missing_endpoint';
      return null;
    }

    return _SnappedFluvialWaypoints(
      finalWaypoints: finalWaypoints,
      originSnap: originSnap,
      destinationSnap: destinationSnap,
    );
  }

  TemporaryBoatWaterSnap? _snapPointToWater(
    LatLng raw,
    List<_WaterSegment> segments,
  ) {
    if (segments.isEmpty) return null;

    _ProjectedSegment? best;
    for (final segment in segments) {
      final projected = _projectPointOnSegment(raw, segment.start, segment.end);
      final distanceMeters = _distance.as(LengthUnit.Meter, raw, projected);
      if (best == null || distanceMeters < best.distanceMeters) {
        best = _ProjectedSegment(
          segment: segment,
          point: projected,
          distanceMeters: distanceMeters,
        );
      }
    }

    if (best == null || best.distanceMeters > _maxSingleSnapMeters) {
      return null;
    }

    return TemporaryBoatWaterSnap(
      raw: raw,
      snapped: best.point,
      distanceMeters: best.distanceMeters,
      snappedToWater: best.distanceMeters > 2,
    );
  }

  void _logOriginSnap({
    required LatLng raw,
    required String? displayAddress,
    required TemporaryBoatWaterSnap? snap,
  }) {
    debugPrint('[BoatOrigin] mode=fluvial');
    debugPrint('[BoatOrigin] raw_gps=${_formatPoint(raw)}');
    debugPrint('[BoatOrigin] display_address=${displayAddress ?? ''}');
    debugPrint('[BoatOrigin] geocoder_used_for_coordinates=false');
    debugPrint('[BoatOrigin] snapped_to_water=${snap != null}');
    debugPrint(
      '[BoatOrigin] snap_distance_m=${snap?.distanceMeters.toStringAsFixed(1) ?? 'inf'}',
    );
    debugPrint(
      '[BoatOrigin] final_origin=${snap == null ? _formatPoint(raw) : _formatPoint(snap.snapped)}',
    );
  }

  void _logDestinationSnap({
    required LatLng raw,
    required TemporaryBoatWaterSnap? snap,
  }) {
    debugPrint('[BoatDestination] raw_selected=${_formatPoint(raw)}');
    debugPrint('[BoatDestination] snapped_to_water=${snap != null}');
    debugPrint(
      '[BoatDestination] snap_distance_m=${snap?.distanceMeters.toStringAsFixed(1) ?? 'inf'}',
    );
    debugPrint(
      '[BoatDestination] final_destination=${snap == null ? _formatPoint(raw) : _formatPoint(snap.snapped)}',
    );
  }

  String _formatPoint(LatLng point) {
    return '${point.latitude.toStringAsFixed(5)},${point.longitude.toStringAsFixed(5)}';
  }

  List<_Bounds> _corridorBounds(List<LatLng> waypoints) {
    final bounds = <_Bounds>[];
    if (waypoints.length < 2) return bounds;

    for (var i = 0; i < waypoints.length - 1; i++) {
      final start = waypoints[i];
      final end = waypoints[i + 1];
      final legDistance = _distance.as(LengthUnit.Meter, start, end);
      final parts = (legDistance / _corridorPartTargetMeters).ceil().clamp(
        2,
        8,
      );

      for (var part = 0; part < parts; part++) {
        final fromT = part / parts;
        final toT = (part + 1) / parts;
        final from = _interpolate(start, end, fromT);
        final to = _interpolate(start, end, toT);
        bounds.add(
          _Bounds.fromPoints([
            from,
            to,
          ]).expandedByMeters(_corridorPaddingMeters),
        );
      }
    }

    return _dedupeBounds(bounds);
  }

  List<_Bounds> _dedupeBounds(List<_Bounds> bounds) {
    final seen = <String>{};
    final result = <_Bounds>[];
    for (final item in bounds) {
      if (seen.add(item.cacheKey)) result.add(item);
    }
    return result;
  }

  LatLng _interpolate(LatLng start, LatLng end, double t) {
    return LatLng(
      start.latitude + (end.latitude - start.latitude) * t,
      start.longitude + (end.longitude - start.longitude) * t,
    );
  }

  String _featureCacheKey(_WaterwayFeature feature) {
    final first = feature.points.first;
    final last = feature.points.last;
    final id = feature.id ?? 'geometry';
    return [
      id,
      feature.type ?? 'unknown',
      _formatPoint(first),
      _formatPoint(last),
      feature.points.length,
    ].join('|');
  }

  Future<http.Response?> _postOverpassQuery(
    String endpoint,
    String query,
  ) async {
    try {
      return await _client
          .post(
            Uri.parse(endpoint),
            headers: _overpassHeaders,
            body: 'data=${Uri.encodeQueryComponent(query)}',
          )
          .timeout(const Duration(seconds: 13));
    } on TimeoutException {
      debugPrint('[BoatRoute] overpass_status=timeout');
      debugPrint('[BoatRoute] overpass_body_length=0');
      _lastOverpassFailReason = 'overpass_temporary_error';
      return null;
    } catch (error) {
      debugPrint('[BoatRoute] overpass_status=transport_error');
      debugPrint('[BoatRoute] overpass_body_length=0');
      debugPrint('[BoatRoute] overpass_error=$error');
      _lastOverpassFailReason = 'overpass_temporary_error';
      return null;
    }
  }

  List<_OverpassQueryPhase> _overpassQueryPhases(_Bounds bounds) {
    final bbox =
        '${bounds.south},${bounds.west},${bounds.north},${bounds.east}';
    return [
      _OverpassQueryPhase(
        name: 'A',
        query:
            '''
[out:json][timeout:12];
(
  way["waterway"~"^(river|canal)\$"]($bbox);
);
out geom;
''',
      ),
      _OverpassQueryPhase(
        name: 'B',
        query:
            '''
[out:json][timeout:14];
(
  way["waterway"~"^(river|canal|stream)\$"]($bbox);
  way["natural"="water"]["water"~"^(river|canal)\$"]($bbox);
  way["water"~"^(river|canal)\$"]($bbox);
);
out geom;
''',
      ),
      _OverpassQueryPhase(
        name: 'C',
        query:
            '''
[out:json][timeout:16];
(
  way["natural"="water"]["water"="river"]($bbox);
  way["water"="river"]($bbox);
  way["waterway"="riverbank"]($bbox);
);
out geom;
''',
      ),
    ];
  }

  bool _isRetriableOverpassStatus(int statusCode) {
    return statusCode == 429 ||
        statusCode == 500 ||
        statusCode == 502 ||
        statusCode == 503 ||
        statusCode == 504;
  }

  String _responsePreview(String body) {
    final normalized = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length <= 200) return normalized;
    return normalized.substring(0, 200);
  }

  List<LatLng>? _buildPaintedWaterway({
    required LatLng start,
    required LatLng end,
    required List<_WaterwayFeature> waterways,
  }) {
    final connectedRoute = _buildConnectedWaterRoute(
      start: start,
      end: end,
      waterways: waterways,
    );
    if (connectedRoute != null && connectedRoute.length > 1) {
      debugPrint('[BoatRoute] connected_route_result=ok reason=connected_path');
      debugPrint('[BoatRoute] mask_route_result=skipped reason=connected_ok');
      return _densify(connectedRoute);
    }
    debugPrint(
      '[BoatRoute] connected_route_result=fail reason=$_lastConnectedFailReason',
    );

    final maskRoute = _buildWaterMaskRoute(
      start: start,
      end: end,
      waterways: waterways,
    );
    if (maskRoute != null && maskRoute.length > 1) {
      debugPrint('[BoatRoute] mask_route_result=ok reason=water_mask_path');
      return _densify(maskRoute);
    }
    debugPrint(
      '[BoatRoute] mask_route_result=fail reason=$_lastMaskFailReason',
    );

    _CandidateRoute? best;

    for (final waterway in waterways) {
      if (waterway.points.length < 2) continue;

      final startMatch = _nearestProjection(start, waterway.points);
      final endMatch = _nearestProjection(end, waterway.points);
      if (startMatch == null || endMatch == null) continue;

      final route = _sliceWaterwayRoute(
        points: waterway.points,
        start: startMatch,
        end: endMatch,
      );
      if (route.length < 2) continue;

      final distanceScore = startMatch.distanceMeters + endMatch.distanceMeters;
      final typePenalty = switch (waterway.type) {
        'riverbank' => -9000.0,
        'water:river' => -8500.0,
        'natural:water' => -6500.0,
        'water:bay' || 'water:sea' || 'water:lagoon' => -4200.0,
        'coastline' => -3800.0,
        'river' => 0.0,
        'canal' => 1200.0,
        _ => 6500.0,
      };
      final routeLength = _measureLength(route);
      final directDistance = _distance.as(LengthUnit.Meter, start, end);
      final detourPenalty = (routeLength - directDistance).clamp(0.0, 65000.0);
      final snapPenalty = distanceScore > 18000 ? distanceScore * 1.8 : 0.0;
      final score = distanceScore + typePenalty + detourPenalty + snapPenalty;

      if (best == null || score < best.scoreMeters) {
        best = _CandidateRoute(
          route: route,
          snappedDistanceMeters: distanceScore,
          scoreMeters: score,
        );
      }
    }

    if (best == null) {
      _lastConnectedFailReason = 'single_geometry_no_candidate';
      return null;
    }
    if (best.snappedDistanceMeters > _maxCombinedSnapMeters) {
      _lastConnectedFailReason = 'single_geometry_snap_distance';
      return null;
    }

    // En modo Lancha se recorta el tramo real de agua entre las proyecciones
    // de origen/destino para no pintar un cauce completo ni una recta falsa.
    return _densify(best.route);
  }

  List<LatLng>? _buildConnectedWaterRoute({
    required LatLng start,
    required LatLng end,
    required List<_WaterwayFeature> waterways,
  }) {
    _lastConnectedFailReason = 'not_started';
    final segments = _waterSegments(waterways);
    if (segments.isEmpty) {
      _lastConnectedFailReason = 'no_segments';
      return null;
    }

    final nodes = <LatLng>[];
    final adjacency = <int, List<_GraphEdge>>{};
    final pointNodeIndex = <String, int>{};

    int nodeForPoint(LatLng point) {
      final key = _nodeKey(point);
      final existing = pointNodeIndex[key];
      if (existing != null) return existing;

      final index = nodes.length;
      nodes.add(point);
      pointNodeIndex[key] = index;
      return index;
    }

    void addEdge(int from, int to, double weight) {
      adjacency
          .putIfAbsent(from, () => <_GraphEdge>[])
          .add(_GraphEdge(to: to, weight: weight));
      adjacency
          .putIfAbsent(to, () => <_GraphEdge>[])
          .add(_GraphEdge(to: from, weight: weight));
    }

    for (final segment in segments) {
      final from = nodeForPoint(segment.start);
      final to = nodeForPoint(segment.end);
      final weight = segment.lengthMeters * _typeCost(segment.type);
      addEdge(from, to, weight);
    }

    _connectCloseWaterSegments(segments, nodeForPoint, addEdge);

    final startMatches = _nearestSegmentProjections(start, segments, limit: 10);
    final endMatches = _nearestSegmentProjections(end, segments, limit: 10);
    if (startMatches.isEmpty || endMatches.isEmpty) {
      _lastConnectedFailReason = 'snap_distance';
      return null;
    }

    final startNode = nodes.length;
    nodes.add(start);
    final endNode = nodes.length;
    nodes.add(end);

    for (final match in startMatches) {
      _connectProjectionToGraph(match, startNode, nodeForPoint, addEdge);
    }
    for (final match in endMatches) {
      _connectProjectionToGraph(match, endNode, nodeForPoint, addEdge);
    }

    final edgeCount =
        adjacency.values.fold<int>(0, (total, edges) => total + edges.length) ~/
        2;
    debugPrint('[BoatRoute] graph_nodes=${nodes.length}');
    debugPrint('[BoatRoute] graph_edges=$edgeCount');

    final pathIndexes = _shortestPath(
      start: startNode,
      end: endNode,
      adjacency: adjacency,
      nodeCount: nodes.length,
    );
    if (pathIndexes == null || pathIndexes.length < 2) {
      _lastConnectedFailReason = 'no_path';
      return null;
    }

    final route = pathIndexes.map((index) => nodes[index]).toList();
    final snapDistance =
        startMatches.first.distanceMeters + endMatches.first.distanceMeters;
    final routeLength = _measureLength(route);
    final directDistance = _distance.as(LengthUnit.Meter, start, end);

    if (snapDistance > _maxCombinedSnapMeters) {
      _lastConnectedFailReason = 'snap_distance';
      return null;
    }
    if (routeLength < directDistance * 0.65) {
      _lastConnectedFailReason = 'route_too_short';
      return null;
    }
    if (routeLength > directDistance * 4.8) {
      _lastConnectedFailReason = 'route_too_long';
      return null;
    }

    return _trimRouteAnchors(route, start, end);
  }

  List<LatLng>? _buildWaterMaskRoute({
    required LatLng start,
    required LatLng end,
    required List<_WaterwayFeature> waterways,
  }) {
    _lastMaskFailReason = 'not_started';
    final waterAreas = _waterAreas(waterways);
    if (waterAreas.isEmpty) {
      _lastMaskFailReason = 'no_water_polygons';
      return null;
    }

    final routeBounds = _Bounds.fromPoints([start, end]).expandedByMeters(9000);
    final projector = _PlanarProjector(routeBounds.center);
    final startPoint = projector.toPoint(start);
    final endPoint = projector.toPoint(end);
    final minPoint = projector.toPoint(
      LatLng(routeBounds.south, routeBounds.west),
    );
    final maxPoint = projector.toPoint(
      LatLng(routeBounds.north, routeBounds.east),
    );

    var cellMeters = 55.0;
    var width = ((maxPoint.x - minPoint.x).abs() / cellMeters).ceil() + 1;
    var height = ((maxPoint.y - minPoint.y).abs() / cellMeters).ceil() + 1;
    if (width * height > 180000) {
      cellMeters = 85;
      width = ((maxPoint.x - minPoint.x).abs() / cellMeters).ceil() + 1;
      height = ((maxPoint.y - minPoint.y).abs() / cellMeters).ceil() + 1;
    }

    if (width < 2 || height < 2 || width * height > 220000) {
      _lastMaskFailReason = 'grid_too_large';
      return null;
    }

    final originX = math.min(minPoint.x, maxPoint.x);
    final originY = math.min(minPoint.y, maxPoint.y);
    final mask = List<bool>.filled(width * height, false);

    for (var row = 0; row < height; row++) {
      for (var col = 0; col < width; col++) {
        final point = _GridPoint(
          x: originX + (col + 0.5) * cellMeters,
          y: originY + (row + 0.5) * cellMeters,
        );
        mask[row * width + col] = _isWaterCell(point, waterAreas, projector);
      }
    }

    _burnWaterwayCorridors(
      mask: mask,
      width: width,
      height: height,
      originX: originX,
      originY: originY,
      cellMeters: cellMeters,
      projector: projector,
      waterways: waterways,
    );

    final startCell = _nearestWaterCell(
      target: startPoint,
      mask: mask,
      width: width,
      height: height,
      originX: originX,
      originY: originY,
      cellMeters: cellMeters,
    );
    final endCell = _nearestWaterCell(
      target: endPoint,
      mask: mask,
      width: width,
      height: height,
      originX: originX,
      originY: originY,
      cellMeters: cellMeters,
    );
    if (startCell == null || endCell == null) {
      _lastMaskFailReason = 'snap_distance';
      return null;
    }

    final path = _aStarWaterMask(
      start: startCell,
      end: endCell,
      mask: mask,
      width: width,
      height: height,
      cellMeters: cellMeters,
    );
    if (path == null || path.length < 2) {
      _lastMaskFailReason = 'no_path';
      return null;
    }

    final route = [
      ...path.map(
        (cell) => projector.toLatLng(
          _GridPoint(
            x: originX + (cell.col + 0.5) * cellMeters,
            y: originY + (cell.row + 0.5) * cellMeters,
          ),
        ),
      ),
    ];
    final routeLength = _measureLength(route);
    final directDistance = _distance.as(LengthUnit.Meter, start, end);
    if (routeLength < directDistance * 0.65) {
      _lastMaskFailReason = 'route_too_short';
      return null;
    }
    if (routeLength > directDistance * 4.8) {
      _lastMaskFailReason = 'route_too_long';
      return null;
    }
    return route;
  }

  List<_WaterArea> _waterAreas(List<_WaterwayFeature> waterways) {
    return waterways
        .where(
          (feature) =>
              feature.points.length >= 4 &&
              _isClosed(feature.points) &&
              _isSurfaceWater(feature.type),
        )
        .map(
          (feature) => _WaterArea(
            points: feature.points,
            type: feature.type,
            bounds: _Bounds.fromPoints(feature.points),
          ),
        )
        .toList();
  }

  bool _isSurfaceWater(String? type) {
    return type == 'riverbank' ||
        type == 'natural:water' ||
        type == 'water:river' ||
        type == 'water:bay' ||
        type == 'water:sea' ||
        type == 'water:lagoon' ||
        type == 'water:lake' ||
        type == 'water:reservoir';
  }

  bool _isWaterCell(
    _GridPoint point,
    List<_WaterArea> waterAreas,
    _PlanarProjector projector,
  ) {
    final latLng = projector.toLatLng(point);
    for (final area in waterAreas) {
      if (!area.bounds.contains(latLng)) continue;
      if (_pointInPolygon(point, area.projectedPoints(projector))) return true;
    }
    return false;
  }

  bool _pointInPolygon(_GridPoint point, List<_GridPoint> polygon) {
    var inside = false;
    for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final pi = polygon[i];
      final pj = polygon[j];
      final intersects =
          ((pi.y > point.y) != (pj.y > point.y)) &&
          (point.x <
              (pj.x - pi.x) * (point.y - pi.y) / (pj.y - pi.y + 0.000001) +
                  pi.x);
      if (intersects) inside = !inside;
    }
    return inside;
  }

  void _burnWaterwayCorridors({
    required List<bool> mask,
    required int width,
    required int height,
    required double originX,
    required double originY,
    required double cellMeters,
    required _PlanarProjector projector,
    required List<_WaterwayFeature> waterways,
  }) {
    for (final waterway in waterways) {
      if (waterway.points.length < 2) continue;
      final radiusMeters = _isSurfaceWater(waterway.type) ? 180.0 : 95.0;
      for (var i = 0; i < waterway.points.length - 1; i++) {
        final start = projector.toPoint(waterway.points[i]);
        final end = projector.toPoint(waterway.points[i + 1]);
        final minCol =
            ((math.min(start.x, end.x) - radiusMeters - originX) / cellMeters)
                .floor()
                .clamp(0, width - 1);
        final maxCol =
            ((math.max(start.x, end.x) + radiusMeters - originX) / cellMeters)
                .ceil()
                .clamp(0, width - 1);
        final minRow =
            ((math.min(start.y, end.y) - radiusMeters - originY) / cellMeters)
                .floor()
                .clamp(0, height - 1);
        final maxRow =
            ((math.max(start.y, end.y) + radiusMeters - originY) / cellMeters)
                .ceil()
                .clamp(0, height - 1);

        for (var row = minRow; row <= maxRow; row++) {
          for (var col = minCol; col <= maxCol; col++) {
            final cell = _GridPoint(
              x: originX + (col + 0.5) * cellMeters,
              y: originY + (row + 0.5) * cellMeters,
            );
            if (_distancePointToSegment(cell, start, end) <= radiusMeters) {
              mask[row * width + col] = true;
            }
          }
        }
      }
    }
  }

  _GridCell? _nearestWaterCell({
    required _GridPoint target,
    required List<bool> mask,
    required int width,
    required int height,
    required double originX,
    required double originY,
    required double cellMeters,
  }) {
    _GridCell? best;
    var bestDistance = double.infinity;

    for (var row = 0; row < height; row++) {
      for (var col = 0; col < width; col++) {
        if (!mask[row * width + col]) continue;
        final cellPoint = _GridPoint(
          x: originX + (col + 0.5) * cellMeters,
          y: originY + (row + 0.5) * cellMeters,
        );
        final distance = _planarDistance(target, cellPoint);
        if (distance < bestDistance) {
          bestDistance = distance;
          best = _GridCell(row: row, col: col);
        }
      }
    }

    return bestDistance <= _maxSingleSnapMeters ? best : null;
  }

  List<_GridCell>? _aStarWaterMask({
    required _GridCell start,
    required _GridCell end,
    required List<bool> mask,
    required int width,
    required int height,
    required double cellMeters,
  }) {
    final total = width * height;
    final startIndex = start.row * width + start.col;
    final endIndex = end.row * width + end.col;
    final open = <int>{startIndex};
    final gScore = List<double>.filled(total, double.infinity);
    final fScore = List<double>.filled(total, double.infinity);
    final previous = List<int?>.filled(total, null);
    gScore[startIndex] = 0;
    fScore[startIndex] = _gridHeuristic(start, end, cellMeters);

    while (open.isNotEmpty) {
      final current = open.reduce((a, b) => fScore[a] <= fScore[b] ? a : b);
      if (current == endIndex) {
        return _reconstructGridPath(previous, current, width);
      }
      open.remove(current);

      final row = current ~/ width;
      final col = current % width;
      for (var dRow = -1; dRow <= 1; dRow++) {
        for (var dCol = -1; dCol <= 1; dCol++) {
          if (dRow == 0 && dCol == 0) continue;
          final nextRow = row + dRow;
          final nextCol = col + dCol;
          if (nextRow < 0 ||
              nextCol < 0 ||
              nextRow >= height ||
              nextCol >= width) {
            continue;
          }

          final nextIndex = nextRow * width + nextCol;
          if (!mask[nextIndex]) continue;

          final stepCost =
              (dRow != 0 && dCol != 0 ? 1.414 : 1.0) *
              cellMeters *
              _shorelineCost(nextRow, nextCol, mask, width, height);
          final candidate = gScore[current] + stepCost;
          if (candidate >= gScore[nextIndex]) continue;

          previous[nextIndex] = current;
          gScore[nextIndex] = candidate;
          fScore[nextIndex] =
              candidate +
              _gridHeuristic(
                _GridCell(row: nextRow, col: nextCol),
                end,
                cellMeters,
              );
          open.add(nextIndex);
        }
      }
    }

    return null;
  }

  List<_GridCell> _reconstructGridPath(
    List<int?> previous,
    int current,
    int width,
  ) {
    final path = <_GridCell>[];
    int? cursor = current;
    while (cursor != null) {
      path.add(_GridCell(row: cursor ~/ width, col: cursor % width));
      cursor = previous[cursor];
    }
    return path.reversed.toList();
  }

  double _shorelineCost(
    int row,
    int col,
    List<bool> mask,
    int width,
    int height,
  ) {
    var landNeighbors = 0;
    for (var dRow = -1; dRow <= 1; dRow++) {
      for (var dCol = -1; dCol <= 1; dCol++) {
        final nextRow = row + dRow;
        final nextCol = col + dCol;
        if (nextRow < 0 ||
            nextCol < 0 ||
            nextRow >= height ||
            nextCol >= width ||
            !mask[nextRow * width + nextCol]) {
          landNeighbors++;
        }
      }
    }
    return 1 + landNeighbors * 0.18;
  }

  double _gridHeuristic(_GridCell start, _GridCell end, double cellMeters) {
    final dRow = (start.row - end.row).abs();
    final dCol = (start.col - end.col).abs();
    return math.sqrt(dRow * dRow + dCol * dCol) * cellMeters;
  }

  double _distancePointToSegment(
    _GridPoint point,
    _GridPoint start,
    _GridPoint end,
  ) {
    final dx = end.x - start.x;
    final dy = end.y - start.y;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) return _planarDistance(point, start);

    final t =
        (((point.x - start.x) * dx) + ((point.y - start.y) * dy)) /
        lengthSquared;
    final clampedT = t.clamp(0.0, 1.0);
    return _planarDistance(
      point,
      _GridPoint(x: start.x + dx * clampedT, y: start.y + dy * clampedT),
    );
  }

  double _planarDistance(_GridPoint first, _GridPoint second) {
    final dx = first.x - second.x;
    final dy = first.y - second.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  List<_WaterSegment> _waterSegments(List<_WaterwayFeature> waterways) {
    final segments = <_WaterSegment>[];

    for (final waterway in waterways) {
      for (var i = 0; i < waterway.points.length - 1; i++) {
        final start = waterway.points[i];
        final end = waterway.points[i + 1];
        final lengthMeters = _distance.as(LengthUnit.Meter, start, end);
        if (lengthMeters < 8 || lengthMeters > 9000) continue;

        segments.add(
          _WaterSegment(
            start: start,
            end: end,
            type: waterway.type,
            lengthMeters: lengthMeters,
          ),
        );
      }
    }

    return segments;
  }

  void _connectCloseWaterSegments(
    List<_WaterSegment> segments,
    int Function(LatLng point) nodeForPoint,
    void Function(int from, int to, double weight) addEdge,
  ) {
    final buckets = <String, List<LatLng>>{};
    for (final segment in segments) {
      for (final point in [segment.start, segment.end]) {
        buckets.putIfAbsent(_bucketKey(point), () => <LatLng>[]).add(point);
      }
    }

    for (final segment in segments) {
      for (final point in [segment.start, segment.end]) {
        for (final nearby in _nearbyBucketPoints(point, buckets)) {
          _connectIfClose(point, nearby, nodeForPoint, addEdge);
        }
      }
    }
  }

  void _connectIfClose(
    LatLng first,
    LatLng second,
    int Function(LatLng point) nodeForPoint,
    void Function(int from, int to, double weight) addEdge,
  ) {
    final distanceMeters = _distance.as(LengthUnit.Meter, first, second);
    if (distanceMeters > _maxSegmentJoinMeters) return;

    // Permite unir fragmentos OSM del mismo rio sin saltar cuerpos de agua.
    addEdge(nodeForPoint(first), nodeForPoint(second), distanceMeters * 8);
  }

  Iterable<LatLng> _nearbyBucketPoints(
    LatLng point,
    Map<String, List<LatLng>> buckets,
  ) sync* {
    final latBucket = (point.latitude / 0.003).floor();
    final lngBucket = (point.longitude / 0.003).floor();

    for (var lat = latBucket - 1; lat <= latBucket + 1; lat++) {
      for (var lng = lngBucket - 1; lng <= lngBucket + 1; lng++) {
        yield* buckets['$lat,$lng'] ?? const <LatLng>[];
      }
    }
  }

  String _bucketKey(LatLng point) =>
      '${(point.latitude / 0.003).floor()},${(point.longitude / 0.003).floor()}';

  List<_ProjectedSegment> _nearestSegmentProjections(
    LatLng target,
    List<_WaterSegment> segments, {
    required int limit,
  }) {
    final matches =
        segments
            .map((segment) {
              final projected = _projectPointOnSegment(
                target,
                segment.start,
                segment.end,
              );
              return _ProjectedSegment(
                segment: segment,
                point: projected,
                distanceMeters: _distance.as(
                  LengthUnit.Meter,
                  target,
                  projected,
                ),
              );
            })
            .where((match) => match.distanceMeters <= _maxSingleSnapMeters)
            .toList()
          ..sort((a, b) => a.distanceMeters.compareTo(b.distanceMeters));

    return matches.take(limit).toList();
  }

  double _nearestSegmentDistance(LatLng target, List<_WaterSegment> segments) {
    if (segments.isEmpty) return double.infinity;

    var best = double.infinity;
    for (final segment in segments) {
      final projected = _projectPointOnSegment(
        target,
        segment.start,
        segment.end,
      );
      final distance = _distance.as(LengthUnit.Meter, target, projected);
      if (distance < best) best = distance;
    }
    return best;
  }

  List<LatLng> _trimRouteAnchors(List<LatLng> route, LatLng start, LatLng end) {
    if (route.length <= 2) return route;

    final trimmed = List<LatLng>.from(route);
    if (_distance.as(LengthUnit.Meter, trimmed.first, start) < 5) {
      trimmed.removeAt(0);
    }
    if (trimmed.length > 1 &&
        _distance.as(LengthUnit.Meter, trimmed.last, end) < 5) {
      trimmed.removeLast();
    }

    return trimmed.length > 1 ? trimmed : route;
  }

  void _connectProjectionToGraph(
    _ProjectedSegment match,
    int anchorNode,
    int Function(LatLng point) nodeForPoint,
    void Function(int from, int to, double weight) addEdge,
  ) {
    final projectedNode = nodeForPoint(match.point);
    final snapWeight = match.distanceMeters * 12;
    addEdge(anchorNode, projectedNode, snapWeight);
    addEdge(
      projectedNode,
      nodeForPoint(match.segment.start),
      _distance.as(LengthUnit.Meter, match.point, match.segment.start),
    );
    addEdge(
      projectedNode,
      nodeForPoint(match.segment.end),
      _distance.as(LengthUnit.Meter, match.point, match.segment.end),
    );
  }

  List<int>? _shortestPath({
    required int start,
    required int end,
    required Map<int, List<_GraphEdge>> adjacency,
    required int nodeCount,
  }) {
    final distances = List<double>.filled(nodeCount, double.infinity);
    final previous = List<int?>.filled(nodeCount, null);
    final visited = List<bool>.filled(nodeCount, false);
    distances[start] = 0;

    for (var step = 0; step < nodeCount; step++) {
      var current = -1;
      var bestDistance = double.infinity;
      for (var i = 0; i < nodeCount; i++) {
        if (!visited[i] && distances[i] < bestDistance) {
          bestDistance = distances[i];
          current = i;
        }
      }

      if (current == -1) break;
      if (current == end) break;
      visited[current] = true;

      for (final edge in adjacency[current] ?? const <_GraphEdge>[]) {
        final candidate = distances[current] + edge.weight;
        if (candidate < distances[edge.to]) {
          distances[edge.to] = candidate;
          previous[edge.to] = current;
        }
      }
    }

    if (!distances[end].isFinite) return null;

    final path = <int>[];
    int? current = end;
    while (current != null) {
      path.add(current);
      if (current == start) break;
      current = previous[current];
    }

    return path.reversed.toList();
  }

  String _nodeKey(LatLng point) =>
      '${point.latitude.toStringAsFixed(5)},${point.longitude.toStringAsFixed(5)}';

  double _typeCost(String? type) {
    return switch (type) {
      'riverbank' => 0.45,
      'water:river' => 0.5,
      'natural:water' => 0.65,
      'river' => 0.9,
      'canal' => 1.15,
      _ => 1.7,
    };
  }

  List<LatLng> _sliceWaterwayRoute({
    required List<LatLng> points,
    required _ProjectedPoint start,
    required _ProjectedPoint end,
  }) {
    final forward = _sliceForward(points, start, end);
    if (!_isClosed(points)) return forward;

    final backward = _sliceForward(points, end, start).reversed.toList();
    return _measureLength(forward) <= _measureLength(backward)
        ? forward
        : backward;
  }

  List<LatLng> _sliceForward(
    List<LatLng> points,
    _ProjectedPoint start,
    _ProjectedPoint end,
  ) {
    if (start.segmentIndex == end.segmentIndex) {
      return [start.point, end.point];
    }

    if (start.segmentIndex < end.segmentIndex) {
      return [
        start.point,
        ...points.sublist(start.segmentIndex + 1, end.segmentIndex + 1),
        end.point,
      ];
    }

    if (!_isClosed(points)) {
      return _sliceForward(points, end, start).reversed.toList();
    }

    return [
      start.point,
      ...points.sublist(start.segmentIndex + 1),
      ...points.sublist(0, end.segmentIndex + 1),
      end.point,
    ];
  }

  bool _isClosed(List<LatLng> points) {
    if (points.length < 4) return false;
    return _distance.as(LengthUnit.Meter, points.first, points.last) < 30;
  }

  List<LatLng> _densify(List<LatLng> points) {
    if (points.length < 2) return points;

    final densified = <LatLng>[points.first];
    for (var i = 0; i < points.length - 1; i++) {
      final start = points[i];
      final end = points[i + 1];
      final distanceMeters = _distance.as(LengthUnit.Meter, start, end);
      final steps = (distanceMeters / 180).ceil().clamp(1, 18);

      for (var step = 1; step <= steps; step++) {
        final t = step / steps;
        densified.add(
          LatLng(
            start.latitude + (end.latitude - start.latitude) * t,
            start.longitude + (end.longitude - start.longitude) * t,
          ),
        );
      }
    }

    return densified;
  }

  _ProjectedPoint? _nearestProjection(LatLng target, List<LatLng> points) {
    if (points.length < 2) return null;

    var bestSegmentIndex = 0;
    var bestPoint = points.first;
    var bestDistance = double.infinity;

    for (var i = 0; i < points.length - 1; i++) {
      final projected = _projectPointOnSegment(
        target,
        points[i],
        points[i + 1],
      );
      final distance = _distance.as(LengthUnit.Meter, target, projected);
      if (distance < bestDistance) {
        bestDistance = distance;
        bestSegmentIndex = i;
        bestPoint = projected;
      }
    }

    return _ProjectedPoint(
      segmentIndex: bestSegmentIndex,
      point: bestPoint,
      distanceMeters: bestDistance,
    );
  }

  LatLng _projectPointOnSegment(LatLng target, LatLng start, LatLng end) {
    final centerLat = ((start.latitude + end.latitude) / 2) * math.pi / 180;
    final metersPerLat = 111320.0;
    final metersPerLng = metersPerLat * math.cos(centerLat);

    final ax = start.longitude * metersPerLng;
    final ay = start.latitude * metersPerLat;
    final bx = end.longitude * metersPerLng;
    final by = end.latitude * metersPerLat;
    final px = target.longitude * metersPerLng;
    final py = target.latitude * metersPerLat;

    final dx = bx - ax;
    final dy = by - ay;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) return start;

    final t = (((px - ax) * dx) + ((py - ay) * dy)) / lengthSquared;
    final clampedT = t.clamp(0.0, 1.0);

    return LatLng(
      start.latitude + (end.latitude - start.latitude) * clampedT,
      start.longitude + (end.longitude - start.longitude) * clampedT,
    );
  }

  List<_WaterwayFeature> _parseWaterways(String body) {
    final json = _tryJsonDecode(body);
    final elements = json?['elements'];
    if (elements is! List) return const [];

    return elements
        .whereType<Map>()
        .expand((element) {
          final tags = element['tags'];
          final elementId = element['id']?.toString();
          return _extractGeometries(element).map((geometry) {
            final points = geometry
                .whereType<Map>()
                .map(_parsePoint)
                .whereType<LatLng>()
                .toList();
            if (points.length < 2) return null;

            return _WaterwayFeature(
              id: elementId,
              points: points,
              type: _featureType(tags),
              lengthMeters: _measureLength(points),
            );
          });
        })
        .whereType<_WaterwayFeature>()
        .where((feature) => feature.lengthMeters > 300)
        .toList();
  }

  List<List<dynamic>> _extractGeometries(Map element) {
    final geometry = element['geometry'];
    if (geometry is List) return [geometry];

    final members = element['members'];
    if (members is! List) return const [];

    return members
        .whereType<Map>()
        .map((member) => member['geometry'])
        .whereType<List>()
        .toList();
  }

  LatLng? _parsePoint(Map point) {
    final lat = (point['lat'] as num?)?.toDouble();
    final lon = (point['lon'] as num?)?.toDouble();
    if (lat == null || lon == null) return null;
    return LatLng(lat, lon);
  }

  String? _featureType(dynamic tags) {
    if (tags is! Map) return null;

    final waterway = tags['waterway']?.toString();
    if (waterway == 'riverbank') return 'riverbank';
    if (waterway != null) return waterway;

    final water = tags['water']?.toString();
    if (water != null) return 'water:$water';

    final natural = tags['natural']?.toString();
    if (natural == 'coastline') return 'coastline';
    if (natural == 'water') return 'natural:water';

    return null;
  }

  double _measureLength(List<LatLng> points) {
    var total = 0.0;
    for (var i = 0; i < points.length - 1; i++) {
      total += _distance.as(LengthUnit.Meter, points[i], points[i + 1]);
    }
    return total;
  }

  Map<String, dynamic>? _tryJsonDecode(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }
}

class _Bounds {
  const _Bounds({
    required this.south,
    required this.west,
    required this.north,
    required this.east,
  });

  final double south;
  final double west;
  final double north;
  final double east;

  LatLng get center => LatLng((south + north) / 2, (west + east) / 2);

  String get cacheKey =>
      '${south.toStringAsFixed(3)},${west.toStringAsFixed(3)},${north.toStringAsFixed(3)},${east.toStringAsFixed(3)}';

  bool contains(LatLng point) {
    return point.latitude >= south &&
        point.latitude <= north &&
        point.longitude >= west &&
        point.longitude <= east;
  }

  static _Bounds fromPoints(List<LatLng> points) {
    var south = double.infinity;
    var west = double.infinity;
    var north = double.negativeInfinity;
    var east = double.negativeInfinity;

    for (final point in points) {
      south = math.min(south, point.latitude);
      west = math.min(west, point.longitude);
      north = math.max(north, point.latitude);
      east = math.max(east, point.longitude);
    }

    return _Bounds(south: south, west: west, north: north, east: east);
  }

  _Bounds expandedByMeters(double meters) {
    const metersPerDegreeLat = 111320.0;
    final centerLat = ((south + north) / 2).abs();
    final latPadding = meters / metersPerDegreeLat;
    final lngPadding =
        meters / (metersPerDegreeLat * math.cos(centerLat * math.pi / 180));

    return _Bounds(
      south: (south - latPadding).clamp(-90.0, 90.0),
      west: (west - lngPadding).clamp(-180.0, 180.0),
      north: (north + latPadding).clamp(-90.0, 90.0),
      east: (east + lngPadding).clamp(-180.0, 180.0),
    );
  }
}

class TemporaryBoatRiverRouteResult {
  const TemporaryBoatRiverRouteResult({
    required this.route,
    required this.finalWaypoints,
    required this.originSnap,
    required this.destinationSnap,
  });

  final List<LatLng> route;
  final List<LatLng> finalWaypoints;
  final TemporaryBoatWaterSnap originSnap;
  final TemporaryBoatWaterSnap destinationSnap;
}

class TemporaryBoatWaterSnap {
  const TemporaryBoatWaterSnap({
    required this.raw,
    required this.snapped,
    required this.distanceMeters,
    required this.snappedToWater,
  });

  final LatLng raw;
  final LatLng snapped;
  final double distanceMeters;
  final bool snappedToWater;
}

class _SnappedFluvialWaypoints {
  const _SnappedFluvialWaypoints({
    required this.finalWaypoints,
    required this.originSnap,
    required this.destinationSnap,
  });

  final List<LatLng> finalWaypoints;
  final TemporaryBoatWaterSnap originSnap;
  final TemporaryBoatWaterSnap destinationSnap;
}

class _CandidateRoute {
  const _CandidateRoute({
    required this.route,
    required this.snappedDistanceMeters,
    required this.scoreMeters,
  });

  final List<LatLng> route;
  final double snappedDistanceMeters;
  final double scoreMeters;
}

class _OverpassQueryPhase {
  const _OverpassQueryPhase({required this.name, required this.query});

  final String name;
  final String query;
}

class _OverpassLoadResult {
  const _OverpassLoadResult({
    required this.features,
    required this.reason,
    this.temporaryError = false,
  });

  final List<_WaterwayFeature> features;
  final String reason;
  final bool temporaryError;

  String get status {
    if (features.isNotEmpty) return temporaryError ? 'ok_partial' : 'ok';
    if (temporaryError) return 'temporary_error';
    return reason == 'overpass_empty_or_parse_empty' ? 'empty' : reason;
  }
}

class _WaterwayFeature {
  const _WaterwayFeature({
    required this.id,
    required this.points,
    required this.type,
    required this.lengthMeters,
  });

  final String? id;
  final List<LatLng> points;
  final String? type;
  final double lengthMeters;
}

class _WaterArea {
  _WaterArea({required this.points, required this.type, required this.bounds});

  final List<LatLng> points;
  final String? type;
  final _Bounds bounds;
  final Map<String, List<_GridPoint>> _projectedCache = {};

  List<_GridPoint> projectedPoints(_PlanarProjector projector) {
    return _projectedCache.putIfAbsent(
      projector.cacheKey,
      () => points.map(projector.toPoint).toList(),
    );
  }
}

class _WaterSegment {
  const _WaterSegment({
    required this.start,
    required this.end,
    required this.type,
    required this.lengthMeters,
  });

  final LatLng start;
  final LatLng end;
  final String? type;
  final double lengthMeters;
}

class _ProjectedPoint {
  const _ProjectedPoint({
    required this.segmentIndex,
    required this.point,
    required this.distanceMeters,
  });

  final int segmentIndex;
  final LatLng point;
  final double distanceMeters;
}

class _ProjectedSegment {
  const _ProjectedSegment({
    required this.segment,
    required this.point,
    required this.distanceMeters,
  });

  final _WaterSegment segment;
  final LatLng point;
  final double distanceMeters;
}

class _GraphEdge {
  const _GraphEdge({required this.to, required this.weight});

  final int to;
  final double weight;
}

class _GridPoint {
  const _GridPoint({required this.x, required this.y});

  final double x;
  final double y;
}

class _GridCell {
  const _GridCell({required this.row, required this.col});

  final int row;
  final int col;
}

class _PlanarProjector {
  _PlanarProjector(this.center)
    : metersPerLng = 111320.0 * math.cos(center.latitude.abs() * math.pi / 180);

  final LatLng center;
  final double metersPerLng;
  static const metersPerLat = 111320.0;

  String get cacheKey =>
      '${center.latitude.toStringAsFixed(4)},${center.longitude.toStringAsFixed(4)}';

  _GridPoint toPoint(LatLng point) {
    return _GridPoint(
      x: (point.longitude - center.longitude) * metersPerLng,
      y: (point.latitude - center.latitude) * metersPerLat,
    );
  }

  LatLng toLatLng(_GridPoint point) {
    return LatLng(
      center.latitude + point.y / metersPerLat,
      center.longitude + point.x / metersPerLng,
    );
  }
}
