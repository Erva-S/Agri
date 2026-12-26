/// Domain models for the Dharti Agri Rentals Operator Module.
///
/// Mirrors the shared integration contract in `docs/INTEGRATION_CONTRACT.md`.
library;

class OperatorProfile {
  final String id;
  final String role;
  final String fullName;
  final String? phone;
  final String preferredLanguage;

  const OperatorProfile({
    required this.id,
    required this.role,
    required this.fullName,
    this.phone,
    this.preferredLanguage = 'en',
  });

  factory OperatorProfile.fromMap(Map<String, dynamic> map) {
    return OperatorProfile(
      id: map['id'] as String,
      role: (map['role'] as String?) ?? 'operator',
      fullName: (map['full_name'] as String?) ?? 'Operator',
      phone: map['phone'] as String?,
      preferredLanguage: (map['preferred_language'] as String?) ?? 'en',
    );
  }
}

class MachineInfo {
  final String id;
  final String machineCode;
  final String name;
  final String category;
  final String makeModel;
  final String? registrationNo;
  final double lastMeterReading;
  final String meterUnit; // 'hours' | 'none'
  final String status; // 'available' | 'in_use' | 'unavailable' | 'maintenance'
  final String roleLabel;
  final bool isPrimary;

  const MachineInfo({
    required this.id,
    required this.machineCode,
    required this.name,
    required this.category,
    required this.makeModel,
    this.registrationNo,
    required this.lastMeterReading,
    required this.meterUnit,
    required this.status,
    required this.roleLabel,
    required this.isPrimary,
  });

  bool get acceptsDiesel => category == 'tractor' || category == 'harvester';

  MachineInfo copyWith({double? lastMeterReading, String? status}) {
    return MachineInfo(
      id: id,
      machineCode: machineCode,
      name: name,
      category: category,
      makeModel: makeModel,
      registrationNo: registrationNo,
      lastMeterReading: lastMeterReading ?? this.lastMeterReading,
      meterUnit: meterUnit,
      status: status ?? this.status,
      roleLabel: roleLabel,
      isPrimary: isPrimary,
    );
  }

  factory MachineInfo.fromEquipmentRow(Map<String, dynamic> je) {
    final m = (je['machines'] as Map<String, dynamic>?) ?? {};
    return MachineInfo(
      id: (m['id'] ?? je['machine_id']) as String,
      machineCode: (m['machine_code'] as String?) ?? '',
      name: (m['name'] as String?) ?? 'Machine',
      category: (m['category'] as String?) ?? 'other',
      makeModel: (m['make_model'] as String?) ?? '',
      registrationNo: m['registration_no'] as String?,
      lastMeterReading: _toDouble(m['last_meter_reading']),
      meterUnit: (m['meter_unit'] as String?) ?? 'hours',
      status: (m['status'] as String?) ?? 'available',
      roleLabel: (je['role_label'] as String?) ?? 'Equipment',
      isPrimary: (je['is_primary'] as bool?) ?? false,
    );
  }
}

class WorkLog {
  final String? meterMachineId;
  final double startMeterReading;
  final DateTime startedAt;
  final double? endMeterReading;
  final DateTime? endedAt;
  final double? actualAcres;
  final String? workNotes;
  final String? completionPhotoPath;
  final double? meterHours;
  final int totalDowntimeMinutes;
  final String billingUnitSnapshot;
  final int currentRevisionVersion;

  const WorkLog({
    this.meterMachineId,
    required this.startMeterReading,
    required this.startedAt,
    this.endMeterReading,
    this.endedAt,
    this.actualAcres,
    this.workNotes,
    this.completionPhotoPath,
    this.meterHours,
    this.totalDowntimeMinutes = 0,
    required this.billingUnitSnapshot,
    this.currentRevisionVersion = 0,
  });

  factory WorkLog.fromMap(Map<String, dynamic> map) {
    return WorkLog(
      meterMachineId: map["meter_machine_id"] as String?,
      startMeterReading: _toDouble(map['start_meter_reading']),
      startedAt: DateTime.parse(map['started_at'] as String).toLocal(),
      endMeterReading: map['end_meter_reading'] == null
          ? null
          : _toDouble(map['end_meter_reading']),
      endedAt: map['ended_at'] == null
          ? null
          : DateTime.parse(map['ended_at'] as String).toLocal(),
      actualAcres: map['actual_acres'] == null
          ? null
          : _toDouble(map['actual_acres']),
      workNotes: map['work_notes'] as String?,
      completionPhotoPath: map['completion_photo_path'] as String?,
      meterHours: map['meter_hours'] == null
          ? null
          : _toDouble(map['meter_hours']),
      totalDowntimeMinutes: (map['total_downtime_minutes'] as int?) ?? 0,
      billingUnitSnapshot:
          (map['billing_unit_snapshot'] as String?) ?? 'hourly',
      currentRevisionVersion: (map['current_revision_version'] as int?) ?? 0,
    );
  }
}

class DowntimeLog {
  final String id;
  final String jobId;
  final String? machineId;
  final String reason;
  final int durationMinutes;
  final DateTime startedAt;
  final String? notes;

  const DowntimeLog({
    required this.id,
    required this.jobId,
    this.machineId,
    required this.reason,
    required this.durationMinutes,
    required this.startedAt,
    this.notes,
  });

  factory DowntimeLog.fromMap(Map<String, dynamic> map) {
    return DowntimeLog(
      id: map['id'] as String,
      jobId: map['job_id'] as String,
      machineId: map['machine_id'] as String?,
      reason: (map['reason'] as String?) ?? '',
      durationMinutes: (map['duration_minutes'] as int?) ?? 0,
      startedAt: DateTime.parse(map['started_at'] as String).toLocal(),
      notes: map['notes'] as String?,
    );
  }
}

class FuelLog {
  final String id;
  final String jobId;
  final String machineId;
  final double litres;
  final DateTime filledAt;
  final double? costInr;
  final String? note;

  const FuelLog({
    required this.id,
    required this.jobId,
    required this.machineId,
    required this.litres,
    required this.filledAt,
    this.costInr,
    this.note,
  });

  factory FuelLog.fromMap(Map<String, dynamic> map) {
    return FuelLog(
      id: map['id'] as String,
      jobId: map['job_id'] as String,
      machineId: map['machine_id'] as String,
      litres: _toDouble(map['litres']),
      filledAt: DateTime.parse(map['filled_at'] as String).toLocal(),
      costInr: map['cost_inr'] == null ? null : _toDouble(map['cost_inr']),
      note: map['note'] as String?,
    );
  }
}

class WorkRevision {
  final DateTime? startedAt, endedAt;
  final String? meterMachineId, serviceName, serviceNameHi, requestId;
  Map<String, dynamic> toMap() => {
    'id': id,
    'job_id': jobId,
    'revision_version': revisionVersion,
    'client_request_id': requestId,
    'started_at': startedAt?.toUtc().toIso8601String(),
    'ended_at': endedAt?.toUtc().toIso8601String(),
    'meter_machine_id': meterMachineId,
    'service_name': serviceName,
    'service_name_hi': serviceNameHi,
    'start_meter_reading': startMeterReading,
    'end_meter_reading': endMeterReading,
    'meter_hours': meterHours,
    'total_downtime_minutes': totalDowntimeMinutes,
    'actual_acres': actualAcres,
    'work_notes': workNotes,
    'completion_photo_path': completionPhotoPath,
    'billing_unit_snapshot': billingUnitSnapshot,
    'submitted_at': submittedAt.toUtc().toIso8601String(),
  };
  final String id;
  final String jobId;
  final int revisionVersion;
  final double startMeterReading;
  final double endMeterReading;
  final double meterHours;
  final int totalDowntimeMinutes;
  final double actualAcres;
  final String? workNotes;
  final String completionPhotoPath;
  final String billingUnitSnapshot;
  final DateTime submittedAt;

  const WorkRevision({
    this.startedAt,
    this.endedAt,
    this.meterMachineId,
    this.serviceName,
    this.serviceNameHi,
    this.requestId,
    required this.id,
    required this.jobId,
    required this.revisionVersion,
    required this.startMeterReading,
    required this.endMeterReading,
    required this.meterHours,
    required this.totalDowntimeMinutes,
    required this.actualAcres,
    this.workNotes,
    required this.completionPhotoPath,
    required this.billingUnitSnapshot,
    required this.submittedAt,
  });

  factory WorkRevision.fromMap(Map<String, dynamic> map) {
    return WorkRevision(
      startedAt: DateTime.tryParse(map['started_at'] ?? '')?.toLocal(),
      endedAt: DateTime.tryParse(map['ended_at'] ?? '')?.toLocal(),
      meterMachineId: map['meter_machine_id'],
      serviceName: map['service_name'],
      serviceNameHi: map['service_name_hi'],
      requestId: map['client_request_id'],
      id: map['id'] as String,
      jobId: map['job_id'] as String,
      revisionVersion: (map['revision_version'] as int?) ?? 1,
      startMeterReading: _toDouble(map['start_meter_reading']),
      endMeterReading: _toDouble(map['end_meter_reading']),
      meterHours: _toDouble(map['meter_hours']),
      totalDowntimeMinutes: (map['total_downtime_minutes'] as int?) ?? 0,
      actualAcres: _toDouble(map['actual_acres']),
      workNotes: map['work_notes'] as String?,
      completionPhotoPath: (map['completion_photo_path'] as String?) ?? '',
      billingUnitSnapshot:
          (map['billing_unit_snapshot'] as String?) ?? 'hourly',
      submittedAt: DateTime.parse(map['submitted_at'] as String).toLocal(),
    );
  }
}

class ConfirmationRecord {
  Map<String, dynamic> toMap() => {
    'id': id,
    'job_id': jobId,
    'revision_id': revisionId,
    'revision_version': revisionVersion,
    'decision': decision,
    'correction_note': correctionNote,
    'confirmed_by_channel': 'operator_device',
    'confirmed_at': confirmedAt.toUtc().toIso8601String(),
  };
  final String id;
  final String jobId;
  final String revisionId;
  final int revisionVersion;
  final String decision; // 'confirmed' | 'correction_requested'
  final String? correctionNote;
  final DateTime confirmedAt;

  const ConfirmationRecord({
    required this.id,
    required this.jobId,
    required this.revisionId,
    required this.revisionVersion,
    required this.decision,
    this.correctionNote,
    required this.confirmedAt,
  });

  factory ConfirmationRecord.fromMap(Map<String, dynamic> map) {
    return ConfirmationRecord(
      id: map['id'] as String,
      jobId: map['job_id'] as String,
      revisionId: map['revision_id'] as String,
      revisionVersion: (map['revision_version'] as int?) ?? 1,
      decision: (map['decision'] as String?) ?? 'confirmed',
      correctionNote: map['correction_note'] as String?,
      confirmedAt: DateTime.parse(map['confirmed_at'] as String).toLocal(),
    );
  }
}

class BreakdownReport {
  final String id;
  final String jobId;
  final String machineId;
  final double? meterReading;
  final String? progressNotes, machineLabel, requestId, alertStatus;
  final double? acresCompleted;

  Map<String, dynamic> toMap() => {
    'id': id,
    'job_id': jobId,
    'machine_id': machineId,
    'machine_label': machineLabel,
    'meter_reading': meterReading,
    'description': description,
    'photo_path': photoPath,
    'progress_notes': progressNotes,
    'acres_completed': acresCompleted,
    'can_continue': canContinue,
    'job_paused': jobPaused,
    'status': status,
    'staff_resolution_note': staffResolutionNote,
    'reported_at': reportedAt.toUtc().toIso8601String(),
    'client_request_id': requestId,
    'mechanic_alerts': {'delivery_status': alertStatus},
  };
  final String description;
  final String? photoPath;
  final bool canContinue;
  final bool jobPaused;
  final String status;
  final String? staffResolutionNote;
  final DateTime reportedAt;

  const BreakdownReport({
    required this.id,
    required this.jobId,
    required this.machineId,
    this.meterReading,
    this.progressNotes,
    this.machineLabel,
    this.requestId,
    this.alertStatus,
    this.acresCompleted,
    required this.description,
    this.photoPath,
    required this.canContinue,
    required this.jobPaused,
    required this.status,
    this.staffResolutionNote,
    required this.reportedAt,
  });

  factory BreakdownReport.fromMap(Map<String, dynamic> map) {
    return BreakdownReport(
      id: map['id'] as String,
      jobId: map['job_id'] as String,
      machineId: map['machine_id'] as String,
      meterReading: map['meter_reading'] == null
          ? null
          : _toDouble(map['meter_reading']),
      machineLabel: map['machine_label'],
      requestId: map['client_request_id'],
      progressNotes: map['progress_notes'],
      acresCompleted: map['acres_completed'] == null
          ? null
          : _toDouble(map['acres_completed']),
      alertStatus: map['mechanic_alerts']?['delivery_status'],
      description: (map['description'] as String?) ?? '',
      photoPath: map['photo_path'] as String?,
      canContinue: (map['can_continue'] as bool?) ?? false,
      jobPaused: (map['job_paused'] as bool?) ?? false,
      status: (map['status'] as String?) ?? 'reported',
      staffResolutionNote: map['staff_resolution_note'] as String?,
      reportedAt: DateTime.parse(map['reported_at'] as String).toLocal(),
    );
  }
}

class OperatorJob {
  final String id;
  final String jobCode;
  final String operatorId;
  final String farmerName;
  final String farmerPhone;
  final String village;
  final String fieldName;
  final double savedAreaAcres;
  final String crop;
  final String? landmark;
  final String serviceCode;
  final String serviceName;
  final String serviceNameHi;
  final String billingUnit; // 'hourly' | 'per_acre'
  final DateTime scheduledStart;
  final DateTime scheduledEnd;
  final String status;
  final String? pausedReason;
  final String? staffNote;
  final List<MachineInfo> equipment;
  final WorkLog? workLog;
  final List<DowntimeLog> downtimeLogs;
  final List<FuelLog> fuelLogs;
  final List<WorkRevision> revisions;
  final List<ConfirmationRecord> confirmations;
  final List<BreakdownReport> breakdowns;

  const OperatorJob({
    required this.id,
    required this.jobCode,
    required this.operatorId,
    required this.farmerName,
    required this.farmerPhone,
    required this.village,
    required this.fieldName,
    required this.savedAreaAcres,
    required this.crop,
    this.landmark,
    required this.serviceCode,
    required this.serviceName,
    required this.serviceNameHi,
    required this.billingUnit,
    required this.scheduledStart,
    required this.scheduledEnd,
    required this.status,
    this.pausedReason,
    this.staffNote,
    required this.equipment,
    this.workLog,
    this.downtimeLogs = const [],
    this.fuelLogs = const [],
    this.revisions = const [],
    this.confirmations = const [],
    this.breakdowns = const [],
  });

  // Match start_job even if dispatch omitted a primary or returned unordered rows.
  MachineInfo? get hourMeter {
    final meters = equipment.where((m) => m.meterUnit == 'hours').toList()
      ..sort(
        (a, b) => a.isPrimary == b.isPrimary
            ? a.id.compareTo(b.id)
            : a.isPrimary
            ? -1
            : 1,
      );
    return meters.firstOrNull;
  }

  MachineInfo get primaryMachine {
    for (final m in equipment) {
      if (m.isPrimary) return m;
    }
    return equipment.first;
  }

  WorkRevision? get latestRevision =>
      revisions.isEmpty ? null : revisions.first;

  int get totalDowntimeMinutes =>
      downtimeLogs.fold(0, (sum, d) => sum + d.durationMinutes);

  double get totalFuelLitres => fuelLogs.fold(0.0, (sum, f) => sum + f.litres);

  String serviceDisplay(bool isHindi) => isHindi ? serviceNameHi : serviceName;

  bool get isToday {
    final now = DateTime.now();
    return scheduledStart.year == now.year &&
        scheduledStart.month == now.month &&
        scheduledStart.day == now.day;
  }

  bool get isUpcoming {
    final now = DateTime.now();
    final startOfTomorrow = DateTime(now.year, now.month, now.day + 1);
    return status != 'completed' && !scheduledStart.isBefore(startOfTomorrow);
  }

  bool get isCompleted => status == 'completed';

  OperatorJob copyWith({
    String? status,
    String? pausedReason,
    String? staffNote,
    List<MachineInfo>? equipment,
    WorkLog? workLog,
    List<DowntimeLog>? downtimeLogs,
    List<FuelLog>? fuelLogs,
    List<WorkRevision>? revisions,
    List<ConfirmationRecord>? confirmations,
    List<BreakdownReport>? breakdowns,
  }) {
    return OperatorJob(
      id: id,
      jobCode: jobCode,
      operatorId: operatorId,
      farmerName: farmerName,
      farmerPhone: farmerPhone,
      village: village,
      fieldName: fieldName,
      savedAreaAcres: savedAreaAcres,
      crop: crop,
      landmark: landmark,
      serviceCode: serviceCode,
      serviceName: serviceName,
      serviceNameHi: serviceNameHi,
      billingUnit: billingUnit,
      scheduledStart: scheduledStart,
      scheduledEnd: scheduledEnd,
      status: status ?? this.status,
      pausedReason: pausedReason ?? this.pausedReason,
      staffNote: staffNote ?? this.staffNote,
      equipment: equipment ?? this.equipment,
      workLog: workLog ?? this.workLog,
      downtimeLogs: downtimeLogs ?? this.downtimeLogs,
      fuelLogs: fuelLogs ?? this.fuelLogs,
      revisions: revisions ?? this.revisions,
      confirmations: confirmations ?? this.confirmations,
      breakdowns: breakdowns ?? this.breakdowns,
    );
  }

  factory OperatorJob.fromSupabaseMap(Map<String, dynamic> map) {
    final farmer = (map['farmers'] as Map<String, dynamic>?) ?? {};
    final field = (map['fields'] as Map<String, dynamic>?) ?? {};
    final service = (map['services'] as Map<String, dynamic>?) ?? {};
    final equipList = ((map['job_equipment'] as List<dynamic>?) ?? [])
        .map((e) => MachineInfo.fromEquipmentRow(e as Map<String, dynamic>))
        .toList();

    final rawWork = map['job_work_logs'];
    WorkLog? workLog;
    if (rawWork is Map<String, dynamic>) {
      workLog = WorkLog.fromMap(rawWork);
    } else if (rawWork is List && rawWork.isNotEmpty) {
      workLog = WorkLog.fromMap(rawWork.first as Map<String, dynamic>);
    }

    final downtimeLogs =
        ((map['job_downtime_logs'] as List<dynamic>?) ?? [])
            .map((e) => DowntimeLog.fromMap(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    final fuelLogs =
        ((map['job_fuel_logs'] as List<dynamic>?) ?? [])
            .map((e) => FuelLog.fromMap(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => b.filledAt.compareTo(a.filledAt));

    final revisions =
        ((map['job_work_revisions'] as List<dynamic>?) ?? [])
            .map((e) => WorkRevision.fromMap(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => b.revisionVersion.compareTo(a.revisionVersion));

    final confirmations =
        ((map['job_confirmations'] as List<dynamic>?) ?? [])
            .map((e) => ConfirmationRecord.fromMap(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => b.confirmedAt.compareTo(a.confirmedAt));

    final breakdowns =
        ((map['machine_breakdowns'] as List<dynamic>?) ?? [])
            .map((e) => BreakdownReport.fromMap(e as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => b.reportedAt.compareTo(a.reportedAt));

    return OperatorJob(
      id: map['id'] as String,
      jobCode: (map['job_code'] as String?) ?? '',
      operatorId: (map['operator_id'] as String?) ?? '',
      farmerName: (farmer['full_name'] as String?) ?? 'Farmer',
      farmerPhone: (farmer['phone'] as String?) ?? '',
      village: (field['village'] ?? farmer['village'] ?? '') as String,
      fieldName: (field['name'] as String?) ?? 'Field',
      savedAreaAcres: _toDouble(field['area_acres']),
      crop: (field['crop'] as String?) ?? '',
      landmark: field['landmark'] as String?,
      serviceCode: (service['code'] as String?) ?? '',
      serviceName: (service['name'] as String?) ?? 'Service',
      serviceNameHi:
          (service['name_hi'] as String?) ??
          (service['name'] as String?) ??
          'सेवा',
      billingUnit:
          (map['billing_unit'] as String?) ??
          (service['billing_unit'] as String?) ??
          'hourly',
      scheduledStart: DateTime.parse(map['scheduled_start'] as String)
          .toLocal(),
      scheduledEnd: DateTime.parse(map['scheduled_end'] as String).toLocal(),
      status: (map['status'] as String?) ?? 'assigned',
      pausedReason: map['paused_reason'] as String?,
      staffNote: map['staff_note'] as String?,
      equipment: equipList,
      workLog: workLog,
      downtimeLogs: downtimeLogs,
      fuelLogs: fuelLogs,
      revisions: revisions,
      confirmations: confirmations,
      breakdowns: breakdowns,
    );
  }
}

double _toDouble(dynamic value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0;
}
