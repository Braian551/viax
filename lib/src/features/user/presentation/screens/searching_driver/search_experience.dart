import 'package:flutter/foundation.dart';

/// Resumen agregado de la búsqueda confirmado por el servidor.
@immutable
class SearchExperience {
  final String? matchingDriverPhoto;
  final bool authorizationRequired;
  final int version;
  final int round;
  final String phase;
  final int? candidateCount;
  final int offersSent;
  final int offersViewed;
  final int viewersCount;
  final int activeViewers;
  final int activeOffers;
  final int rejectedOffers;
  final int expiredOffers;
  final String? lastOutcome;
  final int? lastOutcomeAt;
  final int? estimatedAssignmentAt;
  final String? estimationConfidence;
  final int priorityLevel;
  final int? nextEscalationAt;
  final int serverClockOffset;
  final double? radiusKm;
  final double? maxRadiusKm;
  final int startedAt;
  final int expiresAt;

  const SearchExperience({
    this.matchingDriverPhoto,
    this.authorizationRequired = false,
    required this.version,
    required this.round,
    required this.phase,
    required this.candidateCount,
    required this.offersSent,
    required this.offersViewed,
    this.viewersCount = 0,
    this.activeViewers = 0,
    this.activeOffers = 0,
    this.rejectedOffers = 0,
    this.expiredOffers = 0,
    this.lastOutcome,
    this.lastOutcomeAt,
    this.estimatedAssignmentAt,
    this.estimationConfidence,
    this.priorityLevel = 0,
    this.nextEscalationAt,
    this.serverClockOffset = 0,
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
    final serverTime = integer(value['server_time']);
    return SearchExperience(
      matchingDriverPhoto: value['matching_driver_photo'] is String &&
              (value['matching_driver_photo'] as String).trim().isNotEmpty
          ? (value['matching_driver_photo'] as String).trim()
          : null,
      authorizationRequired: value['authorization_required'] == true,
      version: version,
      round: integer(value['round']) ?? 0,
      phase: value['phase']?.toString() ?? 'searching',
      candidateCount: integer(value['candidate_count']),
      offersSent: integer(value['offers_sent']) ?? 0,
      offersViewed: integer(value['offers_viewed']) ?? 0,
      viewersCount: integer(value['viewers_count']) ?? 0,
      activeViewers: integer(value['active_viewers']) ?? 0,
      activeOffers: integer(value['active_offers_count']) ?? 0,
      rejectedOffers: integer(value['rejected_offers_count']) ?? 0,
      expiredOffers: integer(value['expired_offers_count']) ?? 0,
      lastOutcome: value['last_outcome']?.toString(),
      lastOutcomeAt: integer(value['last_outcome_at']),
      estimatedAssignmentAt: integer(value['estimated_assignment_at']),
      estimationConfidence: value['estimation_confidence']?.toString(),
      priorityLevel: integer(value['priority_level']) ?? 0,
      nextEscalationAt: integer(value['next_escalation_at']),
      serverClockOffset: serverTime == null
          ? 0
          : serverTime - DateTime.now().millisecondsSinceEpoch ~/ 1000,
      radiusKm: decimal(value['radius_km']),
      maxRadiusKm: decimal(value['max_radius_km']),
      startedAt: start,
      expiresAt: end,
    );
  }

  int get serverNow =>
      DateTime.now().millisecondsSinceEpoch ~/ 1000 + serverClockOffset;

  String get fingerprint =>
      '$version|$phase|$candidateCount|$offersSent|$offersViewed|$viewersCount|$activeViewers|'
      '$activeOffers|$rejectedOffers|$expiredOffers|$lastOutcomeAt|$estimatedAssignmentAt|'
      '$estimationConfidence|$priorityLevel|$nextEscalationAt|$authorizationRequired|$radiusKm|$matchingDriverPhoto';
}
