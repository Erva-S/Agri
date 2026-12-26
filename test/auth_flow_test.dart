import 'dart:convert';

import 'package:dharti_operator/main.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:dharti_operator/services/biometric_auth_service.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:dharti_operator/services/farmer_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBiometricPlatform implements BiometricPlatform {
  BiometricStatus nextStatus = BiometricStatus.success;
  bool supported = true;
  List<BiometricType> enrolled = const [BiometricType.fingerprint];
  int promptCount = 0;

  @override
  Future<bool> canCheckBiometrics() async => supported;

  @override
  Future<List<BiometricType>> getEnrolledBiometrics() async => enrolled;

  @override
  Future<BiometricStatus> promptBiometric({
    required String reason,
    required bool isHindi,
  }) async {
    promptCount++;
    return nextStatus;
  }
}

class _MemoryCredentialStore implements CredentialStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('FarmerApiService validates session and rejects expired tokens', () async {
    final service = FarmerApiService(
      baseUrl: 'https://app.example',
      client: MockClient((req) async {
        expect(req.url.path, '/api/farmer/me');
        if (req.headers['x-farmer-session'] == 'valid_tok') {
          return http.Response(
            jsonEncode({
              'verified': true,
              'farmer': {
                'full_name': 'Mira Shah',
                'village': 'Anand',
                'phone': '+919876543210',
                'language': 'en-IN',
              },
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'error': 'Unauthorized'}), 401);
      }),
    );

    final ok = await service.validateSession('valid_tok');
    expect(ok.name, 'Mira Shah');
    expect(ok.verified, isTrue);

    await expectLater(
      service.validateSession('expired_tok'),
      throwsA(
        isA<FarmerApiException>().having(
          (e) => e.isUnauthorized,
          'isUnauthorized',
          isTrue,
        ),
      ),
    );
  });

  testWidgets(
    'Farmer biometric sign-in: unenrolled, enroll, sign out, cancel, expired, and sign back in',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final platform = _FakeBiometricPlatform();
      final store = _MemoryCredentialStore();
      final bio = BiometricAuthService(platform: platform, store: store);
      var tokenRevoked = false;

      final api = FarmerApiService(
        baseUrl: 'https://app.example',
        client: MockClient((req) async {
          if (req.url.path == '/api/farmer/me') {
            if (!tokenRevoked &&
                req.headers['x-farmer-session'] == 'ver_tok_123') {
              return http.Response(
                jsonEncode({
                  'verified': true,
                  'farmer': {
                    'full_name': 'Mira Shah',
                    'village': 'Anand',
                    'phone': '+919876543210',
                    'language': 'en-IN',
                  },
                }),
                200,
              );
            }
            return http.Response(jsonEncode({'error': 'Expired'}), 401);
          }
          if (req.url.path == '/api/farmer/bookings') {
            return http.Response(jsonEncode({'bookings': []}), 200);
          }
          return http.Response('{}', 404);
        }),
      );

      await tester.pumpWidget(
        DhartiApp(
          repository: SeededOperatorRepository(),
          draftStore: DraftStore(),
          farmerApiService: api,
          biometricService: bio,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Farmer'));
      await tester.pumpAndSettle();

      // AI Call and Manual Sign In must NOT exist on mobile.
      expect(find.text('AI Call Sign In'), findsNothing);
      expect(find.text('Call Me'), findsNothing);
      expect(find.text('Manual Sign In'), findsNothing);

      // Unenrolled device cannot sign in with biometrics.
      await tester.tap(find.text('Sign in with Fingerprint'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No verified account is enrolled'),
        findsOneWidget,
      );

      // Enroll via verified token.
      await tester.tap(find.text('One-time setup / Recover device'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'ver_tok_123');
      await tester.tap(find.text('Verify & Enable Fingerprint'));
      await tester.pumpAndSettle();

      expect(find.text('Dharti Rental'), findsOneWidget);

      // Sign out returns to StartScreen while keeping enrolled credential.
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Mira Shah'), findsOneWidget);
      await tester.ensureVisible(find.text('Sign Out'));
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Farmer'));
      await tester.pumpAndSettle();
      expect(find.text('Mira Shah is enrolled'), findsOneWidget);

      // Cancelled prompt does NOT open protected screens.
      platform.nextStatus = BiometricStatus.cancelled;
      await tester.tap(find.text('Sign in with Fingerprint'));
      await tester.pumpAndSettle();
      expect(find.textContaining('cancelled'), findsOneWidget);
      expect(find.text('Farmer Sign In'), findsOneWidget);

      // Successful biometric prompt opens Farmer home when backend validates.
      platform.nextStatus = BiometricStatus.success;
      await tester.tap(find.text('Sign in with Fingerprint'));
      await tester.pumpAndSettle();
      expect(find.text('Dharti Rental'), findsOneWidget);

      // Sign out and revoke token on backend -> biometric prompt alone fails closed.
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Sign Out'));
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      tokenRevoked = true;
      await tester.tap(find.text('Farmer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign in with Fingerprint'));
      await tester.pumpAndSettle();
      expect(find.textContaining('expired or was revoked'), findsOneWidget);
      expect(find.text('No account enrolled on this phone'), findsOneWidget);
    },
  );

  testWidgets(
    'Operator Sign In has no AI Call or biometric option and rejects wrong password',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        DhartiApp(
          repository: SeededOperatorRepository(),
          draftStore: DraftStore(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Operator'));
      await tester.pumpAndSettle();

      expect(find.text('Call Me'), findsNothing);
      expect(find.text('AI Call Sign In'), findsNothing);
      expect(find.text('Sign in with Fingerprint / Face'), findsNothing);
      expect(find.text('Sign in with Fingerprint'), findsNothing);
      expect(find.text('Sign In'), findsOneWidget);

      // Wrong password rejected.
      await tester.enterText(find.byType(TextFormField).first, 'operator1');
      await tester.enterText(find.byType(TextFormField).last, 'wrongpass');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Invalid operator ID or password.'), findsOneWidget);

      // Correct password opens operator home directly.
      await tester.enterText(find.byType(TextFormField).last, 'demo1234');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Ramesh Yadav • Partner'), findsOneWidget);
    },
  );
}
