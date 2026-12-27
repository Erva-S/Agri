import 'dart:convert';

import 'package:dharti_operator/screens/rental/rental_home_screen.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:dharti_operator/services/farmer_api_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:http/testing.dart';

void main() {
  const fixture = String.fromEnvironment('FLEET_JSON');
  testWidgets('Database inventory renders in farmer home and drill details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = FarmerApiService(
      client: MockClient((req) async {
        expect(req.headers['x-farmer-session'], 'fixture');
        return Response.bytes(
          utf8.encode(
            req.url.path.endsWith('fleet') ? fixture : '{"bookings":[]}',
          ),
          200,
        );
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RentalHomeScreen(
          isHindi: false,
          onToggleLanguage: () {},
          farmerApiService: api,
          farmerSession: const FarmerSession(
            name: 'QA',
            phone: '',
            verified: false,
            village: 'Indore',
            sessionToken: 'fixture',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('10 active operators'), findsOneWidget);
    for (final label in [
      'Tractor',
      'Seed Drill',
      'Combine Harvester',
      'Straw Reaper',
      'Battery Sprayer',
      'Water Pump',
      'Tractor + Rotavator',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.ensureVisible(find.text('Seed Drill'));
    await tester.tap(find.text('Seed Drill'));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹900/acre'), findsOneWidget);
    await tester.tap(find.textContaining('Rent Now'));
    await tester.pumpAndSettle();
    expect(find.text('Request slot'), findsOneWidget);
  }, skip: fixture.isEmpty);
}
