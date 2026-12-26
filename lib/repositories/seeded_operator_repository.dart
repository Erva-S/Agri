import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:uuid/uuid.dart';

import '../models/operator_models.dart';
import 'operator_repository.dart';

/// Demo data stays independent of Supabase. Tests can omit local storage.
class SeededOperatorRepository implements OperatorRepository {
  SeededOperatorRepository({SharedPreferences? storage, this.photoDirectory})
    : _storage = storage {
    _seedData();
    if (storage != null) _restoreDemoJobs(storage);
  }

  final Directory? photoDirectory;
  File? _photoFile(String path) {
    if (photoDirectory == null ||
        !RegExp(r'^op-demo-0001/job-[0-9]+/[a-f0-9-]+$').hasMatch(path)) {
      return null;
    }
    return File('${photoDirectory!.path}/$path');
  }

  Future<Uint8List?> readPhoto(String path) async {
    final file = _photoFile(path);
    if (file != null) return file.readAsBytes();
    return localPhotoBytes[path];
  }

  final SharedPreferences? _storage;
  static const _prefix = 'dharti_demo_v1_';

  void _restoreDemoJobs(SharedPreferences storage) {
    for (final job in _jobs.values.toList()) {
      if (job.operatorId != demoOperatorId) continue;
      final raw = storage.getString('$_prefix${job.id}');
      if (raw == null) continue;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final work = WorkLog.fromMap(data['work']);
      final fills = (data['fuel'] as List)
          .cast<Map<String, dynamic>>()
          .map(FuelLog.fromMap)
          .toList();
      final stops = (data['downtime'] as List)
          .cast<Map<String, dynamic>>()
          .map(DowntimeLog.fromMap)
          .toList();
      _handledRequestIds.addAll((data['requests'] as List).cast<String>());
      _jobs[job.id] = job.copyWith(
        status: data['status'] ?? 'in_progress',
        pausedReason: data['paused_reason'],
        breakdowns: ((data['breakdowns'] ?? []) as List)
            .cast<Map<String, dynamic>>()
            .map(BreakdownReport.fromMap)
            .toList(),
        revisions: ((data['revisions'] ?? []) as List)
            .cast<Map<String, dynamic>>()
            .map(WorkRevision.fromMap)
            .toList(),
        confirmations: ((data['confirmations'] ?? []) as List)
            .cast<Map<String, dynamic>>()
            .map(ConfirmationRecord.fromMap)
            .toList(),
        workLog: work,
        fuelLogs: fills,
        downtimeLogs: stops,
        equipment: job.equipment
            .map(
              (m) => m.id == job.primaryMachine.id
                  ? m.copyWith(
                      status: data['status'] == 'completed'
                          ? 'available'
                          : 'in_use',
                      lastMeterReading:
                          work.endMeterReading ?? work.startMeterReading,
                    )
                  : m,
            )
            .toList(),
      );
    }
  }

  // A single write keeps each job's confirmed entries and retry IDs together.
  Future<void> _saveDemoJob(OperatorJob job, String requestId) async {
    final storage = _storage;
    if (storage != null) {
      final key = '$_prefix${job.id}';
      final old = storage.getString(key);
      final requests = old == null
          ? <String>[]
          : (jsonDecode(old)['requests'] as List).cast<String>();
      final work = job.workLog!;
      final data = jsonEncode({
        'requests': [...requests, requestId],
        'status': job.status,
        'paused_reason': job.pausedReason,
        'breakdowns': job.breakdowns.map((b) => b.toMap()).toList(),
        'revisions': job.revisions.map((r) => r.toMap()).toList(),
        'confirmations': job.confirmations.map((c) => c.toMap()).toList(),
        'work': {
          'meter_machine_id': work.meterMachineId ?? job.primaryMachine.id,
          'end_meter_reading': work.endMeterReading,
          'ended_at': work.endedAt?.toUtc().toIso8601String(),
          'meter_hours': work.meterHours,
          'actual_acres': work.actualAcres,
          'work_notes': work.workNotes,
          'completion_photo_path': work.completionPhotoPath,
          'current_revision_version': work.currentRevisionVersion,
          'start_meter_reading': work.startMeterReading,
          'started_at': work.startedAt.toUtc().toIso8601String(),
          'billing_unit_snapshot': work.billingUnitSnapshot,
          'total_downtime_minutes': job.totalDowntimeMinutes,
        },
        'fuel': [
          for (final f in job.fuelLogs)
            {
              'id': f.id,
              'job_id': job.id,
              'machine_id': f.machineId,
              'litres': f.litres,
              'filled_at': f.filledAt.toUtc().toIso8601String(),
              'cost_inr': f.costInr,
              'note': f.note,
            },
        ],
        'downtime': [
          for (final d in job.downtimeLogs)
            {
              'id': d.id,
              'job_id': job.id,
              'machine_id': d.machineId,
              'reason': d.reason,
              'duration_minutes': d.durationMinutes,
              'started_at': d.startedAt.toUtc().toIso8601String(),
              'notes': d.notes,
            },
        ],
      });
      if (!await storage.setString(key, data)) {
        throw const OperatorException(
          'Could not save demo data on this device. Retry.',
        );
      }
    }
    _jobs[job.id] = job;
    _handledRequestIds.add(requestId);
  }

  static const String demoOperatorId = 'op-demo-0001';
  static const String otherOperatorId = 'op-demo-0002';
  static const String demoEmail = 'operator1@dhartiagri.local';

  final Uuid _uuid = const Uuid();
  OperatorProfile? _currentOperator;
  final Map<String, OperatorJob> _jobs = {};
  final Set<String> _handledRequestIds = {};
  final Map<String, Uint8List> localPhotoBytes = {};

  /// Allows tests/demo to verify that retry/failure flows preserve inputs.
  bool simulateNextUploadFailure = false;

  @override
  bool get isLiveBackend => false;

  void _seedData() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final tractor1 = MachineInfo(
      id: '44444444-4444-4444-4444-444444444401',
      machineCode: 'TRC-01',
      name: 'Mahindra Arjun 555',
      category: 'tractor',
      makeModel: 'Mahindra 555 DI',
      registrationNo: 'MP-04-AB-1021',
      lastMeterReading: 1245.5,
      meterUnit: 'hours',
      status: 'available',
      roleLabel: 'Tractor',
      isPrimary: true,
    );

    final rotavator1 = MachineInfo(
      id: '44444444-4444-4444-4444-444444444402',
      machineCode: 'ROT-01',
      name: 'Shaktiman Rotavator 7ft',
      category: 'rotavator',
      makeModel: 'Shaktiman Semi-Champion',
      lastMeterReading: 0,
      meterUnit: 'none',
      status: 'available',
      roleLabel: 'Rotavator',
      isPrimary: false,
    );

    final tractor2 = MachineInfo(
      id: '44444444-4444-4444-4444-444444444403',
      machineCode: 'TRC-02',
      name: 'Swaraj 744 FE',
      category: 'tractor',
      makeModel: 'Swaraj 744 FE',
      registrationNo: 'MP-04-CD-4412',
      lastMeterReading: 882.0,
      meterUnit: 'hours',
      status: 'available',
      roleLabel: 'Tractor',
      isPrimary: true,
    );

    final seedDrill2 = MachineInfo(
      id: '44444444-4444-4444-4444-444444444404',
      machineCode: 'SD-02',
      name: 'National 9-Tyne Seed Drill',
      category: 'seed_drill',
      makeModel: 'National Agri SD-9',
      lastMeterReading: 0,
      meterUnit: 'none',
      status: 'available',
      roleLabel: 'Seed Drill',
      isPrimary: false,
    );

    final harvester1 = MachineInfo(
      id: '44444444-4444-4444-4444-444444444405',
      machineCode: 'HRV-01',
      name: 'Kartar 4000 Harvester',
      category: 'harvester',
      makeModel: 'Kartar 4000 Combine',
      registrationNo: 'MP-04-HR-9001',
      lastMeterReading: 610.25,
      meterUnit: 'hours',
      status: 'in_use',
      roleLabel: 'Combine Harvester',
      isPrimary: true,
    );

    // 1. Today: Hourly Tractor + Rotavator (assigned)
    _jobs['job-101'] = OperatorJob(
      id: 'job-101',
      jobCode: 'JOB-101',
      operatorId: demoOperatorId,
      farmerName: 'Mahesh Verma',
      farmerPhone: '+919826022201',
      village: 'Kheda Kala',
      fieldName: 'East Canal Plot',
      savedAreaAcres: 4.5,
      crop: 'Soybean',
      landmark: 'Near Hanuman temple',
      serviceCode: 'ROTAVATOR',
      serviceName: 'Tractor + Rotavator',
      serviceNameHi: 'ट्रैक्टर + रोटावेटर',
      billingUnit: 'hourly',
      scheduledStart: today.add(const Duration(hours: 8)),
      scheduledEnd: today.add(const Duration(hours: 12)),
      status: 'assigned',
      staffNote: 'Check rotavator blade bolts before entering field.',
      equipment: [tractor1, rotavator1],
    );

    // 2. Today: Per-acre Seed Drill (Tractor + Seed Drill together)
    _jobs['job-102'] = OperatorJob(
      id: 'job-102',
      jobCode: 'JOB-102',
      operatorId: demoOperatorId,
      farmerName: 'Sunita Devi',
      farmerPhone: '+919826022202',
      village: 'Pipariya',
      fieldName: 'Boring Well Field',
      savedAreaAcres: 6.25,
      crop: 'Wheat',
      landmark: 'Opposite water tank',
      serviceCode: 'SEED_DRILL',
      serviceName: 'Seed Drill',
      serviceNameHi: 'सीड ड्रिल',
      billingUnit: 'per_acre',
      scheduledStart: today.add(const Duration(hours: 13)),
      scheduledEnd: today.add(const Duration(hours: 17)),
      status: 'assigned',
      staffNote: 'Multi-equipment job: select tractor for diesel fills.',
      equipment: [tractor2, seedDrill2],
    );

    // 3. Today: Active Combine Harvester job (ready for breakdown demo)
    _jobs['job-103'] = OperatorJob(
      id: 'job-103',
      jobCode: 'JOB-103',
      operatorId: demoOperatorId,
      farmerName: 'Rajesh Tiwari',
      farmerPhone: '+919826022203',
      village: 'Sehore Road',
      fieldName: 'Highway South Block',
      savedAreaAcres: 8.0,
      crop: 'Paddy',
      landmark: 'Behind petrol pump',
      serviceCode: 'HARVESTER',
      serviceName: 'Combine Harvester',
      serviceNameHi: 'कंबाइन हार्वेस्टर',
      billingUnit: 'per_acre',
      scheduledStart: today.add(const Duration(hours: 7)),
      scheduledEnd: today.add(const Duration(hours: 11)),
      status: 'in_progress',
      staffNote: 'Cutter bar belt showed wear during morning check.',
      equipment: [harvester1],
      workLog: WorkLog(
        startMeterReading: 610.25,
        startedAt: today.add(const Duration(hours: 7, minutes: 15)),
        billingUnitSnapshot: 'per_acre',
      ),
      fuelLogs: [
        FuelLog(
          id: 'fuel-seed-1',
          jobId: 'job-103',
          machineId: harvester1.id,
          litres: 35.0,
          filledAt: today.add(const Duration(hours: 7, minutes: 30)),
          costInr: 3255,
          note: 'Morning tank top-up',
        ),
      ],
    );

    // A fresh harvester assignment alongside the already started JOB-103.
    _jobs['job-106'] = OperatorJob(
      id: 'job-106',
      jobCode: 'JOB-106',
      operatorId: demoOperatorId,
      farmerName: 'Dinesh Chouhan',
      farmerPhone: '+919826022204',
      village: 'Badi Khurd',
      fieldName: 'River Side Plot',
      savedAreaAcres: 5,
      crop: 'Gram',
      serviceCode: 'HARVESTER',
      serviceName: 'Combine Harvester',
      serviceNameHi: 'कंबाइन हार्वेस्टर',
      billingUnit: 'per_acre',
      scheduledStart: today.add(const Duration(hours: 16)),
      scheduledEnd: today.add(const Duration(hours: 19)),
      status: 'assigned',
      equipment: const [
        MachineInfo(
          id: '44444444-4444-4444-4444-444444444406',
          machineCode: 'HRV-02',
          name: 'Kartar 4000 #2',
          category: 'harvester',
          makeModel: 'Kartar 4000 Combine',
          lastMeterReading: 410.25,
          meterUnit: 'hours',
          status: 'available',
          roleLabel: 'Combine Harvester',
          isPrimary: true,
        ),
      ],
    );

    // 4. Upcoming: Tomorrow hourly job
    _jobs['job-104'] = OperatorJob(
      id: 'job-104',
      jobCode: 'JOB-104',
      operatorId: demoOperatorId,
      farmerName: 'Dinesh Chouhan',
      farmerPhone: '+919826022204',
      village: 'Badi Khurd',
      fieldName: 'River Side Plot',
      savedAreaAcres: 5.0,
      crop: 'Gram',
      landmark: 'Near culvert',
      serviceCode: 'ROTAVATOR',
      serviceName: 'Tractor + Rotavator',
      serviceNameHi: 'ट्रैक्टर + रोटावेटर',
      billingUnit: 'hourly',
      scheduledStart: today.add(const Duration(days: 1, hours: 9)),
      scheduledEnd: today.add(const Duration(days: 1, hours: 13)),
      status: 'assigned',
      equipment: [tractor1, rotavator1],
    );

    // 5. Completed: Yesterday's verified hourly job
    final yesterday = today.subtract(const Duration(days: 1));
    final rev1 = WorkRevision(
      id: 'rev-seed-1',
      jobId: 'job-105',
      revisionVersion: 1,
      startMeterReading: 1241.0,
      endMeterReading: 1245.5,
      meterHours: 4.5,
      totalDowntimeMinutes: 30,
      actualAcres: 4.25,
      workNotes: 'Deep tilling completed cleanly across plot.',
      completionPhotoPath: 'demo/job-105/completed.jpg',
      billingUnitSnapshot: 'hourly',
      submittedAt: yesterday.add(const Duration(hours: 12, minutes: 40)),
    );
    _jobs['job-105'] = OperatorJob(
      id: 'job-105',
      jobCode: 'JOB-105',
      operatorId: demoOperatorId,
      farmerName: 'Kamlesh Patidar',
      farmerPhone: '+919826022205',
      village: 'Kheda Kala',
      fieldName: 'Mango Orchard West',
      savedAreaAcres: 4.25,
      crop: 'Soybean',
      serviceCode: 'ROTAVATOR',
      serviceName: 'Tractor + Rotavator',
      serviceNameHi: 'ट्रैक्टर + रोटावेटर',
      billingUnit: 'hourly',
      scheduledStart: yesterday.add(const Duration(hours: 8)),
      scheduledEnd: yesterday.add(const Duration(hours: 12)),
      status: 'completed',
      equipment: [tractor1, rotavator1],
      workLog: WorkLog(
        startMeterReading: 1241.0,
        startedAt: yesterday.add(const Duration(hours: 8, minutes: 5)),
        endMeterReading: 1245.5,
        endedAt: yesterday.add(const Duration(hours: 12, minutes: 35)),
        actualAcres: 4.25,
        workNotes: 'Deep tilling completed cleanly across plot.',
        completionPhotoPath: 'demo/job-105/completed.jpg',
        meterHours: 4.5,
        totalDowntimeMinutes: 30,
        billingUnitSnapshot: 'hourly',
        currentRevisionVersion: 1,
      ),
      downtimeLogs: [
        DowntimeLog(
          id: 'dt-seed-1',
          jobId: 'job-105',
          machineId: tractor1.id,
          reason: 'Refuelling and blade check',
          durationMinutes: 30,
          startedAt: yesterday.add(const Duration(hours: 10, minutes: 15)),
        ),
      ],
      revisions: [rev1],
      confirmations: [
        ConfirmationRecord(
          id: 'conf-seed-1',
          jobId: 'job-105',
          revisionId: rev1.id,
          revisionVersion: 1,
          decision: 'confirmed',
          confirmedAt: yesterday.add(const Duration(hours: 12, minutes: 45)),
        ),
      ],
    );

    // 6. Another operator's job (never returned to demoOperatorId)
    _jobs['job-999'] = OperatorJob(
      id: 'job-999',
      jobCode: 'JOB-999',
      operatorId: otherOperatorId,
      farmerName: 'Other Farmer',
      farmerPhone: '+919826099999',
      village: 'Sehore',
      fieldName: 'Restricted Plot',
      savedAreaAcres: 3.0,
      crop: 'Wheat',
      serviceCode: 'ROTAVATOR',
      serviceName: 'Tractor + Rotavator',
      serviceNameHi: 'ट्रैक्टर + रोटावेटर',
      billingUnit: 'hourly',
      scheduledStart: today.add(const Duration(hours: 10)),
      scheduledEnd: today.add(const Duration(hours: 14)),
      status: 'assigned',
      equipment: [tractor2],
    );
  }

  OperatorJob _requireOwnedJob(String jobId) {
    final op = _currentOperator;
    if (op == null) {
      throw const OperatorException(
        'Please sign in first.',
        isPermissionDenied: true,
      );
    }
    final job = _jobs[jobId];
    if (job == null || job.operatorId != op.id) {
      throw const OperatorException(
        'Permission denied. Job not found or not assigned to you.',
        isPermissionDenied: true,
      );
    }
    return job;
  }

  @override
  Future<OperatorProfile?> currentOperator() async => _currentOperator;

  @override
  Future<OperatorProfile> signIn({
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (email.trim().isEmpty || password.trim().isEmpty) {
      throw const OperatorException('Enter both email and password.');
    }
    _currentOperator = OperatorProfile(
      id: demoOperatorId,
      role: 'operator',
      fullName: 'Ramesh Yadav',
      phone: '+919826011101',
      preferredLanguage: 'en',
    );
    return _currentOperator!;
  }

  @override
  Future<void> signOut() async {
    _currentOperator = null;
  }

  OperatorJob _withAvailability(OperatorJob job) {
    final stopped = _jobs.values
        .expand((j) => j.breakdowns)
        .where((b) => b.jobPaused && b.status != 'resolved')
        .map((b) => b.machineId)
        .toSet();
    return job.copyWith(
      equipment: job.equipment
          .map(
            (m) =>
                stopped.contains(m.id) ? m.copyWith(status: 'unavailable') : m,
          )
          .toList(),
    );
  }

  @override
  Future<List<OperatorJob>> fetchJobs() async {
    await Future<void>.delayed(const Duration(milliseconds: 180));
    final op = _currentOperator;
    if (op == null) {
      throw const OperatorException(
        'Please sign in first.',
        isPermissionDenied: true,
      );
    }
    final list = _jobs.values.where((j) => j.operatorId == op.id).toList()
      ..sort((a, b) => a.scheduledStart.compareTo(b.scheduledStart));
    return list.map(_withAvailability).toList();
  }

  @override
  Future<OperatorJob> fetchJobById(String jobId) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return _withAvailability(_requireOwnedJob(jobId));
  }

  @override
  Future<void> updateLanguagePreference(String languageCode) async {
    final op = _currentOperator;
    if (op != null) {
      _currentOperator = OperatorProfile(
        id: op.id,
        role: op.role,
        fullName: op.fullName,
        phone: op.phone,
        preferredLanguage: languageCode,
      );
    }
  }

  @override
  Future<void> startJob({
    required String jobId,
    required double startMeterReading,
    required DateTime startedAt,
    required String clientRequestId,
  }) async {
    if (_handledRequestIds.contains(clientRequestId)) return;
    final job = _requireOwnedJob(jobId);
    if (_withAvailability(job).equipment
        .any((m) => m.status == 'unavailable' || m.status == 'maintenance')) {
      throw const OperatorException('Machine unavailable. Contact dispatch.');
    }
    if (job.status != 'assigned') {
      throw OperatorException(
        'Job cannot be started from status "${job.status}".',
      );
    }
    final primary = job.primaryMachine;
    if (primary.meterUnit == 'hours' &&
        startMeterReading < primary.lastMeterReading) {
      throw OperatorException(
        'Start reading ($startMeterReading) cannot be less than latest known reading (${primary.lastMeterReading}).',
      );
    }

    final rounded = _round2(startMeterReading);
    final updatedEquip = job.equipment
        .map(
          (m) => m.id == primary.id
              ? m.copyWith(lastMeterReading: rounded, status: 'in_use')
              : m,
        )
        .toList();

    await _saveDemoJob(
      job.copyWith(
        status: 'in_progress',
        equipment: updatedEquip,
        workLog: WorkLog(
          startMeterReading: rounded,
          startedAt: startedAt,
          billingUnitSnapshot: job.billingUnit,
        ),
      ),
      clientRequestId,
    );
  }

  @override
  Future<void> logDowntime({
    required String jobId,
    String? machineId,
    required String reason,
    required int durationMinutes,
    required DateTime startedAt,
    String? notes,
    required String clientRequestId,
  }) async {
    final job = _requireOwnedJob(jobId);
    if (job.status != 'in_progress') {
      throw const OperatorException('Only In Progress jobs accept logs.');
    }
    if (machineId != null && !job.equipment.any((m) => m.id == machineId)) {
      throw const OperatorException('Invalid machine for this job.');
    }
    if (_handledRequestIds.contains(clientRequestId)) return;
    if (reason.trim().isEmpty || durationMinutes <= 0) {
      throw const OperatorException(
        'Duration must be greater than zero minutes.',
      );
    }
    final log = DowntimeLog(
      id: _uuid.v4(),
      jobId: jobId,
      machineId: machineId,
      reason: reason.trim(),
      durationMinutes: durationMinutes,
      startedAt: startedAt,
      notes: notes?.trim().isEmpty ?? true ? null : notes!.trim(),
    );
    final list = [log, ...job.downtimeLogs];
    final total = list.fold<int>(0, (s, e) => s + e.durationMinutes);
    final work = job.workLog;
    await _saveDemoJob(
      job.copyWith(
        downtimeLogs: list,
        workLog: work == null
            ? null
            : WorkLog(
                startMeterReading: work.startMeterReading,
                startedAt: work.startedAt,
                endMeterReading: work.endMeterReading,
                endedAt: work.endedAt,
                actualAcres: work.actualAcres,
                workNotes: work.workNotes,
                completionPhotoPath: work.completionPhotoPath,
                meterHours: work.meterHours,
                totalDowntimeMinutes: total,
                billingUnitSnapshot: work.billingUnitSnapshot,
                currentRevisionVersion: work.currentRevisionVersion,
              ),
      ),
      clientRequestId,
    );
  }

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
    final job = _requireOwnedJob(jobId);
    if (job.status != 'in_progress') {
      throw const OperatorException('Only In Progress jobs accept logs.');
    }
    if (!job.equipment.any((m) => m.id == machineId && m.acceptsDiesel)) {
      throw const OperatorException('Invalid machine for this job.');
    }
    if (_handledRequestIds.contains(clientRequestId)) return;
    if (!litres.isFinite ||
        litres <= 0 ||
        litres >= 100000000 ||
        litres != _round2(litres)) {
      throw const OperatorException(
        'Fuel quantity must be greater than zero litres.',
      );
    }
    final log = FuelLog(
      id: _uuid.v4(),
      jobId: jobId,
      machineId: machineId,
      litres: _round2(litres),
      filledAt: filledAt,
      costInr: costInr == null ? null : _round2(costInr),
      note: note?.trim().isEmpty ?? true ? null : note!.trim(),
    );
    await _saveDemoJob(
      job.copyWith(fuelLogs: [log, ...job.fuelLogs]),
      clientRequestId,
    );
  }

  @override
  Future<String> uploadFieldPhoto({
    required String jobId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    if (simulateNextUploadFailure) {
      simulateNextUploadFailure = false;
      throw const OperatorException(
        'Network interrupted while uploading photo.',
      );
    }
    final op = _requireOwnedJob(jobId).operatorId;
    final path = '$op/$jobId/${_uuid.v4()}';
    final file = _photoFile(path);
    if (file == null) {
      localPhotoBytes[path] = bytes;
    } else {
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
    }
    return path;
  }

  @override
  Future<String?> getSignedPhotoUrl(String storagePath) async => null;

  @override
  Future<WorkRevision> submitJobForConfirmation({
    required String jobId,
    DateTime? endedAt,
    int? expectedVersion,
    required double endMeterReading,
    required double actualAcres,
    String? workNotes,
    required String completionPhotoPath,
    required String clientRequestId,
  }) async {
    final job = _requireOwnedJob(jobId);
    if (job.latestRevision?.requestId == clientRequestId &&
        job.status == 'awaiting_farmer_confirmation') {
      return job.latestRevision!;
    }
    final work = job.workLog;
    if (work == null) {
      throw const OperatorException(
        'Start the job before submitting completion.',
      );
    }
    if (job.status != 'in_progress' ||
        (expectedVersion != null &&
            expectedVersion != work.currentRevisionVersion)) {
      throw const OperatorException('Work changed. Reopen the job.');
    }
    final end = endedAt ?? work.endedAt ?? DateTime.now();
    if (end.isBefore(work.startedAt) ||
        end.isAfter(DateTime.now().add(const Duration(minutes: 1)))) {
      throw const OperatorException('End time must be between start and now.');
    }
    if ([
      endMeterReading,
      actualAcres,
    ].any((v) => !v.isFinite || v >= 100000000 || v != _round2(v))) {
      throw const OperatorException(
        'Enter valid values with up to two decimals.',
      );
    }
    if (endMeterReading < work.startMeterReading) {
      throw OperatorException(
        'End reading ($endMeterReading) cannot be less than start reading (${work.startMeterReading}).',
      );
    }
    if (actualAcres <= 0) {
      throw const OperatorException('Actual acres must be greater than zero.');
    }
    if (!completionPhotoPath.startsWith('${job.operatorId}/$jobId/') ||
        await readPhoto(completionPhotoPath) == null) {
      throw const OperatorException(
        'Please attach a photo of the completed field.',
      );
    }

    final roundedEnd = _round2(endMeterReading);
    final roundedAcres = _round2(actualAcres);
    final meterHours = _round2(roundedEnd - work.startMeterReading);
    final totalDowntime = job.totalDowntimeMinutes;
    final nextVersion =
        (job.revisions.isEmpty ? 0 : job.revisions.first.revisionVersion) + 1;

    if (_jobs[jobId] != job) {
      throw const OperatorException('Reopen the updated job.');
    }
    final rev = WorkRevision(
      startedAt: work.startedAt,
      endedAt: end,
      requestId: clientRequestId,
      serviceName: job.serviceName,
      serviceNameHi: job.serviceNameHi,
      meterMachineId: work.meterMachineId ?? job.primaryMachine.id,
      id: _uuid.v4(),
      jobId: jobId,
      revisionVersion: nextVersion,
      startMeterReading: work.startMeterReading,
      endMeterReading: roundedEnd,
      meterHours: meterHours,
      totalDowntimeMinutes: totalDowntime,
      actualAcres: roundedAcres,
      workNotes: workNotes?.trim().isEmpty ?? true ? null : workNotes!.trim(),
      completionPhotoPath: completionPhotoPath,
      billingUnitSnapshot: work.billingUnitSnapshot,
      submittedAt: DateTime.now(),
    );

    final updatedEquip = job.equipment
        .map(
          (m) => m.isPrimary && roundedEnd > m.lastMeterReading
              ? m.copyWith(lastMeterReading: roundedEnd)
              : m,
        )
        .toList();

    await _saveDemoJob(
      job.copyWith(
        status: 'awaiting_farmer_confirmation',
        equipment: updatedEquip,
        workLog: WorkLog(
          startMeterReading: work.startMeterReading,
          startedAt: work.startedAt,
          endMeterReading: roundedEnd,
          endedAt: end,
          meterMachineId: rev.meterMachineId,
          actualAcres: roundedAcres,
          workNotes: rev.workNotes,
          completionPhotoPath: completionPhotoPath,
          meterHours: meterHours,
          totalDowntimeMinutes: totalDowntime,
          billingUnitSnapshot: job.billingUnit,
          currentRevisionVersion: nextVersion,
        ),
        revisions: [rev, ...job.revisions],
      ),
      clientRequestId,
    );
    return rev;
  }

  @override
  Future<void> recordFarmerConfirmation({
    required String jobId,
    required String revisionId,
    required String decision,
    String? correctionNote,
    required String clientRequestId,
  }) async {
    final job = _requireOwnedJob(jobId);
    if (job.confirmations.any(
      (c) => c.revisionId == revisionId && c.decision == decision,
    )) {
      return;
    }
    if (job.status != 'awaiting_farmer_confirmation' ||
        job.latestRevision?.id != revisionId ||
        !['confirmed', 'correction_requested'].contains(decision) ||
        (decision == 'correction_requested' &&
            (correctionNote ?? '').trim().isEmpty)) {
      throw const OperatorException(
        'Check the review version and correction reason.',
      );
    }
    final rev = job.revisions.firstWhere(
      (r) => r.id == revisionId,
      orElse: () => throw const OperatorException('Work revision not found.'),
    );
    final conf = ConfirmationRecord(
      id: _uuid.v4(),
      jobId: jobId,
      revisionId: rev.id,
      revisionVersion: rev.revisionVersion,
      decision: decision,
      correctionNote: correctionNote?.trim().isEmpty ?? true
          ? null
          : correctionNote!.trim(),
      confirmedAt: DateTime.now(),
    );

    final isConfirmed = decision == 'confirmed';
    final updatedEquip = isConfirmed
        ? job.equipment
              .map(
                (m) =>
                    m.status == 'in_use' ? m.copyWith(status: 'available') : m,
              )
              .toList()
        : job.equipment;

    await _saveDemoJob(
      job.copyWith(
        status: isConfirmed ? 'completed' : 'in_progress',
        equipment: updatedEquip,
        confirmations: [conf, ...job.confirmations],
      ),
      clientRequestId,
    );
  }

  @override
  Future<BreakdownReport> reportBreakdown({
    required String jobId,
    required String machineId,
    double? meterReading,
    String? progressNotes,
    double? acresCompleted,
    required String description,
    String? photoPath,
    required bool canContinue,
    required String clientRequestId,
  }) async {
    final job = _requireOwnedJob(jobId);
    final prior = job.breakdowns
        .where((b) => b.requestId == clientRequestId)
        .firstOrNull;
    if (prior != null) return prior;
    final machine = job.equipment.where((m) => m.id == machineId).firstOrNull;
    if (job.status != 'in_progress' ||
        job.workLog == null ||
        machine == null ||
        description.trim().isEmpty) {
      throw const OperatorException(
        'Check the active assignment, machine and issue.',
      );
    }
    bool invalid(double v) =>
        !v.isFinite || v < 0 || v >= 100000000 || _round2(v) != v;
    if ((machine.meterUnit == 'hours') != (meterReading != null) ||
        (meterReading != null &&
            (invalid(meterReading) ||
                meterReading < machine.lastMeterReading)) ||
        (acresCompleted != null && invalid(acresCompleted))) {
      throw const OperatorException(
        'Check the current reading and acres completed.',
      );
    }
    if (photoPath != null &&
        (!photoPath.startsWith('${job.operatorId}/$jobId/') ||
            await readPhoto(photoPath) == null)) {
      throw const OperatorException('Select a photo for this job.');
    }
    if (_jobs[jobId] != job) {
      throw const OperatorException('Job changed. Refresh before reporting.');
    }
    final jobPaused = !canContinue;
    final report = BreakdownReport(
      id: _uuid.v4(),
      jobId: jobId,
      machineId: machineId,
      meterReading: meterReading,
      requestId: clientRequestId,
      progressNotes: progressNotes,
      acresCompleted: acresCompleted,
      alertStatus: 'pending',
      machineLabel: '${machine.machineCode} · ${machine.name}',
      description: description.trim(),
      photoPath: photoPath,
      canContinue: canContinue,
      jobPaused: jobPaused,
      status: 'reported',
      reportedAt: DateTime.now(),
    );

    await _saveDemoJob(
      job.copyWith(
        status: jobPaused ? 'paused' : job.status,
        pausedReason: jobPaused ? description.trim() : job.pausedReason,
        breakdowns: [report, ...job.breakdowns],
      ),
      clientRequestId,
    );
    return report;
  }

  @override
  Future<void> simulateStaffClearance(String jobId) async {
    final job = _requireOwnedJob(jobId);
    if (job.status != 'paused') return;
    final reports = job.breakdowns
        .map(
          (b) => b.jobPaused && b.status != 'resolved'
              ? BreakdownReport.fromMap({
                  ...b.toMap(),
                  'status': 'resolved',
                  'staff_resolution_note': 'Workshop cleared the issue (demo).',
                })
              : b,
        )
        .toList();
    await _saveDemoJob(
      job.copyWith(
        status: 'in_progress',
        pausedReason: '',
        breakdowns: reports,
      ),
      _uuid.v4(),
    );
  }

  double _round2(double v) => double.parse(v.toStringAsFixed(2));
}
