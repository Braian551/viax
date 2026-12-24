import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/features/auth/presentation/widgets/account_link_sheet.dart';

void main() {
  test('nombres de métodos disponibles', () {
    expect(accessMethodName('email'), 'Correo y contraseña');
    expect(accessMethodName('google'), 'Google');
    expect(accessMethodName('apple'), 'Apple');
  });

  testWidgets('la vinculación ofrece los métodos existentes', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showAccountVerification(
                context,
                challenge: 'fixture',
                methods: const {'email': true, 'google': true, 'apple': true},
                authenticated: false,
                provider: 'apple',
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Vincula tu cuenta'), findsOneWidget);
    expect(find.text('Correo y contraseña'), findsOneWidget);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('Apple'), findsOneWidget);
    expect(find.text('Verificar y vincular'), findsOneWidget);
  });
}
