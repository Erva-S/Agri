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

  testWidgets('Hindi localization renders sign-in title', (tester) async {
    await tester.pumpWidget(
      DhartiOperatorApp(
        repository: SeededOperatorRepository(),
        draftStore: DraftStore(),
        initialLocale: const Locale('hi'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ऑपरेटर लॉगिन'), findsOneWidget);
    expect(find.text('लॉगिन करें'), findsOneWidget);
  });
}
