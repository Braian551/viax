import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:viax/src/features/auth/presentation/screens/biometric_security_screen.dart';
import 'package:viax/src/global/services/biometric_preferences_service.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'la pantalla lee preferencias del almacenamiento seguro del dispositivo',
    (tester) async {
      final id = DateTime.now().microsecondsSinceEpoch;
      SharedPreferences.setMockInitialValues({
        'viax_user_id': id,
        'viax_user_email': 'integration@example.invalid',
        'viax_user_type': 'cliente',
        'viax_session_state': 'active',
      });
      final key = await BiometricPreferencesService.currentAccountKey();
      addTearDown(() => const FlutterSecureStorage().delete(key: key));
      await BiometricPreferencesService.save(
        const BiometricPreferences(enabled: false),
        accountKey: key,
      );
      await tester.pumpWidget(
        const MaterialApp(home: BiometricSecurityScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.text('Seguridad biométrica'), findsOneWidget);
      expect(find.text('Bloquear aplicación'), findsOneWidget);
      expect((await BiometricPreferencesService.load()).enabled, false);
    },
  );
}
