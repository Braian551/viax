import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/global/services/chat_service.dart';
import 'package:viax/src/global/widgets/chat/chat_message_merge.dart';

ChatMessage _message(int id, {int solicitudId = 1, String text = 'Ya bajo'}) {
  return ChatMessage(
    id: id,
    solicitudId: solicitudId,
    remitenteId: 2,
    destinatarioId: 3,
    tipoRemitente: 'cliente',
    mensaje: text,
    tipoMensaje: 'texto',
    leido: false,
    fechaCreacion: DateTime(2026, 1, 1),
  );
}

void main() {
  test('une la respuesta de envío y el sondeo en cualquier orden', () {
    for (final first in [true, false]) {
      final sent = _message(10);
      final polled = _message(10);
      final merged = mergeChatMessages(
        existing: [first ? sent : polled],
        incoming: [first ? polled : sent],
        solicitudId: 1,
      );
      expect(merged.map((message) => message.id), [10]);
    }
  });

  test(
    'conserva mensajes distintos con el mismo texto y excluye otros viajes',
    () {
      final merged = mergeChatMessages(
        existing: [_message(12)],
        incoming: [_message(10), _message(11, solicitudId: 2), _message(12)],
        solicitudId: 1,
      );
      expect(merged.map((message) => message.id), [10, 12]);
    },
  );

  test('conserva actualizaciones recibidas mientras carga el historial', () {
    final merged = mergeChatMessages(
      existing: [_message(12)],
      incoming: [_message(10), _message(12)],
      solicitudId: 1,
    );
    expect(merged.map((message) => message.id), [10, 12]);
  });

  test('actualiza la lectura sin duplicar ni revertir el mensaje', () {
    final sent = _message(10);
    final readAt = DateTime(2026, 1, 2);
    final merged = mergeChatMessages(
      existing: [sent],
      incoming: [sent.withReadReceipt(readAt), sent],
      solicitudId: 1,
    );
    expect(merged, hasLength(1));
    expect(merged.single.leido, isTrue);
    expect(merged.single.leidoEn, readAt);
  });

  test('aplica solo las confirmaciones recibidas', () {
    final messages = [_message(10), _message(11)];
    final updated = applyChatReadReceipts(messages, {10: DateTime(2026, 1, 2)});
    expect(updated.first.leido, isTrue);
    expect(updated.last.leido, isFalse);
    expect(updated.first.mensaje, messages.first.mensaje);
  });
}
