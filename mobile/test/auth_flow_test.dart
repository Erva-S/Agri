import 'dart:convert';

import 'package:dharti_operator/main.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:dharti_operator/services/farmer_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  for (final voice in [true, false]) {
    final method = voice ? 'AI Call Sign In' : 'Manual Sign In';
    testWidgets('$method validates the issued farmer session', (tester) async {
      var checks = 0;
      var validated = false;
      final client = MockClient((req) async {
        switch (req.url.path) {
          case '/api/call':
            expect(jsonDecode(req.body), {
              'mobileSignIn': true,
              'bookEquipment': true,
              'consent': true,
              'phone': '+919876543210',
            });
            return http.Response('{"loginToken":"attempt"}', 202);
          case '/api/call/status':
            expect(req.headers['x-login-token'], 'attempt');
            return http.Response(
              ++checks == 1
                  ? '{"status":"pending"}'
                  : '{"status":"verified","sessionToken":"session"}',
              200,
            );
          case '/api/farmer/manual-signin':
            expect(jsonDecode(req.body), {
              'name': 'Mira',
              'village': 'Anand',
              'language': 'en',
              'phone': '+919876543210',
            });
            return http.Response('{"sessionToken":"session"}', 201);
          case '/api/farmer/me':
            expect(req.headers['x-farmer-session'], 'session');
            validated = true;
            return http.Response(
              jsonEncode({
                'verified': voice,
                'farmer': {
                  'full_name': 'Mira',
                  'phone': '+919876543210',
                  'village': 'Anand',
                },
              }),
              200,
            );
          case '/api/farmer/bookings':
            if (voice) {
              return http.Response(
                jsonEncode({
                  'bookings': [
                    {
                      'id': 'rental',
                      'booking_code': 'DR-123',
                      'status': 'pending',
                      'services': {'name': 'Tractor', 'code': 'TRACTOR_ONLY'},
                      'fields': {'village': 'Anand', 'area_acres': 4.5},
                      'requested_slot_start': '2030-01-12T03:30:00Z',
                      'requested_slot_end': '2030-01-12T05:30:00Z',
                    },
                  ],
                }),
                200,
              );
            }
            return http.Response('{"bookings":[]}', 200);
          default:
            return http.Response('{}', 404);
        }
      });
      await tester.pumpWidget(
        DhartiApp(
          repository: SeededOperatorRepository(),
          draftStore: DraftStore(),
          farmerApiService: FarmerApiService(client: client),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Farmer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(method));
      await tester.pumpAndSettle();
      if (!voice) {
        await tester.enterText(find.byType(TextField).at(0), 'Mira');
        await tester.enterText(find.byType(TextField).at(1), 'Anand');
      }
      await tester.enterText(find.byType(TextField).last, '9876543210');
      if (voice) {
        await tester.tap(find.byType(Checkbox));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(voice ? 'Call Me' : 'Continue as Farmer'));
      await tester.pump();
      if (voice) {
        await tester.pump(const Duration(seconds: 3));
        expect(validated, isFalse);
        await tester.pump(const Duration(seconds: 3));
      }
      await tester.pumpAndSettle();
      expect(validated, isTrue);
      expect(checks, voice ? 2 : 0);
      if (voice) {
        expect(
          find.textContaining('DR-123 · Pending approval'),
          findsOneWidget,
        );
        expect(find.textContaining('4.5 acres'), findsOneWidget);
        expect(find.text('Tractor'), findsWidgets);
      }
      expect(find.text('Dharti Rental'), findsOneWidget);
    });
  }

  test(
    'FarmerApiService validates session and rejects expired tokens',
    () async {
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
    },
  );

  testWidgets('Manual farmer sign-in has no biometric or recovery controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      DhartiApp(
        repository: SeededOperatorRepository(),
        draftStore: DraftStore(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Farmer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manual Sign In'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(3));
    expect(find.text('Continue as Farmer'), findsOneWidget);
    expect(
      find.textContaining(
        RegExp('fingerprint|biometric|recovery', caseSensitive: false),
      ),
      findsNothing,
    );
  });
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
