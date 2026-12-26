import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Persists unsent operator form drafts and language preference locally
/// so connectivity drops do not wipe out field entries.
class DraftStore {
  static const String _langKey = 'dharti_preferred_language';
  static const String _draftPrefix = 'dharti_draft_';

  Future<String> loadLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_langKey) ?? 'en';
  }

  Future<void> saveLanguage(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_langKey, code);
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
