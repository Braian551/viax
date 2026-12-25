import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Lee una sola vez la versión y compilación incluidas en la aplicación.
class AppVersionBuilder extends StatelessWidget {
  static final Future<String> _version = _readVersion();

  final Widget Function(BuildContext context, String version) builder;

  const AppVersionBuilder({super.key, required this.builder});

  static Future<String> _readVersion() async {
    final info = await PackageInfo.fromPlatform();
    final version = info.version.trim();
    final build = info.buildNumber.trim();
    if (version.isEmpty) return 'No disponible';
    return build.isEmpty ? version : '$version+$build';
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _version,
      builder: (context, snapshot) => builder(
        context,
        snapshot.data ?? (snapshot.hasError ? 'No disponible' : '…'),
      ),
    );
  }
}

/// Presenta la misma versión en los perfiles y menús de todos los roles.
class AppVersionText extends StatelessWidget {
  final String prefix;
  final TextStyle? style;

  const AppVersionText({super.key, this.prefix = '', this.style});

  @override
  Widget build(BuildContext context) {
    return AppVersionBuilder(
      builder: (context, version) => Text('$prefix$version', style: style),
    );
  }
}
