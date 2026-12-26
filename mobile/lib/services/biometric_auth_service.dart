import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

enum BiometricStatus {
  success,
  unavailable,
  notEnrolled,
  cancelled,
  lockedOut,
  permanentlyLockedOut,
  noCredential,
  failed,
}

class BiometricCredential {
  final String role; // 'farmer' | 'operator'
  final String accountId;
  final String token;
  final String displayName;

  const BiometricCredential({
    required this.role,
    required this.accountId,
    required this.token,
    required this.displayName,
  });

  Map<String, dynamic> toMap() => {
    'role': role,
    'account_id': accountId,
    'token': token,
    'display_name': displayName,
  };

  factory BiometricCredential.fromMap(Map<String, dynamic> map) =>
      BiometricCredential(
        role: (map['role'] as String?) ?? '',
        accountId: (map['account_id'] as String?) ?? '',
        token: (map['token'] as String?) ?? '',
        displayName: (map['display_name'] as String?) ?? '',
      );
}

class BiometricAuthResult {
  final BiometricStatus status;
  final BiometricCredential? credential;
  final String? detail;

  const BiometricAuthResult({
    required this.status,
    this.credential,
    this.detail,
  });

  bool get isSuccess => status == BiometricStatus.success && credential != null;

  String message({required bool isHindi}) => switch (status) {
    BiometricStatus.success =>
      isHindi ? 'फिंगरप्रिंट सत्यापन सफल' : 'Fingerprint verification succeeded.',
    BiometricStatus.unavailable =>
      isHindi
          ? 'इस फ़ोन पर फिंगरप्रिंट अनलॉक उपलब्ध नहीं है।'
          : 'Fingerprint authentication is not available on this device.',
    BiometricStatus.notEnrolled =>
      isHindi
          ? 'फ़ोन सेटिंग्स में पहले फिंगरप्रिंट सेट करें।'
          : 'No fingerprint is enrolled. Set up a fingerprint in phone Settings first.',
    BiometricStatus.cancelled =>
      isHindi
          ? 'फिंगरप्रिंट सत्यापन रद्द कर दिया गया।'
          : 'Fingerprint authentication was cancelled.',
    BiometricStatus.lockedOut =>
      isHindi
          ? 'बहुत अधिक प्रयास। कुछ देर बाद फिर प्रयास करें।'
          : 'Too many failed attempts. Fingerprint is temporarily locked out.',
    BiometricStatus.permanentlyLockedOut =>
      isHindi
          ? 'फिंगरप्रिंट लॉक हो गया है। फ़ोन सेटिंग्स में अनलॉक करें या रिकवरी का उपयोग करें।'
          : 'Fingerprint is locked out. Unlock in phone Settings or use recovery setup.',
    BiometricStatus.noCredential =>
      isHindi
          ? 'इस फ़ोन पर कोई खाता एनरोल नहीं है। पहले एक बार सेटअप पूरा करें।'
          : 'No verified account is enrolled on this device yet. Complete one-time setup first.',
    BiometricStatus.failed =>
      detail ??
          (isHindi
              ? 'फिंगरप्रिंट सत्यापन विफल रहा। पुनः प्रयास करें।'
              : 'Fingerprint authentication failed. Please try again.'),
  };
}

/// Abstract platform adapter so widget tests can exercise every biometric
/// state without requiring physical fingerprint/face hardware.
abstract class BiometricPlatform {
  Future<bool> canCheckBiometrics();
  Future<List<BiometricType>> getEnrolledBiometrics();
  Future<BiometricStatus> promptBiometric({
    required String reason,
    required bool isHindi,
  });
}

class LocalAuthBiometricPlatform implements BiometricPlatform {
  LocalAuthBiometricPlatform([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> canCheckBiometrics() async {
    try {
      return await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<BiometricType>> getEnrolledBiometrics() async {
    try {
      return await _auth.getAvailableBiometrics();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<BiometricStatus> promptBiometric({
    required String reason,
    required bool isHindi,
  }) async {
    try {
      final supported = await _auth.canCheckBiometrics;
      if (!supported) return BiometricStatus.unavailable;
      final enrolled = await _auth.getAvailableBiometrics();
      final hasFingerprint =
          enrolled.contains(BiometricType.fingerprint) ||
          enrolled.contains(BiometricType.strong);
      if (!hasFingerprint) return BiometricStatus.notEnrolled;

      // Require fingerprint only — never fall back to device PIN/password or face-only unlock.
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
      return ok ? BiometricStatus.success : BiometricStatus.cancelled;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.noBiometricsEnrolled =>
          BiometricStatus.notEnrolled,
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.noCredentialsSet => BiometricStatus.unavailable,
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout => BiometricStatus.cancelled,
        LocalAuthExceptionCode.temporaryLockout => BiometricStatus.lockedOut,
        LocalAuthExceptionCode.biometricLockout =>
          BiometricStatus.permanentlyLockedOut,
        _ => BiometricStatus.failed,
      };
    } catch (_) {
      return BiometricStatus.failed;
    }
  }
}

/// Abstract secure key-value store backed by Android KeyStore / Keychain in
/// production and an in-memory map in tests.
abstract class CredentialStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureCredentialStore implements CredentialStore {
  SecureCredentialStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(
              resetOnError: true,
              keyCipherAlgorithm:
                  KeyCipherAlgorithm.RSA_ECB_OAEPwithSHA_256andMGF1Padding,
              storageCipherAlgorithm: StorageCipherAlgorithm.AES_GCM_NoPadding,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Manages biometric-gated credentials bound to verified Farmer and Operator
/// accounts. Never stores fingerprint images, face scans, or raw passwords.
///
/// A successful biometric prompt NEVER creates a backend session on its own;
/// callers MUST validate the returned token with the backend before granting
/// access to any protected screen.
class BiometricAuthService {
  BiometricAuthService({
    BiometricPlatform? platform,
    CredentialStore? store,
  }) : _platform = platform ?? LocalAuthBiometricPlatform(),
       _store = store ?? SecureCredentialStore();

  static const String _farmerKey = 'dharti_bio_farmer_cred_v1';
  static const String _operatorKey = 'dharti_bio_operator_cred_v1';

  final BiometricPlatform _platform;
  final CredentialStore _store;

  String _keyForRole(String role) =>
      role == 'operator' ? _operatorKey : _farmerKey;

  Future<bool> hasCredential(String role) async {
    final cred = await _readCredential(role);
    return cred != null && cred.token.isNotEmpty;
  }

  Future<String?> enrolledDisplayName(String role) async {
    final cred = await _readCredential(role);
    return cred?.displayName;
  }

  Future<BiometricCredential?> _readCredential(String role) async {
    try {
      final raw = await _store.read(_keyForRole(role));
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final cred = BiometricCredential.fromMap(map);
      if (cred.token.isEmpty || cred.role != role) return null;
      return cred;
    } catch (_) {
      return null;
    }
  }

  /// Requires a live biometric confirmation before binding a backend-verified
  /// credential in platform secure storage.
  Future<BiometricAuthResult> enrollCredential({
    required BiometricCredential credential,
    required bool isHindi,
  }) async {
    final status = await _platform.promptBiometric(
      reason: isHindi
          ? 'इस डिवाइस पर फिंगरप्रिंट लॉगिन सक्षम करें'
          : 'Confirm your fingerprint to enable fingerprint sign-in',
      isHindi: isHindi,
    );
    if (status != BiometricStatus.success) {
      return BiometricAuthResult(status: status);
    }
    await _store.write(
      _keyForRole(credential.role),
      jsonEncode(credential.toMap()),
    );
    return BiometricAuthResult(
      status: BiometricStatus.success,
      credential: credential,
    );
  }

  /// Prompts biometrics and releases the stored backend credential only if
  /// native fingerprint/face verification succeeds.
  Future<BiometricAuthResult> authenticateForRole({
    required String role,
    required bool isHindi,
  }) async {
    final cred = await _readCredential(role);
    if (cred == null) {
      return const BiometricAuthResult(status: BiometricStatus.noCredential);
    }
    final status = await _platform.promptBiometric(
      reason: isHindi
          ? 'धरती रेंटल में साइन इन करने के लिए फिंगरप्रिंट सत्यापित करें'
          : 'Verify your fingerprint to sign in to Dharti Rental',
      isHindi: isHindi,
    );
    if (status != BiometricStatus.success) {
      return BiometricAuthResult(status: status);
    }
    return BiometricAuthResult(
      status: BiometricStatus.success,
      credential: cred,
    );
  }

  Future<void> clearCredential(String role) =>
      _store.delete(_keyForRole(role));
}
