import 'package:dharti_operator/repositories/operator_repository.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'cold restart keeps reports, pause, progress, earlier work and clearance',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await SharedPreferences.getInstance();
      Future<SeededOperatorRepository> open() async {
        await storage.reload();
        final repo = SeededOperatorRepository(storage: storage);
        await repo.signIn(
          email: SeededOperatorRepository.demoEmail,
          password: 'demo1234',
        );
        return repo;
      }

      var repo = await open();
      const id = 'job-106';
      final machine = (await repo.fetchJobById(id)).primaryMachine.id;
      final now = DateTime.now();
      await repo.startJob(
        jobId: id,
        startMeterReading: 410.5,
        startedAt: now,
        clientRequestId: 'start',
      );
      await repo.logFuelFill(
        jobId: id,
        machineId: machine,
        litres: 12.5,
        filledAt: now,
        clientRequestId: 'fuel',
      );
      await repo.logDowntime(
        jobId: id,
        reason: 'Rain',
        durationMinutes: 25,
        startedAt: now,
        clientRequestId: 'delay',
      );
      Future<void> stop() async {
        await repo.reportBreakdown(
          jobId: id,
          machineId: machine,
          description: 'Belt snapped',
          meterReading: 412.5,
          progressNotes: 'North strip',
          acresCompleted: 1.25,
          canContinue: false,
          clientRequestId: 'stop',
        );
      }

      await stop();
      repo = await open();
      await stop();
      final paused = await repo.fetchJobById(id);
      expect(paused.status, 'paused');
      expect(paused.primaryMachine.status, 'unavailable');
      expect(paused.workLog!.startedAt, now);
      expect(paused.workLog!.startMeterReading, 410.5);
      expect(paused.workLog!.actualAcres, isNull);
      expect(paused.workLog!.endMeterReading, isNull);
      expect(paused.totalFuelLitres, 12.5);
      expect(paused.totalDowntimeMinutes, 25);
      expect(paused.breakdowns.single.alertStatus, 'pending');
      expect(paused.breakdowns.single.acresCompleted, 1.25);
      expect(paused.breakdowns.single.progressNotes, 'North strip');
      await repo.simulateStaffClearance(id);
      repo = await open();
      await stop();
      final resumed = await repo.fetchJobById(id);
      expect(resumed.status, 'in_progress');
      expect(resumed.primaryMachine.status, 'in_use');
      expect(resumed.breakdowns.single.status, 'resolved');
    },
  );

  test(
    'unmetered minor issue and unavailable equipment on other assignments',
    () async {
      final repo = SeededOperatorRepository();
      await repo.signIn(
        email: SeededOperatorRepository.demoEmail,
        password: 'demo1234',
      );
      const id = 'job-101';
      await repo.startJob(
        jobId: id,
        startMeterReading: 1246,
        startedAt: DateTime.now(),
        clientRequestId: 'start',
      );
      final implement = (await repo.fetchJobById(id)).equipment
          .firstWhere((m) => m.meterUnit == 'none');
      final minor = await repo.reportBreakdown(
        jobId: id,
        machineId: implement.id,
        description: 'Loose cover',
        canContinue: true,
        clientRequestId: 'minor',
      );
      expect(minor.meterReading, isNull);
      expect((await repo.fetchJobById(id)).status, 'in_progress');
      await repo.reportBreakdown(
        jobId: id,
        machineId: implement.id,
        description: 'Shaft damaged',
        canContinue: false,
        clientRequestId: 'stop',
      );
      expect(
        (await repo.fetchJobById('job-104')).equipment
            .firstWhere((m) => m.id == implement.id)
            .status,
        'unavailable',
      );
      await expectLater(
        repo.startJob(
          jobId: 'job-104',
          startMeterReading: 1250,
          startedAt: DateTime.now(),
          clientRequestId: 'future',
        ),
        throwsA(isA<OperatorException>()),
      );
    },
  );
}
