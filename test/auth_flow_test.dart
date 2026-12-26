import 'dart:convert';

import 'package:dharti_operator/main.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:dharti_operator/services/ai_call_auth_service.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Call Me recognizes HTML, redirects and malformed replies without exposing the body', () async {
    for (final (code, body, hint) in [
      (404, '<html>private</html>', 'web page'),
      (302, '', 'redirected'),
      (200, '{bad', 'unexpected response'),
      (200, '[]', 'Invalid call response'),
      (403, '{"error":"Trial restriction"}', 'Trial restriction'),
    ]) {
      final service = AiCallAuthService(
        baseUrl: 'https://app.example/',
        client: MockClient((request) async {
          expect(request.url.path, '/api/call');
          expect(request.followRedirects, isFalse);
          return http.Response(body, code);
        }),
      );
      await expectLater(
        service.requestCall(phone: 'test', consent: true),
        throwsA(
          isA<AiCallException>().having(
            (e) => e.message,
            'message',
            contains(hint),
          ),
        ),
      );
    }
  });

  test(
    'verification without a saved session cannot complete sign-in',
    () async {
      final service = AiCallAuthService(
        client: MockClient(
          (r) async => http.Response('{"status":"verified"}', 200),
        ),
      );
      await expectLater(
        service.checkStatus('fixture'),
        throwsA(isA<AiCallException>()),
      );
    },
  );

  test(
    'AI call distinguishes a missing USB bridge from a trial rejection',
    () async {
      for (final offline in [true, false]) {
        final service = AiCallAuthService(
          baseUrl: 'http://127.0.0.1:3000',
          client: MockClient((request) async {
            if (offline) throw http.ClientException('connection refused');
            return http.Response(
              jsonEncode({'error': 'Trial number required'}),
              403,
            );
          }),
        );
        await expectLater(
          service.requestCall(phone: '+919876543210', consent: true),
          throwsA(
            isA<AiCallException>().having(
              (e) => e.message,
              'message',
              contains(offline ? 'USB' : 'Trial number'),
            ),
          ),
        );
      }
    },
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'StartScreen -> Farmer Manual Sign In (unverified) -> Profile Sign Out without storing Aadhaar',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final drafts = DraftStore();
      await tester.pumpWidget(
        DhartiApp(
          repository: SeededOperatorRepository(),
          draftStore: drafts,
          aiCallService: AiCallAuthService(
            client: MockClient((req) async {
              if (req.url.path == '/api/countries') {
                return http.Response(
                  jsonEncode([
                    ['IN', '91'],
                  ]),
                  200,
                );
              }
              if (req.url.path == '/api/farmer/manual-signin') {
                return http.Response(
                  jsonEncode({
                    'sessionToken': 'unv_tok_123',
                    'farmer': {'id': 'f1', 'full_name': 'Kisan Bhai'},
                  }),
                  201,
                );
              }
              if (req.url.path == '/api/farmer/bookings') {
                return http.Response(jsonEncode({'bookings': []}), 200);
              }
              return http.Response('{}', 200);
            }),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Opens on StartScreen
      expect(find.text('Farmer'), findsOneWidget);
      expect(find.text('Operator'), findsOneWidget);

      await tester.tap(find.text('Farmer'));
      await tester.pumpAndSettle();

      // Switch to Manual Sign In
      await tester.tap(find.text('Manual Sign In'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'Kisan Bhai');
      await tester.enterText(find.byType(TextFormField).at(1), 'Ramgarh');
      await tester.enterText(find.byType(TextFormField).at(2), '9876543210');
      await tester.enterText(find.byType(TextFormField).at(3), '7788');
      await tester.ensureVisible(find.text('Continue as Farmer'));
      await tester.tap(find.text('Continue as Farmer'));
      await tester.pumpAndSettle();

      expect(find.text('Dharti Rental'), findsOneWidget);

      // Verify session persisted without Aadhaar digits
      final prefs = await SharedPreferences.getInstance();
      final savedRaw = prefs.getString('dharti_farmer_session_v1')!;
      expect(savedRaw.contains('7788'), isFalse);
      final savedSession = await drafts.loadFarmerSession();
      expect(savedSession!.unverified, isTrue);
      expect(savedSession.name, 'Kisan Bhai');

      // Profile tab shows farmer name and Sign Out returns to StartScreen
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Kisan Bhai'), findsOneWidget);
      expect(find.text('Unverified (Manual)'), findsOneWidget);

      await tester.ensureVisible(find.text('Sign Out'));
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();
      expect(find.text('Farmer'), findsOneWidget);
      expect(find.text('Operator'), findsOneWidget);
    },
  );

  testWidgets(
    'Farmer AI Call Sign In -> Answer your phone -> verified -> RentalHomeScreen',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      var statusChecks = 0;
      final mockClient = MockClient((req) async {
        if (req.url.path == '/api/countries') {
          return http.Response(
            jsonEncode([
              ['IN', '91'],
              ['US', '1'],
            ]),
            200,
          );
        }
        if (req.url.path == '/api/call') {
          expect(jsonDecode(req.body)['whatsappConsent'], isTrue);
          expect(jsonDecode(req.body)['phone'] == '+919876543210', isTrue);
          expect(req.method, 'POST');
          expect(req.headers['Content-Type'], contains('application/json'));
          return http.Response(
            jsonEncode({
              'sid': 'CA123',
              'status': 'queued',
              'loginToken': 'tok_abc_123',
            }),
            202,
          );
        }
        if (req.url.path == '/api/call/status') {
          expect(req.headers['x-login-token'], 'tok_abc_123');
          statusChecks++;
          if (statusChecks < 2) {
            return http.Response(jsonEncode({'status': 'pending'}), 200);
          }
          return http.Response(
            jsonEncode({
              'status': 'verified',
              'name': 'Mira Shah',
              'village': 'Anand',
              'language': 'en-IN',
              'phone': '+919876543210',
              'sessionToken': 'ver_tok_456',
            }),
            200,
          );
        }
        if (req.url.path == '/api/farmer/bookings') {
          return http.Response(jsonEncode({'bookings': []}), 200);
        }
        return http.Response('Not found', 404);
      });

      final drafts = DraftStore();
      await tester.pumpWidget(
        DhartiApp(
          repository: SeededOperatorRepository(),
          draftStore: drafts,
          aiCallService: AiCallAuthService(
            client: mockClient,
            baseUrl: 'http://127.0.0.1:3000',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Farmer'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).at(0),
        '+91 9876543210',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '9988');
      await tester.tap(find.byType(Checkbox).first);
      expect(
        tester.widget<Checkbox>(find.byType(Checkbox).last).value,
        isFalse,
      );
      await tester.ensureVisible(find.byType(Checkbox).last);
      await tester.tap(find.byType(Checkbox).last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Call Me'));
      await tester.tap(find.text('Call Me'));
      await tester.pumpAndSettle();

      expect(find.text('Answer your phone'), findsOneWidget);

      // Advance 3s poll twice -> pending then verified
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Answer your phone'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Dharti Rental'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      final savedRaw = prefs.getString('dharti_farmer_session_v1')!;
      expect(savedRaw.contains('9988'), isFalse);
      final session = await drafts.loadFarmerSession();
      expect(session!.verified, isTrue);
      expect(session.name, 'Mira Shah');
    },
  );

  testWidgets(
    'Operator Sign In has no AI Call option and rejects wrong password',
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

      expect(find.text('Operator Sign In'), findsOneWidget);
      expect(find.text('Call Me'), findsNothing);
      expect(find.text('AI Call Sign In'), findsNothing);

      // Wrong password rejected
      await tester.enterText(find.byType(TextFormField).first, 'operator1');
      await tester.enterText(find.byType(TextFormField).last, 'wrongpass');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Invalid operator ID or password.'), findsOneWidget);

      // Correct demo password succeeds
      await tester.enterText(find.byType(TextFormField).last, 'demo1234');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Dharti Rental'), findsOneWidget);
      expect(find.text('Ramesh Yadav • Partner'), findsOneWidget);
    },
  );
}
