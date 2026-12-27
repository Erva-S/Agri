import 'package:dharti_operator/data/rental_mock_data.dart';
import 'package:dharti_operator/l10n/app_strings.dart';
import 'package:dharti_operator/main.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:dharti_operator/screens/rental/book_equipment_screen.dart';
import 'package:dharti_operator/screens/rental/booking_status_screen.dart';
import 'package:dharti_operator/screens/rental/equipment_details_screen.dart';
import 'package:dharti_operator/screens/rental/rental_home_screen.dart';
import 'package:dharti_operator/services/biometric_auth_service.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:dharti_operator/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoopBioPlatform implements BiometricPlatform {
  @override
  Future<bool> canCheckBiometrics() async => true;

  @override
  Future<List<BiometricType>> getEnrolledBiometrics() async => const [];

  @override
  Future<BiometricStatus> promptBiometric({
    required String reason,
    required bool isHindi,
  }) async => BiometricStatus.cancelled;
}

class _MemoryStore implements CredentialStore {
  final Map<String, String> _m = {};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
  @override
  Future<void> delete(String key) async => _m.remove(key);
}

Widget _wrapScreen(
  Widget child, {
  Locale locale = const Locale('en'),
  double textScale = 1.0,
}) {
  return MaterialApp(
    theme: AppTheme.light(),
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('hi')],
    localizationsDelegates: const [
      AppStrings.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, w) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: w ?? const SizedBox.shrink(),
    ),
    home: child,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  for (final size in [const Size(320, 640), const Size(390, 844)]) {
    for (final isHindi in [false, true]) {
      final label =
          '${size.width.toInt()}x${size.height.toInt()} ${isHindi ? "HI" : "EN"}';
      testWidgets('Farmer screens render without overflow ($label, 1.3x text)', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        // Home + Explore tabs
        await tester.pumpWidget(
          _wrapScreen(
            RentalHomeScreen(isHindi: isHindi, onToggleLanguage: () {}),
            locale: Locale(isHindi ? 'hi' : 'en'),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text(isHindi ? 'खोजें' : 'Explore'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Equipment Details
        await tester.pumpWidget(
          _wrapScreen(
            EquipmentDetailsScreen(
              equipment: RentalMockData.equipmentList.first,
              isHindi: isHindi,
            ),
            locale: Locale(isHindi ? 'hi' : 'en'),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Book Equipment
        await tester.pumpWidget(
          _wrapScreen(
            BookEquipmentScreen(
              equipment: RentalMockData.equipmentList.first,
              isHindi: isHindi,
            ),
            locale: Locale(isHindi ? 'hi' : 'en'),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Booking Status
        await tester.pumpWidget(
          _wrapScreen(
            BookingStatusScreen(
              booking: RentalMockData.activeSampleBooking,
              isHindi: isHindi,
            ),
            locale: Locale(isHindi ? 'hi' : 'en'),
            textScale: 1.3,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Start and Farmer Sign In render cleanly on narrow 320x640 HI', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      DhartiApp(
        repository: SeededOperatorRepository(),
        draftStore: DraftStore(),
        initialLocale: const Locale('hi'),
        biometricService: BiometricAuthService(
          platform: _NoopBioPlatform(),
          store: _MemoryStore(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('किसान'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
