import '../../services/chat_service.dart';

/// Une el historial, el sondeo y las respuestas de envío por ID de servidor.
List<ChatMessage> mergeChatMessages({
  required Iterable<ChatMessage> existing,
  required Iterable<ChatMessage> incoming,
  required int solicitudId,
}) {
  final byId = <int, ChatMessage>{};
  for (final message in existing.followedBy(incoming)) {
    if (message.solicitudId == solicitudId) {
      byId.putIfAbsent(message.id, () => message);
    }
  }

  return byId.values.toList()..sort((a, b) {
    final dateOrder = a.fechaCreacion.compareTo(b.fechaCreacion);
    return dateOrder != 0 ? dateOrder : a.id.compareTo(b.id);
  });
}
