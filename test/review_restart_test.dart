import 'dart:io';
import 'dart:typed_data';

import 'package:dharti_operator/models/operator_models.dart';
import 'package:dharti_operator/repositories/operator_repository.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'per-acre review, correction and immutable approval survive cold loads',
    () async {
      SharedPreferences.setMockInitialValues({});
      final storage = await SharedPreferences.getInstance();
      final directory = await Directory.systemTemp.createTemp('dharti_review');
      addTearDown(() => directory.delete(recursive: true));
      Future<SeededOperatorRepository> open() async {
        await storage.reload();
        final repo = SeededOperatorRepository(
          storage: storage,
          photoDirectory: directory,
        );
        await repo.signIn(
          email: SeededOperatorRepository.demoEmail,
          password: 'demo1234',
        );
        return repo;
      }

      var repo = await open();
      const id = 'job-102';
      final start = DateTime.now().subtract(const Duration(hours: 5));
      final end = start.add(const Duration(hours: 4));
      await repo.startJob(
        jobId: id,
        startMeterReading: 883.25,
        startedAt: start,
        clientRequestId: 'start',
      );
      await repo.logDowntime(
        jobId: id,
        reason: 'Rain',
        durationMinutes: 60,
        startedAt: start,
        clientRequestId: 'delay',
      );
      final machine = (await repo.fetchJobById(id)).primaryMachine;
      await repo.logFuelFill(
        jobId: id,
        machineId: machine.id,
        litres: 12.5,
        filledAt: start,
        clientRequestId: 'fuel',
      );
      final bytes = Uint8List.fromList([1, 2, 3, 4]);
      Future<String> upload() =>
          repo.uploadFieldPhoto(jobId: id, bytes: bytes, fileName: 'field.jpg');
      repo.simulateNextUploadFailure = true;
      await expectLater(upload(), throwsA(isA<OperatorException>()));
      final photo = await upload();
      Future<WorkRevision> submit(int version, double acres) =>
          repo.submitJobForConfirmation(
            jobId: id,
            endMeterReading: 885.5,
            actualAcres: acres,
            expectedVersion: version,
            endedAt: version == 0 ? end : null,
            completionPhotoPath: photo,
            clientRequestId: 'finish-$version',
          );
      final first = await submit(0, 6.25);
      repo = await open();
      final pending = await repo.fetchJobById(id);
      expect(pending.status, 'awaiting_farmer_confirmation');
      expect(pending.latestRevision!.id, first.id);
      expect(await repo.readPhoto(photo), bytes);
      await expectLater(submit(1, 5), throwsA(isA<OperatorException>()));
      await repo.recordFarmerConfirmation(
        jobId: id,
        revisionId: first.id,
        decision: 'correction_requested',
        correctionNote: 'Check area',
        clientRequestId: 'correct',
      );
      repo = await open();
      expect((await repo.fetchJobById(id)).status, 'in_progress');
      final revised = await submit(1, 6.10);
      Future<void> confirm(String revision, String key) =>
          repo.recordFarmerConfirmation(
            jobId: id,
            revisionId: revision,
            decision: 'confirmed',
            clientRequestId: key,
          );
      await expectLater(
        confirm(first.id, 'stale'),
        throwsA(isA<OperatorException>()),
      );
      await confirm(revised.id, 'approve');
      repo = await open();
      await confirm(revised.id, 'another-tap');
      await expectLater(submit(2, 5), throwsA(isA<OperatorException>()));
      final job = await repo.fetchJobById(id);
      expect(job.status, 'completed');
      expect(job.revisions.map((r) => r.actualAcres), [6.10, 6.25]);
      expect(job.confirmations.map((c) => c.decision), [
        'confirmed',
        'correction_requested',
      ]);
      expect(job.confirmations.first.revisionId, revised.id);
      expect(job.confirmations.last.correctionNote, 'Check area');
      expect(job.workLog!.endedAt, end);
      expect(job.latestRevision!.billingUnitSnapshot, 'per_acre');
      expect(job.latestRevision!.meterMachineId, machine.id);
      expect(job.latestRevision!.meterHours, 2.25);
      expect(job.totalDowntimeMinutes, 60);
      expect(job.totalFuelLitres, 12.5);
      expect(
        await repo.readPhoto(job.latestRevision!.completionPhotoPath),
        bytes,
      );
    },
  );
}
