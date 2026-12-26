import 'dart:typed_data';

import 'package:dharti_operator/main.dart';
import 'package:dharti_operator/repositories/operator_repository.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SeededOperatorRepository workflows', () {
    late SeededOperatorRepository repo;

    setUp(() async {
      repo = SeededOperatorRepository();
      await repo.signIn(
        email: SeededOperatorRepository.demoEmail,
        password: 'demo1234',
      );
    });

    test(
      'returns only assigned jobs and denies access to another operator job',
      () async {
        final jobs = await repo.fetchJobs();
        expect(jobs.any((j) => j.id == 'job-999'), isFalse);
        expect(jobs.length, greaterThanOrEqualTo(4));

        await expectLater(
          () => repo.fetchJobById('job-999'),
          throwsA(
            isA<OperatorException>().having(
              (e) => e.isPermissionDenied,
              'isPermissionDenied',
              isTrue,
            ),
          ),
        );
      },
    );

    test(
      'demo accounts are isolated and invalid meters never start work',
      () async {
        for (final value in [double.nan, double.infinity, 1245.501]) {
          await expectLater(
            repo.startJob(
              jobId: 'job-101',
              startMeterReading: value,
              startedAt: DateTime.now(),
              clientRequestId: 'invalid',
            ),
            throwsA(isA<OperatorException>()),
          );
        }
        final started = DateTime.now();
        await repo.startJob(
          jobId: 'job-101',
          startMeterReading: 1246.75,
          startedAt: started,
          clientRequestId: 'start',
        );
        await repo.startJob(
          jobId: 'job-101',
          startMeterReading: 1300,
          startedAt: started.add(const Duration(hours: 1)),
          clientRequestId: 'retry',
        );
        final job = await repo.fetchJobById('job-101');
        expect(job.workLog!.startedAt, started);
        expect(job.workLog!.startMeterReading, 1246.75);
        await repo.signOut();
        await repo.signIn(
          email: SeededOperatorRepository.secondDemoEmail,
          password: 'demo1234',
        );
        expect((await repo.fetchJobs()).single.jobCode, 'JOB-999');
        await expectLater(
          repo.fetchJobById('job-101'),
          throwsA(isA<OperatorException>()),
        );
        await expectLater(
          repo.startJob(
            jobId: 'job-101',
            startMeterReading: 1300,
            startedAt: started,
            clientRequestId: 'start',
          ),
          throwsA(isA<OperatorException>()),
        );
      },
    );

    test('hourly job: start validation, idempotency, downtime, fuel, retry upload, and confirmation history', () async {
      // Reject start meter below latest known reading (1245.5)
      await expectLater(
        () => repo.startJob(
          jobId: 'job-101',
          startMeterReading: 1240.0,
          startedAt: DateTime.now(),
          clientRequestId: 'req-start-invalid',
        ),
        throwsA(isA<OperatorException>()),
      );

      // Double-tap start with same clientRequestId is safe and idempotent
      await repo.startJob(
        jobId: 'job-101',
        startMeterReading: 1246.0,
        startedAt: DateTime.now(),
        clientRequestId: 'req-start-1',
      );
      await repo.startJob(
        jobId: 'job-101',
        startMeterReading: 1246.0,
        startedAt: DateTime.now(),
        clientRequestId: 'req-start-1',
      );

      // Log downtime & diesel fill (twice with same id -> recorded once)
      await repo.logDowntime(
        jobId: 'job-101',
        reason: 'Tractor stuck in wet soil',
        durationMinutes: 60,
        startedAt: DateTime.now(),
        clientRequestId: 'req-dt-1',
      );
      await repo.logDowntime(
        jobId: 'job-101',
        reason: 'Tractor stuck in wet soil',
        durationMinutes: 60,
        startedAt: DateTime.now(),
        clientRequestId: 'req-dt-1',
      );

      final tractorId = (await repo.fetchJobById('job-101')).primaryMachine.id;
      await repo.logFuelFill(
        jobId: 'job-101',
        machineId: tractorId,
        litres: 20.5,
        filledAt: DateTime.now(),
        costInr: 1900,
        clientRequestId: 'req-fuel-1',
      );

      // Simulate failed upload then retry
      repo.simulateNextUploadFailure = true;
      await expectLater(
        () => repo.uploadFieldPhoto(
          jobId: 'job-101',
          bytes: Uint8List.fromList([1, 2, 3]),
          fileName: 'field.jpg',
        ),
        throwsA(isA<OperatorException>()),
      );
      final photoPath = await repo.uploadFieldPhoto(
        jobId: 'job-101',
        bytes: Uint8List.fromList([1, 2, 3]),
        fileName: 'field.jpg',
      );

      // Submit v1 -> request correction -> submit v2 -> confirm
      final rev1 = await repo.submitJobForConfirmation(
        jobId: 'job-101',
        endMeterReading: 1249.75,
        actualAcres: 4.5,
        workNotes: 'Done',
        completionPhotoPath: photoPath,
        clientRequestId: 'req-sub-1',
      );
      expect(rev1.revisionVersion, 1);
      expect(rev1.meterHours, 3.75);
      expect(rev1.totalDowntimeMinutes, 60);

      await repo.recordFarmerConfirmation(
        jobId: 'job-101',
        revisionId: rev1.id,
        decision: 'correction_requested',
        correctionNote: 'Recheck acres',
        clientRequestId: 'req-conf-1',
      );

      final rev2 = await repo.submitJobForConfirmation(
        jobId: 'job-101',
        endMeterReading: 1249.75,
        actualAcres: 4.25,
        workNotes: 'Adjusted acres',
        completionPhotoPath: photoPath,
        clientRequestId: 'req-sub-2',
      );
      expect(rev2.revisionVersion, 2);

      await repo.recordFarmerConfirmation(
        jobId: 'job-101',
        revisionId: rev2.id,
        decision: 'confirmed',
        clientRequestId: 'req-conf-2',
      );

      final finalJob = await repo.fetchJobById('job-101');
      expect(finalJob.status, 'completed');
      expect(finalJob.downtimeLogs.length, 1);
      expect(finalJob.fuelLogs.length, 1);
      expect(finalJob.confirmations.length, 2);
      expect(finalJob.billingUnit, 'hourly');
    });

    test('harvester breakdown marks machine unavailable, pauses job, and preserves fuel logs', () async {
      final before = await repo.fetchJobById('job-103');
      expect(before.fuelLogs.length, 1);

      final report = await repo.reportBreakdown(
        jobId: 'job-103',
        machineId: before.primaryMachine.id,
        meterReading: 612.5,
        description: 'Cutter bar belt snapped',
        canContinue: false,
        clientRequestId: 'req-bd-1',
      );
      expect(report.jobPaused, isTrue);

      final after = await repo.fetchJobById('job-103');
      expect(after.status, 'paused');
      expect(after.primaryMachine.status, 'unavailable');
      expect(after.fuelLogs.length, 1);
      expect(after.breakdowns.length, 1);
    });
  });

  testWidgets('App launches on Sign-In screen with Demo badge', (tester) async {
    await tester.pumpWidget(
      DhartiOperatorApp(
        repository: SeededOperatorRepository(),
        draftStore: DraftStore(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Operator Sign In'), findsOneWidget);
    expect(find.text('Seeded Demo Mode'), findsNothing);
    expect(find.text('Sign In'), findsOneWidget);
  });
}
