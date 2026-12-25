import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/features/conductor/presentation/widgets/active_trip/navigation_mode_sheet.dart';
import 'package:viax/src/features/conductor/services/driver_navigation_mode.dart';

void main() {
  testWidgets('muestra el modo actual y devuelve la selección', (tester) async {
    DriverNavigationMode? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<DriverNavigationMode>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const NavigationModeSheet(
                    selected: DriverNavigationMode.navigation,
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Recomendado'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    await tester.tap(find.text('Super 3D'));
    await tester.pumpAndSettle();
    expect(result, DriverNavigationMode.super3D);
  });

  testWidgets('permite desplazarse con pantalla estrecha y texto ampliado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 480),
            textScaler: TextScaler.linear(1.5),
          ),
          child: const Scaffold(
            body: NavigationModeSheet(selected: DriverNavigationMode.twoD),
          ),
        ),
      ),
    );
    await tester.ensureVisible(find.text('Super 3D'));
    expect(find.text('Super 3D'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
