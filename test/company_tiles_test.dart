import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:viax/src/features/company/presentation/providers/company_provider.dart';
import 'package:viax/src/features/company/presentation/screens/company_notifications_screen.dart';
import 'package:viax/src/features/company/presentation/screens/tabs/company_profile_tab.dart';

class _CompanyFixture extends CompanyProvider {
  _CompanyFixture() : super(empresaId: 1);

  @override
  Future<void> loadSettings() async {}
}

void main() {
  final cases = <String, Widget>{
    'profile': const Scaffold(body: CompanyProfileTab(user: {})),
    'notifications': const CompanyNotificationsScreen(),
  };

  for (final entry in cases.entries) {
    testWidgets('${entry.key} paints its list tiles on Material', (tester) async {
      await tester.pumpWidget(
        ChangeNotifierProvider<CompanyProvider>(
          create: (_) => _CompanyFixture(),
          child: MaterialApp(home: entry.value),
        ),
      );
      await tester.pump();
      expect(find.byType(ListTile), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
