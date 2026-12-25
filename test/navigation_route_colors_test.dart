import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/theme/navigation_route_colors.dart';

void main() {
  double contrast(int foreground, int background) {
    final first = Color(foreground).computeLuminance();
    final second = Color(background).computeLuminance();
    return first > second
        ? (first + 0.05) / (second + 0.05)
        : (second + 0.05) / (first + 0.05);
  }

  test('la ruta contrasta con fondos representativos de ambos temas', () {
    expect(
      contrast(NavigationRouteColors.fillFor(false), 0xFFF2F2F2),
      greaterThan(3),
    );
    expect(
      contrast(NavigationRouteColors.fillFor(true), 0xFF292F40),
      greaterThan(4.5),
    );
    expect(
      NavigationRouteColors.casingFor(false),
      isNot(NavigationRouteColors.casingFor(true)),
    );
  });

  test('el tráfico conserva su significado al cambiar el tema', () {
    for (final dark in [false, true]) {
      final base = NavigationRouteColors.fillFor(dark);
      expect(NavigationRouteColors.forCongestion(null, dark: dark), base);
      expect(NavigationRouteColors.forCongestion('low', dark: dark), base);
      expect({
        base,
        for (final level in ['moderate', 'heavy', 'severe'])
          NavigationRouteColors.forCongestion(level, dark: dark),
      }, hasLength(4));
    }
    for (final level in ['moderate', 'heavy', 'severe']) {
      expect(
        NavigationRouteColors.forCongestion(level, dark: true),
        isNot(NavigationRouteColors.forCongestion(level, dark: false)),
      );
    }
  });
}
