import 'package:flutter/material.dart';
import 'package:viax/src/global/announcements/announcement_models.dart';
import 'package:viax/src/global/services/admin/admin_service.dart';

class RemoteAnnouncementService {
  RemoteAnnouncementService._();

  static const String _configKey = 'app_remote_announcements';
  static const Duration _cacheTtl = Duration(minutes: 3);

  static DateTime? _lastFetchAt;
  static List<AppAnnouncement>? _cachedAnnouncements;

  static Future<List<AppAnnouncement>> enabledFor(
    AppAnnouncementViewer viewer,
  ) async {
    final items = await _loadAll();
    final filtered = items
        .where((announcement) => announcement.audience.matches(viewer))
        .toList(growable: false);

    filtered.sort((left, right) => right.priority.compareTo(left.priority));
    return filtered;
  }

  static Future<List<AppAnnouncement>> _loadAll() async {
    final now = DateTime.now();
    if (_cachedAnnouncements != null &&
        _lastFetchAt != null &&
        now.difference(_lastFetchAt!) < _cacheTtl) {
      return _cachedAnnouncements!;
    }

    try {
      final response = await AdminService.getAppConfig(publicOnly: true);
      if (response['success'] != true) {
        return _cachedAnnouncements ?? const [];
      }

      final data = response['data'];
      if (data is! Map<String, dynamic>) {
        return _cachedAnnouncements ?? const [];
      }

      final config = data['config'];
      if (config is! Map<String, dynamic>) {
        return _cachedAnnouncements ?? const [];
      }

      final items = _extractItems(config[_configKey])
          .map(_buildAnnouncement)
          .whereType<AppAnnouncement>()
          .toList(growable: false);

      _cachedAnnouncements = items;
      _lastFetchAt = now;
      return items;
    } catch (error) {
      debugPrint('RemoteAnnouncementService error: $error');
      return _cachedAnnouncements ?? const [];
    }
  }

  static List<Map<String, dynamic>> _extractItems(dynamic rawValue) {
    if (rawValue is List) {
      return rawValue
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
    }

    if (rawValue is Map) {
      final payload = Map<String, dynamic>.from(rawValue);
      final announcements = payload['announcements'];
      if (announcements is List) {
        return announcements
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList(growable: false);
      }
    }

    return const [];
  }

  static AppAnnouncement? _buildAnnouncement(Map<String, dynamic> raw) {
    final id = _stringValue(raw['id']);
    final title = _stringValue(raw['title']);
    final message = _stringValue(raw['message']);

    if (id.isEmpty || title.isEmpty || message.isEmpty) {
      return null;
    }

    final type = _parseType(_stringValue(raw['type']));
    final presentation = _parsePresentation(_stringValue(raw['presentation']));
    final versionToken = _stringValue(raw['versionToken']).isNotEmpty
        ? _stringValue(raw['versionToken'])
        : id;
    final displayMode = _stringValue(raw['displayMode']);
    final remindAfterHours = _intValue(raw['remindAfterHours']);
    final roles = _parseRoles(raw['audienceRoles']);
    final companyIds = _parseCompanyIds(raw['companyIds']);
    final icon = _resolveIcon(_stringValue(raw['icon']), type);
    final bulletPoints = _stringList(raw['bulletPoints']);

    return AppAnnouncement(
      id: id,
      enabled: _boolValue(raw['enabled'], defaultValue: true),
      priority: _intValue(raw['priority'], defaultValue: 100),
      type: type,
      presentation: presentation,
      dismissible: presentation == AppAnnouncementPresentation.blockingSplash
          ? false
          : _boolValue(raw['dismissible'], defaultValue: true),
      badge: _nullableStringValue(raw['badge']),
      primaryButtonLabel: _nullableStringValue(raw['primaryButtonLabel']),
      audience: AppAnnouncementAudience(
        roles: roles,
        companyIds: companyIds,
      ),
      displayRule: _buildDisplayRule(
        mode: displayMode,
        versionToken: versionToken,
        remindAfterHours: remindAfterHours,
      ),
      pages: [
        AppAnnouncementPage(
          title: title,
          message: message,
          icon: icon,
          bulletPoints: bulletPoints,
        ),
      ],
    );
  }

  static AppAnnouncementType _parseType(String rawType) {
    switch (rawType.trim().toLowerCase()) {
      case 'maintenance':
      case 'mantenimiento':
        return AppAnnouncementType.maintenance;
      case 'promotion':
      case 'promocion':
        return AppAnnouncementType.promotion;
      case 'update':
      case 'actualizacion':
        return AppAnnouncementType.update;
      case 'notice':
      case 'aviso':
      default:
        return AppAnnouncementType.notice;
    }
  }

  static AppAnnouncementPresentation _parsePresentation(String rawPresentation) {
    switch (rawPresentation.trim().toLowerCase()) {
      case 'blockingsplash':
      case 'blocking':
      case 'bloqueante':
        return AppAnnouncementPresentation.blockingSplash;
      case 'onboarding':
        return AppAnnouncementPresentation.onboarding;
      case 'modal':
      default:
        return AppAnnouncementPresentation.modal;
    }
  }

  static Set<AppAnnouncementRole> _parseRoles(dynamic rawRoles) {
    if (rawRoles is! List || rawRoles.isEmpty) {
      return const {AppAnnouncementRole.all};
    }

    final roles = rawRoles
        .map((item) => AppAnnouncementViewer.normalizeRole('$item'))
        .toSet();

    return roles.isEmpty ? const {AppAnnouncementRole.all} : roles;
  }

  static Set<int> _parseCompanyIds(dynamic rawCompanyIds) {
    if (rawCompanyIds is! List) {
      return const {};
    }

    return rawCompanyIds
        .map((item) => int.tryParse('$item') ?? 0)
        .where((item) => item > 0)
        .toSet();
  }

  static AppAnnouncementDisplayRule _buildDisplayRule({
    required String mode,
    required String versionToken,
    required int remindAfterHours,
  }) {
    switch (mode.trim().toLowerCase()) {
      case 'perversion':
        return AppAnnouncementDisplayRule.perVersion(
          versionToken: versionToken,
        );
      case 'cooldown':
        return AppAnnouncementDisplayRule.cooldown(
          versionToken: versionToken,
          remindAfter: Duration(hours: remindAfterHours > 0 ? remindAfterHours : 24),
        );
      case 'once':
      default:
        return AppAnnouncementDisplayRule.once(versionToken: versionToken);
    }
  }

  static IconData _resolveIcon(String rawIcon, AppAnnouncementType type) {
    switch (rawIcon.trim().toLowerCase()) {
      case 'alert':
        return Icons.warning_amber_rounded;
      case 'maintenance':
        return Icons.settings_suggest_rounded;
      case 'promo':
      case 'promotion':
        return Icons.local_offer_outlined;
      case 'update':
        return Icons.system_update_alt_rounded;
      case 'info':
        return Icons.info_outline_rounded;
      default:
        return switch (type) {
          AppAnnouncementType.maintenance => Icons.settings_suggest_rounded,
          AppAnnouncementType.promotion => Icons.local_offer_outlined,
          AppAnnouncementType.update => Icons.system_update_alt_rounded,
          AppAnnouncementType.notice => Icons.campaign_outlined,
        };
    }
  }

  static String _stringValue(dynamic value) {
    return '$value'.trim() == 'null' ? '' : '$value'.trim();
  }

  static String? _nullableStringValue(dynamic value) {
    final normalized = _stringValue(value);
    return normalized.isEmpty ? null : normalized;
  }

  static bool _boolValue(dynamic value, {required bool defaultValue}) {
    if (value is bool) {
      return value;
    }

    if (value is num) {
      return value != 0;
    }

    final normalized = '$value'.trim().toLowerCase();
    if (normalized.isEmpty || normalized == 'null') {
      return defaultValue;
    }

    return ['1', 'true', 'yes', 'si', 'on', 't'].contains(normalized);
  }

  static int _intValue(dynamic value, {int defaultValue = 0}) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse('$value') ?? defaultValue;
  }

  static List<String> _stringList(dynamic value) {
    if (value is! List) {
      return const [];
    }

    return value
        .map((item) => '$item'.trim())
        .where((item) => item.isNotEmpty && item != 'null')
        .toList(growable: false);
  }
}