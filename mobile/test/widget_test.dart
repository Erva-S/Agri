import 'package:dharti_operator/main.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LostResponseRepository extends SeededOperatorRepository {
  _LostResponseRepository({required super.storage});
  bool loseResponse = true;

  @override
  Future<void> logFuelFill({
    required String jobId,
    required String machineId,
    required double litres,
    required DateTime filledAt,
    double? costInr,
    String? note,
    required String clientRequestId,
  }) async {
    await super.logFuelFill(
      jobId: jobId,
      machineId: machineId,
      litres: litres,
      filledAt: filledAt,
      costInr: costInr,
      note: note,
      clientRequestId: clientRequestId,
    );
    if (loseResponse) {
      loseResponse = false;
      throw Exception('Response lost');
    }
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'start job, retry lost diesel response, log downtime and reopen',
    (tester) async {
      tester.view.physicalSize = const Size(420, 920);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prefs = await SharedPreferences.getInstance();
      SeededOperatorRepository repository = _LostResponseRepository(
        storage: prefs,
      );
      Future<void> launch() async {
        await tester.pumpWidget(
          DhartiOperatorApp(repository: repository, draftStore: DraftStore()),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await launch();
      await tester.enterText(find.byType(TextFormField).first, 'operator1');
      await tester.enterText(find.byType(TextFormField).last, 'demo1234');
      await tap('Sign In');
      expect(find.textContaining('JOB-999'), findsNothing);
      await tap('Tractor + Rotavator');
      await tap('Start Job');
      await tester.enterText(find.byType(TextFormField).last, '1246.75');
      await tap('Start Job');
      expect(find.textContaining('Start Hour Meter: 1246.75'), findsOneWidget);
      await tap('Log diesel');
      expect(find.textContaining('TRC-01'), findsWidgets);
      await tester.enterText(find.byType(TextFormField).first, '12.5');
      await tester.enterText(find.byType(TextFormField).last, 'Field fill');
      await tap('Save');
      expect(find.textContaining('Save not confirmed'), findsOneWidget);
      await tap('Retry');
      await tap('Log downtime');
      await tester.enterText(
        find.byType(TextFormField).first,
        'Tractor stuck in wet soil',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '60');
      await tap('Save');
      await tester.pumpWidget(const SizedBox.shrink());
      await prefs.reload();
      repository = SeededOperatorRepository(storage: prefs);
      await launch();
      await tester.enterText(find.byType(TextFormField).first, 'operator1');
      await tester.enterText(find.byType(TextFormField).last, 'demo1234');
      await tap('Sign In');
      await tap('Tractor + Rotavator');
      expect(find.text('In Progress'), findsOneWidget);
      expect(find.textContaining('Start Hour Meter: 1246.75'), findsOneWidget);
      expect(find.text('Start Job'), findsNothing);
      await tester.dragUntilVisible(
        find.textContaining('Field fill'),
        find.byType(ListView).first,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      expect(
        find
            .textContaining('TRC-01')
            .evaluate()
            .any((e) => (e.widget as Text).data!.contains('12.50 L')),
        isTrue,
      );
      expect(find.textContaining('Tractor stuck in wet soil'), findsOneWidget);
      final jobs = repository.fetchJobs();
      await tester.pump(const Duration(milliseconds: 200));
      final job = (await jobs).firstWhere((j) => j.jobCode == 'JOB-101');
      expect(job.fuelLogs.single.machineId, job.primaryMachine.id);
      expect(job.totalFuelLitres, 12.5);
      expect(job.totalDowntimeMinutes, 60);
    },
  );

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
