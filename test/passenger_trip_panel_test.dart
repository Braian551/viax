import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/features/user/presentation/widgets/user_active_trip/passenger_trip_panel.dart';

void main() {
  testWidgets('el panel cambia de nivel y conserva las acciones del viaje', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final extents = <double>[];
    var shared = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              PassengerTripPanel(
                status: 'En camino a tu destino',
                etaMinutes: 12,
                remainingKm: 4.2,
                progress: 0.4,
                destination: 'Destino',
                driver: const {
                  'nombre': 'Conductor de prueba',
                  'vehiculo': {'placa': 'ABC123', 'modelo': 'Modelo'},
                },
                traveledKm: 2.8,
                elapsedSeconds: 300,
                startTime: null,
                price: 12000,
                tripId: 1,
                onDriver: () {},
                onChat: () {},
                onSafety: () {},
                onShare: () => shared = true,
                onHelp: () {},
                onExtentChanged: extents.add,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('12 min restantes'), findsOneWidget);
    await tester.tap(find.text('Compartir'));
    expect(shared, isTrue);

    final handle = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label == 'Cambiar altura del panel',
    );
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(extents.last, greaterThan(0.8));

    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(extents.last, lessThan(0.3));

    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(extents.last, closeTo(0.42, 0.02));
  });
}
