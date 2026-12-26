import 'dart:typed_data';

import '../models/operator_models.dart';

class OperatorException implements Exception {
  final String message;
  final bool isPermissionDenied;

  const OperatorException(this.message, {this.isPermissionDenied = false});

  @override
  String toString() => message;
}

/// Shared interface implemented by both [SeededOperatorRepository] and
/// [SupabaseOperatorRepository] so UI code never depends on a single backend.
abstract class OperatorRepository {
  bool get isLiveBackend;

  Future<OperatorProfile?> currentOperator();

  Future<OperatorProfile> signIn({
    required String email,
    required String password,
  });

  /// Returns the current backend-issued credential (e.g. Supabase refresh
  /// token) to be bound inside biometric-protected secure storage.
  Future<String?> exportBiometricCredential();

  /// Restores and validates an operator session from a biometric-unlocked
  /// credential. Must verify role and active status with the backend.
  Future<OperatorProfile> restoreBiometricCredential(String credential);

  Future<void> signOut();

  Future<List<OperatorJob>> fetchJobs();

  Future<OperatorJob> fetchJobById(String jobId);

  Future<void> updateLanguagePreference(String languageCode);

  Future<void> startJob({
    required String jobId,
    required double startMeterReading,
    required DateTime startedAt,
    required String clientRequestId,
  });

  Future<void> logDowntime({
    required String jobId,
    String? machineId,
    required String reason,
    required int durationMinutes,
    required DateTime startedAt,
    String? notes,
    required String clientRequestId,
  });

  Future<void> logFuelFill({
    required String jobId,
    required String machineId,
    required double litres,
    required DateTime filledAt,
    double? costInr,
    String? note,
    required String clientRequestId,
  });

  /// Uploads a completion or breakdown photo to private storage and returns
  /// the storage object path.
  Future<String> uploadFieldPhoto({
    required String jobId,
    required Uint8List bytes,
    required String fileName,
  });

  /// Returns a temporary signed URL for a private photo path (null if unavailable).
  Future<String?> getSignedPhotoUrl(String storagePath);

  Future<WorkRevision> submitJobForConfirmation({
    required String jobId,
    DateTime? endedAt,
    int? expectedVersion,
    required double endMeterReading,
    required double actualAcres,
    String? workNotes,
    required String completionPhotoPath,
    required String clientRequestId,
  });

  Future<void> recordFarmerConfirmation({
    required String jobId,
    required String revisionId,
    required String decision, // 'confirmed' | 'correction_requested'
    String? correctionNote,
    required String clientRequestId,
  });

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
  });

  /// Demo-only helper to show how the UI updates when staff clears or
  /// reassigns a paused breakdown job. No-op / unsupported in live mode.
  Future<void> simulateStaffClearance(String jobId);
}
