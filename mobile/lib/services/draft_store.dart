import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persisted farmer sign-in session (Aadhaar digits are intentionally never stored).
class FarmerSession {
  final String name;
  final String village;
  final String phone;
  final String language;
  final bool verified;
  final String? sessionToken;

  const FarmerSession({
    required this.name,
    required this.village,
    required this.phone,
    this.language = 'en',
    required this.verified,
    this.sessionToken,
  });

  /// Explicit label for manual sign-in without phone/OTP verification.
  bool get unverified => !verified;

  Map<String, dynamic> toMap() => {
    'name': name,
    'village': village,
    'phone': phone,
    'language': language,
    'verified': verified,
    if (sessionToken != null) 'session_token': sessionToken,
  };

  factory FarmerSession.fromMap(Map<String, dynamic> map) {
    return FarmerSession(
      name: (map['name'] as String?) ?? '',
      village: (map['village'] as String?) ?? '',
      phone: (map['phone'] as String?) ?? '',
      language: (map['language'] as String?) ?? 'en',
      verified: (map['verified'] as bool?) ?? false,
      sessionToken: map['session_token'] as String?,
    );
  }
}

/// Persists unsent operator form drafts, language preference, and farmer
/// session locally so connectivity drops and restarts are safe.
class DraftStore {
  static const String _langKey = 'dharti_preferred_language';
  static const String _draftPrefix = 'dharti_draft_';
  static const String _farmerSessionKey = 'dharti_farmer_session_v1';

  Future<String> loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_langKey) ?? 'en';
  }

  Future<void> saveLanguage(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_langKey, code);
  }

  Future<void> saveFarmerSession(FarmerSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_farmerSessionKey, jsonEncode(session.toMap()));
  }

  Future<FarmerSession?> loadFarmerSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_farmerSessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final session = FarmerSession.fromMap(map);
      if (session.name.trim().isEmpty || session.phone.trim().isEmpty) {
        return null;
      }
      return session;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearFarmerSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_farmerSessionKey);
  }

  Future<void> saveDraft(String key, Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('$_draftPrefix$key', jsonEncode(data));
  }

  Future<Map<String, dynamic>?> loadDraft(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_draftPrefix$key');
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearDraft(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_draftPrefix$key');
  }
}
