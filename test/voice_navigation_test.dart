import 'package:dharti_operator/screens/rental/rental_home_screen.dart';
import 'package:dharti_operator/services/farmer_speech_service.dart';
import 'package:dharti_operator/services/farmer_voice_router.dart';
import 'package:dharti_operator/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSpeechService implements FarmerSpeechService {
  SpeechAvailability availability = const SpeechAvailability(available: true);
  String? nextText;
  SpeechErrorKind? nextError;
  bool cancelled = false;

  @override
  Future<SpeechAvailability> initialize({
    required void Function(SpeechErrorKind error) onError,
  }) async {
    if (nextError != null) {
      onError(nextError!);
      return SpeechAvailability(available: false, error: nextError);
    }
    return availability;
  }

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String text, bool isFinal) onResult,
  }) async {
    if (nextText != null) {
      onResult(nextText!, true);
    }
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {
    cancelled = true;
  }
}

void main() {
  group('FarmerVoiceRouter', () {
    test('English, Hindi, and mixed tractor commands open filtered list', () {
      for (final phrase in [
        'I want to rent a tractor',
        'मुझे ट्रैक्टर किराये पर चाहिए',
        'मुझे tractor किराये पर चाहिए',
      ]) {
        final r = FarmerVoiceRouter.resolve(phrase);
        expect(r.intent, VoiceIntentType.openCategoryList, reason: phrase);
        expect(r.categoryId, 'tractors');
        expect(r.matches.length, 2);
      }
    });

    test('Specific model opens EquipmentDetailsScreen directly', () {
      final r = FarmerVoiceRouter.resolve('Mahindra tractor chahiye');
      expect(r.intent, VoiceIntentType.openEquipmentDetails);
      expect(r.equipment!.name, contains('Mahindra'));
    });

    test('Seed drill and harvester open single matching equipment', () {
      final sd = FarmerVoiceRouter.resolve('मुझे सीड ड्रिल चाहिए');
      expect(sd.intent, VoiceIntentType.openEquipmentDetails);
      expect(sd.equipment!.serviceCode, 'SEED_DRILL');

      final hrv = FarmerVoiceRouter.resolve('हार्वेस्टर दिखाओ');
      expect(hrv.intent, VoiceIntentType.openEquipmentDetails);
      expect(hrv.equipment!.serviceCode, 'HARVESTER');
    });

    test('My Bookings opens bookings tab', () {
      final r = FarmerVoiceRouter.resolve('मेरी बुकिंग दिखाओ');
      expect(r.intent, VoiceIntentType.openMyBookings);
    });

    test('Water pump and bills return unsupported clearly', () {
      expect(
        FarmerVoiceRouter.resolve('मुझे पानी का पंप चाहिए').intent,
        VoiceIntentType.unsupported,
      );
      expect(
        FarmerVoiceRouter.resolve('मेरा बिल दिखाओ').intent,
        VoiceIntentType.unsupported,
      );
    });

    test('Generic machine asks clarification and empty returns noMatch', () {
      expect(
        FarmerVoiceRouter.resolve('मशीन चाहिए').intent,
        VoiceIntentType.needsClarification,
      );
      expect(
        FarmerVoiceRouter.resolve('').intent,
        VoiceIntentType.noMatch,
      );
    });
  });

  group('VoiceCommandSheet widget flows', () {
    Widget wrap(FarmerSpeechService speech, {bool isHindi = false}) =>
        MaterialApp(
          theme: AppTheme.light(),
          home: RentalHomeScreen(
            isHindi: isHindi,
            onToggleLanguage: () {},
            speechService: speech,
          ),
        );

    testWidgets('Mixed Hindi tractor command opens tractor-filtered Explore', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final speech = _FakeSpeechService()
        ..nextText = 'मुझे tractor किराये पर चाहिए';
      await tester.pumpWidget(wrap(speech, isHindi: true));
      await tester.pumpAndSettle();

      await tester.tap(find.text('बोलें'));
      await tester.pumpAndSettle();

      // Tractor filter opens Explore with both tractors and hides other categories.
      expect(find.textContaining('Mahindra Arjun'), findsWidgets);
      expect(find.textContaining('John Deere'), findsWidgets);
      expect(find.textContaining('Kartar 4000'), findsNothing);
    });

    testWidgets('मेरी बुकिंग दिखाओ switches to My Bookings tab', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final speech = _FakeSpeechService()..nextText = 'मेरी बुकिंग दिखाओ';
      await tester.pumpWidget(wrap(speech, isHindi: true));
      await tester.pumpAndSettle();

      await tester.tap(find.text('बोलें'));
      await tester.pumpAndSettle();

      // Confirm navigation switched to the My Bookings tab (`_navIndex = 2`).
      expect(find.text('मेरी बुकिंग'), findsWidgets);
    });

    testWidgets('Denied mic permission offers retry and browse fallback', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final speech = _FakeSpeechService()
        ..availability = const SpeechAvailability(
          available: false,
          error: SpeechErrorKind.permissionDenied,
        );
      await tester.pumpWidget(wrap(speech));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Voice'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Microphone permission was denied'),
        findsOneWidget,
      );
      expect(find.text('Try Again'), findsOneWidget);
      expect(find.text('Browse Equipment'), findsOneWidget);
    });
  });
}
