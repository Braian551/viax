import 'package:viax/src/global/announcements/announcement_models.dart';
import 'package:viax/src/global/announcements/announcement_templates.dart';

class AppAnnouncementRegistry {
  const AppAnnouncementRegistry._();

  static final List<AppAnnouncement> all = [
    AnnouncementTemplates.update(
      id: 'actualizacion-base-app',
      enabled: false,
      priority: 90,
      versionToken: '0.1.0+12',
      title: 'Novedades de la app',
      summary:
          'Las campañas promocionales y de engagement ahora se programan desde el backend y la base de datos.',
      highlights: const [
        'Las promociones y recordatorios ya no dependen de builds para activarse.',
        'Las aperturas de campañas se cuentan cuando el usuario marca la notificación como leída.',
        'La configuración local queda reservada para mantenimientos críticos con splash bloqueante.',
      ],
      audience: const AppAnnouncementAudience(roles: {AppAnnouncementRole.all}),
    ),
    AnnouncementTemplates.maintenance(
      id: 'mantenimiento-obligatorio-demo',
      enabled: false,
      priority: 120,
      versionToken: 'mantenimiento-demo-v1',
      title: 'Mantenimiento en curso',
      summary:
          'Activa este splash solo cuando la app deba quedar bloqueada temporalmente.',
      bulletPoints: const [
        'Mientras esté activo no permitirá cerrar el aviso.',
        'Úsalo para cortes reales o mantenimientos obligatorios.',
      ],
      audience: const AppAnnouncementAudience(roles: {AppAnnouncementRole.all}),
    ),
  ];

  static List<AppAnnouncement> enabledFor(AppAnnouncementViewer viewer) {
    final items = all
        .where(
          (announcement) =>
              announcement.enabled && announcement.audience.matches(viewer),
        )
        .toList(growable: false);

    items.sort((left, right) => right.priority.compareTo(left.priority));
    return items;
  }
}
