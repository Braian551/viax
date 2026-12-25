import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/features/conductor/presentation/widgets/earnings/earnings_breakdown.dart';
import 'package:viax/src/features/conductor/presentation/widgets/earnings/earnings_period_selector.dart';
import 'package:viax/src/features/conductor/services/conductor_earnings_service.dart';

void main() {
  testWidgets('el selector de ganancias permite consultar el histórico', (
    tester,
  ) async {
    EarningsPeriodType? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EarningsPeriodSelector(
            selectedPeriod: EarningsPeriodType.today,
            includeHistory: true,
            onPeriodChanged: (period) => selected = period,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Histórico'));
    expect(selected, EarningsPeriodType.history);
  });

  testWidgets('el historial permite llegar a la primera fecha', (tester) async {
    final days = List.generate(
      31,
      (index) =>
          EarningsDayModel(fecha: 'Día $index', ganancias: 100, viajes: 1),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EarningsBreakdownSection(
              total: 3100,
              dailyBreakdown: days,
              showHistory: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Día 0'), findsOneWidget);
    expect(find.text('Día 30'), findsNothing);
    await tester.ensureVisible(find.text('Ir al inicio'));
    await tester.tap(find.text('Ir al inicio'));
    await tester.pumpAndSettle();
    expect(find.text('Día 30'), findsOneWidget);
    expect(find.text('Día 0'), findsNothing);
  });
}
