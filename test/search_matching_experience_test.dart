import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/features/user/presentation/screens/searching_driver/search_experience.dart';
import 'package:viax/src/features/user/presentation/screens/searching_driver/matching_status.dart';
import 'package:viax/src/features/user/presentation/screens/searching_driver/searching_driver_state.dart';
import 'package:viax/src/features/user/presentation/screens/searching_driver/widgets/matching_activity_indicator.dart';
import 'package:viax/src/features/user/presentation/screens/searching_driver/widgets/matching_sheet_header.dart';

void main() {
  test('No inventa una búsqueda si falta el resumen del servidor', () {
    expect(SearchExperience.fromJson(null), isNull);
    expect(SearchExperience.fromJson({'phase': 'searching'}), isNull);
  });

  test('Distingue candidatos, ofertas enviadas y aperturas', () {
    final experience = SearchExperience.fromJson({
      'version': 5,
      'round': 2,
      'phase': 'offers_viewed',
      'candidate_count': 3,
      'offers_sent': 2,
      'offers_viewed': 1,
      'viewers_count': 1,
      'active_viewers': 1,
      'radius_km': 10,
      'max_radius_km': 10,
      'started_at': 100,
      'expires_at': 280,
    })!;
    expect(experience.candidateCount, 3);
    expect(experience.offersSent, 2);
    expect(experience.offersViewed, 1);
    expect(experience.viewersCount, 1);
    expect(experience.activeViewers, 1);
    expect(experience.round, 2);
    expect(experience.radiusKm, 10);
  });

  testWidgets('El radar no representa candidatos hasta recibirlos', (
    tester,
  ) async {
    Widget view(int? count) => MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Scaffold(body: MatchingActivityIndicator(candidates: count)),
      ),
    );
    await tester.pumpWidget(view(null));
    expect(find.byIcon(Icons.person_rounded), findsNothing);
    await tester.pumpWidget(view(4));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.person_rounded), findsNWidgets(3));
    expect(find.text('+1'), findsOneWidget);
  });

  testWidgets('La búsqueda muestra el estado sin un aviso de prioridad', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final state = SearchingDriverState.initial().copyWith(
      experience: SearchExperience.fromJson({
        'version': 1,
        'phase': 'limited_availability',
        'started_at': now - 10,
        'expires_at': now + 180,
        'server_time': now,
        'next_escalation_at': now + 5,
        'estimated_assignment_at': now + 30,
        'estimation_confidence': 'medium',
      }),
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MatchingSheetHeader(
          state: state,
          trailing: const SizedBox.shrink(),
          onExpand: null,
        ),
      ),
    ));
    expect(find.text('Seguimos buscando para ti'), findsOneWidget);
    expect(find.text('Consultando más conductores'), findsOneWidget);
    expect(find.textContaining('prioridad'), findsNothing);
    expect(find.textContaining('Asignación estimada'), findsNothing);
  });

  test('El estado distingue estimación, revisión y autorización', () {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    Map<String, dynamic> data = {
      'version': 1,
      'started_at': now - 10,
      'expires_at': now + 180,
      'server_time': now,
      'estimated_assignment_at': now + 35,
      'estimation_confidence': 'medium',
    };
    MatchingStatus status(Map<String, dynamic> values) =>
        MatchingStatus.fromState(
          SearchingDriverState.initial().copyWith(
            experience: SearchExperience.fromJson(values),
          ),
        );
    expect(status(data).estimateAt, now + 35);
    expect(status({...data, 'estimation_confidence': null}).estimateAt, isNull);
    final reviewing = status({
      ...data,
      'active_viewers': 1,
      'viewers_count': 2,
    });
    expect(reviewing.stage, 2);
    expect(reviewing.viewers, 2);
    expect(reviewing.estimateAt, isNull);
    final authorization = status({...data, 'authorization_required': true});
    expect(authorization.critical, isTrue);
    expect(authorization.estimateAt, isNull);
    expect(status({...data, 'phase': 'expanding_search'}).message.title,
        'Ampliando la zona de búsqueda');
  });
}
