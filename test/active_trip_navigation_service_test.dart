import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/global/services/active_trip_navigation_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = ActiveTripNavigationService();
  const trip = ActiveTripData(
    solicitudId: 1,
    userId: 2,
    userRole: 'cliente',
    origenLat: 0,
    origenLng: 0,
    direccionOrigen: 'Origen',
    destinoLat: 1,
    destinoLng: 1,
    direccionDestino: 'Destino',
  );

  test('el cierre de la pantalla anterior no muestra el botón en el viaje', () {
    final accepted = Object();
    final active = Object();

    service.enterTripScreen(accepted);
    service.registerActiveTrip(trip);
    service.enterTripScreen(active);
    service.registerActiveTrip(trip);

    service.leaveTripScreen(accepted);
    expect(service.isOnTripScreen, isTrue);
    expect(service.shouldShowFloatingFab, isFalse);

    service.leaveTripScreen(active);
    expect(service.shouldShowFloatingFab, isTrue);

    service.clearActiveTrip();
    expect(service.shouldShowFloatingFab, isFalse);
  });

  test('liberar una pantalla dos veces no afecta a otra pantalla', () {
    final previous = Object();
    final current = Object();

    service.enterTripScreen(previous);
    service.enterTripScreen(current);
    service.registerActiveTrip(trip);
    service.leaveTripScreen(previous);
    service.leaveTripScreen(previous);
    expect(service.shouldShowFloatingFab, isFalse);

    service.leaveTripScreen(current);
    service.clearActiveTrip();
  });
}
