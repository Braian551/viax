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
      final previous = byId[message.id];
      if (previous == null) {
        byId[message.id] = message;
      } else if (message.leido && !previous.leido) {
        byId[message.id] = previous.withReadReceipt(message.leidoEn);
      }
    }
  }

  return byId.values.toList()..sort((a, b) {
    final dateOrder = a.fechaCreacion.compareTo(b.fechaCreacion);
    return dateOrder != 0 ? dateOrder : a.id.compareTo(b.id);
  });
}

/// Aplica confirmaciones sin retroceder mensajes que ya fueron leídos.
List<ChatMessage> applyChatReadReceipts(
  Iterable<ChatMessage> messages,
  Map<int, DateTime?> receipts,
) {
  return messages.map((message) {
    if (message.leido || !receipts.containsKey(message.id)) return message;
    return message.withReadReceipt(receipts[message.id]);
  }).toList();
}
