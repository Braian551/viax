import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/features/user/presentation/screens/searching_driver/search_experience.dart';
import 'package:viax/src/features/user/presentation/screens/searching_driver/widgets/matching_activity_indicator.dart';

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
}
