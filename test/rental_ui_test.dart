import 'package:dharti_operator/main.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'Dharti Rental 4-screen flow: Home -> Equipment Details -> Book -> Status',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        DhartiRentalApp(
          repository: SeededOperatorRepository(),
          draftStore: DraftStore(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Home screen
      expect(find.text('Dharti Rental'), findsOneWidget);
      expect(find.text('Browse Categories'), findsOneWidget);
      expect(find.text('Popular Near You'), findsOneWidget);
      expect(find.text('Mahindra Arjun 555 DI (50 HP)'), findsOneWidget);

      // Tap first equipment card
      await tester.tap(find.text('Mahindra Arjun 555 DI (50 HP)').first);
      await tester.pumpAndSettle();

      // 2. Equipment Details
      expect(find.text('Equipment Details'), findsOneWidget);
      expect(find.text('Verified Machinery • Top Rated'), findsOneWidget);
      expect(find.text('Minimum 4 hours booking'), findsOneWidget);
      expect(find.text('Rent Now · किराए पर लें'), findsOneWidget);

      await tester.tap(find.text('Rent Now · किराए पर लें'));
      await tester.pumpAndSettle();

      // 3. Book Equipment
      expect(find.text('Book Equipment'), findsOneWidget);
      expect(find.text('Confirm & Schedule Booking'), findsOneWidget);
      expect(find.text('₹11,000'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), 'Ramgarh');
      await tester.enterText(find.byType(TextFormField).at(1), 'East Plot');
      await tester.enterText(find.byType(TextFormField).at(2), '4.5');
      await tester.enterText(find.byType(TextFormField).at(3), 'Wheat');

      await tester.ensureVisible(find.text('Confirm & Schedule Booking'));
      await tester.tap(find.text('Confirm & Schedule Booking'));
      await tester.pumpAndSettle();

      // 4. Booking Status
      expect(find.textContaining('Booking Status'), findsOneWidget);
      expect(find.text('En Route to Your Farm'), findsOneWidget);
      expect(find.text('Booking Confirmed (9:00 AM)'), findsOneWidget);
      expect(find.text('Call Operator'), findsNWidgets(2));
    },
  );
}
