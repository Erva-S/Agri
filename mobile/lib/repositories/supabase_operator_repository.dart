import 'dart:typed_data';

import 'package:uuid/uuid.dart';
import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../models/operator_models.dart';
import 'operator_repository.dart';

/// Production/dev Supabase implementation backed by Auth, Postgres RLS,
/// idempotent RPC functions, and private Storage (`field-photos`).
class SupabaseOperatorRepository implements OperatorRepository {
  SupabaseOperatorRepository(this._client);

  final SupabaseClient _client;

  static const String _jobSelect = '''
    id, job_code, operator_id, scheduled_start, scheduled_end,
    billing_unit, status, paused_reason, staff_note,
    farmers ( id, full_name, phone, village ),
    fields ( id, name, village, area_acres, crop, landmark ),
    services ( id, code, name, name_hi, billing_unit ),
    job_equipment (
      machine_id, role_label, is_primary,
      machines ( id, machine_code, name, category, make_model, registration_no, last_meter_reading, meter_unit, status )
    ),
    job_work_logs (meter_machine_id,
      start_meter_reading, started_at, end_meter_reading, ended_at,
      actual_acres, work_notes, completion_photo_path, meter_hours,
      total_downtime_minutes, billing_unit_snapshot, current_revision_version
    ),
    job_downtime_logs ( id, job_id, machine_id, reason, duration_minutes, started_at, notes ),
    job_fuel_logs ( id, job_id, machine_id, litres, filled_at, cost_inr, note ),
    job_work_revisions (started_at, ended_at, service_name, service_name_hi, meter_machine_id, client_request_id,
      id, job_id, revision_version, start_meter_reading, end_meter_reading,
      meter_hours, total_downtime_minutes, actual_acres, work_notes,
      completion_photo_path, billing_unit_snapshot, submitted_at
    ),
    job_confirmations ( id, job_id, revision_id, revision_version, decision, correction_note, confirmed_at ),
    machine_breakdowns ( machine_label, progress_notes, acres_completed, client_request_id, mechanic_alerts ( delivery_status ), id, job_id, machine_id, meter_reading, description, photo_path, can_continue, job_paused, status, staff_resolution_note, reported_at )
  ''';

  @override
  bool get isLiveBackend => true;

  @override
  Future<OperatorProfile?> currentOperator() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    try {
      final row = await _client
          .from('profiles')
          .select('id, role, full_name, phone, preferred_language, is_active')
          .eq('id', user.id)
          .maybeSingle();
      if (row == null) return null;
      if (row['role'] != 'operator' || row['is_active'] != true) {
        return null;
      }
      return OperatorProfile.fromMap(row);
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  @override
  Future<OperatorProfile> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final raw = email.trim();
      final resolvedEmail = raw.contains('@') ? raw : '$raw@dhartiagri.local';
      final res = await _client.auth.signInWithPassword(
        email: resolvedEmail,
        password: password,
      );
      if (res.user == null) {
        throw const OperatorException('Sign-in failed. Check credentials.');
      }
      final profile = await currentOperator();
      if (profile == null) {
        await _client.auth.signOut();
        throw const OperatorException(
          'This account is not an active operator account.',
          isPermissionDenied: true,
        );
      }
      return profile;
    } on AuthException catch (e) {
      throw OperatorException(e.message);
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  @override
  Future<String?> exportBiometricCredential() async =>
      _client.auth.currentSession?.refreshToken;

  @override
  Future<OperatorProfile> restoreBiometricCredential(String credential) async {
    final token = credential.trim();
    if (token.isEmpty) {
      throw const OperatorException(
        'Stored credential expired or revoked. Please re-enroll this device.',
        isPermissionDenied: true,
      );
    }
    try {
      final res = await _client.auth.setSession(token);
      if (res.user == null || res.session == null) {
        throw const OperatorException(
          'Session expired or revoked. Please re-enroll this device.',
          isPermissionDenied: true,
        );
      }
      final profile = await currentOperator();
      if (profile == null) {
        await _client.auth.signOut();
        throw const OperatorException(
          'Access denied: account is not an active operator.',
          isPermissionDenied: true,
        );
      }
      return profile;
    } on AuthException catch (e) {
      throw OperatorException(e.message, isPermissionDenied: true);
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  @override
  Future<List<OperatorJob>> fetchJobs() async {
    try {
      final rows = await _client
          .from('jobs')
          .select(_jobSelect)
          .neq('billing_unit', 'per_day')
          .order('scheduled_start', ascending: true);
      return (rows as List<dynamic>)
          .map((e) => OperatorJob.fromSupabaseMap(e as Map<String, dynamic>))
          .toList();
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  @override
  Future<OperatorJob> fetchJobById(String jobId) async {
    try {
      final row = await _client
          .from('jobs')
          .select(_jobSelect)
          .neq('billing_unit', 'per_day')
          .eq('id', jobId)
          .maybeSingle();
      if (row == null) {
        throw const OperatorException(
          'Permission denied or job not found.',
          isPermissionDenied: true,
        );
      }
      return OperatorJob.fromSupabaseMap(row);
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  @override
  Future<void> updateLanguagePreference(String languageCode) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    await _client
        .from('profiles')
        .update({'preferred_language': languageCode})
        .eq('id', uid);
  }

  @override
  Future<void> startJob({
    required String jobId,
    required double startMeterReading,
    required DateTime startedAt,
    required String clientRequestId,
  }) async {
    try {
      final receipt = await _client.rpc(
        'start_job',
        params: {
          'p_job_id': jobId,
          'p_start_meter': startMeterReading,
          'p_started_at': startedAt.toUtc().toIso8601String(),
          'p_client_request_id': clientRequestId,
        },
      );
      if (receipt is! Map ||
          receipt["job_id"] != jobId ||
          receipt["started_at"] == null ||
          receipt["start_meter_reading"] == null) {
        throw const OperatorException(
          "Save not confirmed. Refresh the job or retry.",
        );
      }
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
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
    try {
      final receipt = await _client.rpc(
        'log_downtime',
        params: {
          'p_job_id': jobId,
          'p_machine_id': machineId,
          'p_reason': reason,
          'p_duration_minutes': durationMinutes,
          'p_started_at': startedAt.toUtc().toIso8601String(),
          'p_notes': notes,
          'p_client_request_id': clientRequestId,
        },
      );
      if (receipt is! Map ||
          receipt["job_id"] != jobId ||
          receipt["id"] == null) {
        throw const OperatorException(
          "Save not confirmed. Refresh the job or retry.",
        );
      }
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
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
    try {
      final receipt = await _client.rpc(
        'log_fuel_fill',
        params: {
          'p_job_id': jobId,
          'p_machine_id': machineId,
          'p_litres': litres,
          'p_filled_at': filledAt.toUtc().toIso8601String(),
          'p_cost_inr': costInr,
          'p_note': note,
          'p_client_request_id': clientRequestId,
        },
      );
      if (receipt is! Map ||
          receipt["job_id"] != jobId ||
          receipt["id"] == null ||
          receipt["machine_id"] != machineId) {
        throw const OperatorException(
          "Save not confirmed. Refresh the job or retry.",
        );
      }
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  @override
  Future<String> uploadFieldPhoto({
    required String jobId,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw const OperatorException(
        'Please sign in first.',
        isPermissionDenied: true,
      );
    }
    final type = lookupMimeType('', headerBytes: bytes);
    if (!const ['image/jpeg', 'image/png', 'image/webp'].contains(type)) {
      throw const OperatorException('Choose a JPEG, PNG or WebP field photo.');
    }
    final objectPath =
        '$uid/$jobId/${const Uuid().v4()}.${extensionFromMime(type!)}';
    try {
      await _client.storage
          .from(AppConfig.fieldPhotosBucket)
          .uploadBinary(
            objectPath,
            bytes,
            fileOptions: FileOptions(contentType: type, upsert: false),
          );
      return objectPath;
    } on StorageException {
      throw const OperatorException(
        'Photo upload failed. Check your access and image size, then retry.',
      );
    } on Exception {
      throw const OperatorException(
        'Upload interrupted. Check your connection and retry.',
      );
    }
  }

  @override
  Future<String?> getSignedPhotoUrl(String storagePath) async {
    if (storagePath.isEmpty) return null;
    try {
      return await _client.storage
          .from(AppConfig.fieldPhotosBucket)
          .createSignedUrl(storagePath, 3600);
    } catch (_) {
      return null;
    }
  }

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
    try {
      final response = await _client.rpc(
        'submit_job_for_confirmation',
        params: {
          'p_job_id': jobId,
          'p_end_meter': endMeterReading,
          'p_ended_at': endedAt?.toUtc().toIso8601String(),
          'p_expected_version': expectedVersion ?? 0,
          'p_actual_acres': actualAcres,
          'p_work_notes': workNotes,
          'p_completion_photo_path': completionPhotoPath,
          'p_client_request_id': clientRequestId,
        },
      );
      final job = await fetchJobById(jobId);
      final rev = job.latestRevision;
      if (rev == null ||
          rev.id != response['revision_id'] ||
          job.status != 'awaiting_farmer_confirmation') {
        throw const OperatorException('Revision could not be loaded.');
      }
      return rev;
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  @override
  Future<void> recordFarmerConfirmation({
    required String jobId,
    required String revisionId,
    required String decision,
    String? correctionNote,
    required String clientRequestId,
  }) async {
    try {
      final receipt = await _client.rpc(
        'record_farmer_confirmation',
        params: {
          'p_job_id': jobId,
          'p_revision_id': revisionId,
          'p_decision': decision,
          'p_correction_note': correctionNote,
          'p_client_request_id': clientRequestId,
        },
      );
      if (receipt is! Map ||
          receipt["job_id"] != jobId ||
          receipt["confirmation_id"] == null ||
          receipt["decision"] != decision ||
          receipt["status"] !=
              (decision == "confirmed" ? "completed" : "in_progress")) {
        throw const OperatorException(
          "Save not confirmed. Refresh the job or retry.",
        );
      }
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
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
    try {
      final result = await _client.rpc(
        'report_breakdown',
        params: {
          'p_job_id': jobId,
          'p_machine_id': machineId,
          'p_meter_reading': meterReading,
          'p_progress_notes': progressNotes,
          'p_acres_completed': acresCompleted,
          'p_description': description,
          'p_photo_path': photoPath,
          'p_can_continue': canContinue,
          'p_client_request_id': clientRequestId,
        },
      );
      final job = await fetchJobById(jobId);
      final report = job.breakdowns
          .where((b) => b.id == result['breakdown_id'])
          .firstOrNull;
      if (report == null) {
        throw const OperatorException('Breakdown record could not be loaded.');
      }
      return report;
    } on PostgrestException catch (e) {
      throw _mapPostgrest(e);
    }
  }

  @override
  Future<void> simulateStaffClearance(String jobId) async {
    throw const OperatorException(
      'In live mode, staff clears or reassigns paused jobs from the admin dashboard.',
    );
  }

  OperatorException _mapPostgrest(PostgrestException e) {
    final denied = e.code == '42501';
    return OperatorException(e.message, isPermissionDenied: denied);
  }
}
