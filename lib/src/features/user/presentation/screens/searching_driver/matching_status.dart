import 'searching_driver_state.dart';
import 'widgets/dynamic_status_header.dart';

/// Traduce señales del servidor a mensajes. Cada mensaje corresponde a un hecho.
class MatchingStatus {
  final FlowHeaderMessage message;
  final String? banner;
  final int? estimateAt;
  final int stage;
  final int viewers;
  final bool critical;

  const MatchingStatus({
    required this.message,
    this.banner,
    this.estimateAt,
    this.stage = 0,
    this.viewers = 0,
    this.critical = false,
  });

  factory MatchingStatus.fromState(SearchingDriverState state) {
    final e = state.experience;
    final now = e?.serverNow ?? 0;
    final viewers = e?.viewersCount ?? 0;
    final stage = e?.phase == 'confirming_assignment'
        ? 3
        : (e?.activeViewers ?? 0) > 0
        ? 2
        : (e?.activeOffers ?? 0) > 0
        ? 1
        : 0;
    FlowHeaderMessage message;
    String? banner;
    bool critical = false;

    if (state.noDriverTerminal) {
      message = const FlowHeaderMessage(
        title: 'No encontramos conductores disponibles',
        subtitle: 'La búsqueda ha finalizado',
      );
      critical = true;
    } else if (state.isReconnecting) {
      message = const FlowHeaderMessage(
        title: 'Reconectando',
        subtitle: 'Consultando el estado de tu solicitud',
      );
      critical = true;
    } else if (state.flowState == SearchFlowState.driverFound) {
      message = const FlowHeaderMessage(
        title: '¡Encontramos tu conductor!',
        subtitle: 'Tu viaje ha sido asignado',
      );
      critical = true;
    } else if (e?.authorizationRequired == true) {
      message = const FlowHeaderMessage(
        title: 'La búsqueda necesita tu autorización',
        subtitle: 'Abre los detalles para continuar buscando',
      );
      critical = true;
    } else if (stage == 3) {
      message = const FlowHeaderMessage(
        title: 'Un conductor aceptó tu solicitud',
        subtitle: 'Confirmando la asignación',
      );
      critical = true;
    } else if (stage == 2) {
      message = const FlowHeaderMessage(
        title: 'Un conductor está revisando tu viaje',
        subtitle: 'Esperando una respuesta',
      );
    } else if (stage == 1) {
      message = const FlowHeaderMessage(
        title: 'Compartiendo tu solicitud',
        subtitle: 'Esperando una respuesta',
      );
    } else if (e?.lastOutcomeAt != null &&
        now - e!.lastOutcomeAt! >= 0 &&
        now - e.lastOutcomeAt! < 8) {
      message = const FlowHeaderMessage(
        title: 'Seguimos buscando para ti',
        subtitle: 'Consultando otros conductores',
      );
    } else if (e?.phase == 'expanding_search') {
      message = const FlowHeaderMessage(
        title: 'Ampliando la zona de búsqueda',
        subtitle: 'Consultando más conductores disponibles',
      );
    } else if (viewers > 0) {
      message = FlowHeaderMessage(
        title: viewers == 1
            ? 'Un conductor ha visto tu solicitud'
            : '$viewers conductores han visto tu solicitud',
        subtitle: 'Seguimos buscando para ti',
      );
    } else if (e?.phase == 'limited_availability') {
      message = const FlowHeaderMessage(
        title: 'Seguimos buscando para ti',
        subtitle: 'Consultando más conductores',
      );
    } else {
      message = const FlowHeaderMessage(
        title: 'Buscando tu conductor…',
        subtitle: 'Consultando disponibilidad cerca de ti',
      );
    }

    if (!critical && e != null) {
      final escalation = e.nextEscalationAt;
      if (escalation != null && escalation > now) {
        banner =
            'Si sigues en la cola, tu solicitud tendrá prioridad en ${escalation - now} s.';
      } else if (e.priorityLevel > 0) {
        banner = 'Tu solicitud recibió prioridad en la cola.';
      } else if (e.phase == 'expanding_search') {
        banner = 'Estamos ampliando las opciones de asignación.';
      } else if (now - e.startedAt >= 60 && stage == 0) {
        banner = 'Está tomando un poco más de tiempo. Seguimos buscando.';
      }
    }

    final estimate = e?.estimatedAssignmentAt;
    return MatchingStatus(
      message: message,
      banner: banner,
      estimateAt:
          !critical &&
              stage == 0 &&
              estimate != null &&
              estimate > now &&
              (e?.estimationConfidence == 'medium' ||
                  e?.estimationConfidence == 'high')
          ? estimate
          : null,
      stage: stage,
      viewers: viewers,
      critical: critical,
    );
  }
}
