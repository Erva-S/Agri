import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';

class CountryDialCode {
  final String code;
  final String dialCode;

  const CountryDialCode({required this.code, required this.dialCode});
}

class AiCallRequestResult {
  final String sid;
  final String status;
  final String loginToken;

  const AiCallRequestResult({
    required this.sid,
    required this.status,
    required this.loginToken,
  });
}

class AiCallStatusResult {
  final String status; // 'pending' | 'verified' | 'expired'
  final String? name;
  final String? village;
  final String? language;
  final String? phone;

  const AiCallStatusResult({
    required this.status,
    this.name,
    this.village,
    this.language,
    this.phone,
  });
}

class AiCallException implements Exception {
  final String message;
  const AiCallException(this.message);

  @override
  String toString() => message;
}

/// Client for the Node/Express AI-call sign-in endpoints (`/api/countries`,
/// `/api/call`, `/api/call/status`). Never holds Twilio or Sarvam keys.
class AiCallAuthService {
  AiCallAuthService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = (baseUrl ?? AppConfig.backendUrl).replaceAll(
        RegExp(r'/$'),
        '',
      );

  final http.Client _client;
  final String _baseUrl;

  Future<List<CountryDialCode>> fetchCountries() async {
    try {
      final res = await _client
          .get(Uri.parse('$_baseUrl/api/countries'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) {
        return const [CountryDialCode(code: 'IN', dialCode: '91')];
      }
      final list = jsonDecode(res.body) as List<dynamic>;
      final countries = list
          .whereType<List<dynamic>>()
          .where((e) => e.length >= 2)
          .map(
            (e) => CountryDialCode(
              code: e[0].toString(),
              dialCode: e[1].toString(),
            ),
          )
          .toList();
      if (countries.isEmpty) {
        return const [CountryDialCode(code: 'IN', dialCode: '91')];
      }
      countries.sort((a, b) {
        if (a.code == 'IN') return -1;
        if (b.code == 'IN') return 1;
        return a.code.compareTo(b.code);
      });
      return countries;
    } catch (_) {
      return const [CountryDialCode(code: 'IN', dialCode: '91')];
    }
  }

  Future<AiCallRequestResult> requestCall({
    required String phone,
    required bool consent,
    String aadhaarLast4 = '',
  }) async {
    try {
      final res = await _client
          .post(
            Uri.parse('$_baseUrl/api/call'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'phone': phone,
              'consent': consent,
              'aadhaarLast4': aadhaarLast4,
            }),
          )
          .timeout(const Duration(seconds: 15));
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AiCallException(
          (body['error'] as String?) ?? 'Could not start AI call.',
        );
      }
      final token = body['loginToken'] as String?;
      if (token == null || token.isEmpty) {
        throw const AiCallException('Missing login token from server.');
      }
      return AiCallRequestResult(
        sid: (body['sid'] as String?) ?? '',
        status: (body['status'] as String?) ?? 'queued',
        loginToken: token,
      );
    } on AiCallException {
      rethrow;
    } catch (_) {
      throw const AiCallException(
        'Could not confirm your request. Check your connection before retrying.',
      );
    }
  }

  Future<AiCallStatusResult> checkStatus(String loginToken) async {
    final res = await _client
        .get(
          Uri.parse('$_baseUrl/api/call/status'),
          headers: {'x-login-token': loginToken},
        )
        .timeout(const Duration(seconds: 6));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 429) {
      throw AiCallException(
        (body['error'] as String?) ?? 'Too many status checks.',
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AiCallException(
        (body['error'] as String?) ?? 'Unable to check call status.',
      );
    }
    return AiCallStatusResult(
      status: (body['status'] as String?) ?? 'pending',
      name: body['name'] as String?,
      village: body['village'] as String?,
      language: body['language'] as String?,
      phone: body['phone'] as String?,
    );
  }
}
