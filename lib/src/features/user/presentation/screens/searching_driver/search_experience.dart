import 'package:flutter/foundation.dart';

/// Resumen agregado de la búsqueda confirmado por el servidor.
@immutable
class SearchExperience {
  final bool authorizationRequired;
  final int version;
  final int round;
  final String phase;
  final int? candidateCount;
  final int offersSent;
  final int offersViewed;
  final int viewersCount;
  final int activeViewers;
  final double? radiusKm;
  final double? maxRadiusKm;
  final int startedAt;
  final int expiresAt;

  const SearchExperience({
    this.authorizationRequired = false,
    required this.version,
    required this.round,
    required this.phase,
    required this.candidateCount,
    required this.offersSent,
    required this.offersViewed,
    this.viewersCount = 0,
    this.activeViewers = 0,
    required this.radiusKm,
    required this.maxRadiusKm,
    required this.startedAt,
    required this.expiresAt,
  });

  static SearchExperience? fromJson(dynamic value) {
    if (value is! Map) return null;
    int? integer(dynamic n) => n is num ? n.toInt() : int.tryParse('$n');
    double? decimal(dynamic n) =>
        n is num ? n.toDouble() : double.tryParse('$n');
    final version = integer(value['version']);
    final start = integer(value['started_at']);
    final end = integer(value['expires_at']);
    if (version == null || start == null || end == null) return null;
    return SearchExperience(
      authorizationRequired: value['authorization_required'] == true,
      version: version,
      round: integer(value['round']) ?? 0,
      phase: value['phase']?.toString() ?? 'searching',
      candidateCount: integer(value['candidate_count']),
      offersSent: integer(value['offers_sent']) ?? 0,
      offersViewed: integer(value['offers_viewed']) ?? 0,
      viewersCount: integer(value['viewers_count']) ?? 0,
      activeViewers: integer(value['active_viewers']) ?? 0,
      radiusKm: decimal(value['radius_km']),
      maxRadiusKm: decimal(value['max_radius_km']),
      startedAt: start,
      expiresAt: end,
    );
  }

  String get fingerprint =>
      '$version|$phase|$candidateCount|$offersSent|$offersViewed|$viewersCount|$activeViewers|$radiusKm';
}
