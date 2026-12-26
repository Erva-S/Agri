import 'dart:async';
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
  final String? sessionToken;

  const AiCallStatusResult({
    required this.status,
    this.name,
    this.village,
    this.language,
    this.phone,
    this.sessionToken,
  });
}

class FarmerFieldModel {
  final String id;
  final String name;
  final String village;
  final double areaAcres;
  final String crop;

  const FarmerFieldModel({
    required this.id,
    required this.name,
    required this.village,
    required this.areaAcres,
    required this.crop,
  });

  factory FarmerFieldModel.fromMap(Map<String, dynamic> map) {
    return FarmerFieldModel(
      id: map['id'] as String,
      name: (map['name'] as String?) ?? '',
      village: (map['village'] as String?) ?? '',
      areaAcres: (map['area_acres'] as num?)?.toDouble() ?? 0,
      crop: (map['crop'] as String?) ?? '',
    );
  }
}

class FarmerBookingModel {
  final String id;
  final String bookingCode;
  final String status;
  final String billingUnit;
  final DateTime requestedSlotStart;
  final DateTime requestedSlotEnd;
  final String paymentMethod;
  final double? totalPayableInr;
  final String serviceCode;
  final String serviceName;
  final String fieldName;
  final String village;
  final double areaAcres;
  final String crop;

  const FarmerBookingModel({
    required this.id,
    required this.bookingCode,
    required this.status,
    required this.billingUnit,
    required this.requestedSlotStart,
    required this.requestedSlotEnd,
    required this.paymentMethod,
    this.totalPayableInr,
    required this.serviceCode,
    required this.serviceName,
    required this.fieldName,
    required this.village,
    required this.areaAcres,
    required this.crop,
  });

  factory FarmerBookingModel.fromMap(Map<String, dynamic> map) {
    final svc = (map['services'] as Map<String, dynamic>?) ?? {};
    final fld = (map['fields'] as Map<String, dynamic>?) ?? {};
    return FarmerBookingModel(
      id: map['id'] as String,
      bookingCode: (map['booking_code'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'requested',
      billingUnit: (map['billing_unit'] as String?) ?? 'hourly',
      requestedSlotStart:
          DateTime.tryParse((map['requested_slot_start'] as String?) ?? '')
              ?.toLocal() ??
          DateTime.now(),
      requestedSlotEnd:
          DateTime.tryParse((map['requested_slot_end'] as String?) ?? '')
              ?.toLocal() ??
          DateTime.now(),
      paymentMethod: (map['payment_method'] as String?) ?? 'Cash on Delivery',
      totalPayableInr: (map['total_payable_inr'] as num?)?.toDouble(),
      serviceCode: (svc['code'] as String?) ?? '',
      serviceName: (svc['name'] as String?) ?? 'Equipment Rental',
      fieldName: (fld['name'] as String?) ?? '',
      village: (fld['village'] as String?) ?? '',
      areaAcres: (fld['area_acres'] as num?)?.toDouble() ?? 0,
      crop: (fld['crop'] as String?) ?? '',
    );
  }
}

class AiCallException implements Exception {
  final String message;
  const AiCallException(this.message);

  @override
  String toString() => message;
}

/// Client for the Node/Express Farmer & AI-call endpoints.
/// Never holds Twilio, Sarvam, or Supabase service_role keys.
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

  Map<String, dynamic> _callResponse(http.Response response) {
    final code = response.statusCode;
    if (code >= 300 && code < 400) {
      throw const AiCallException(
        'Call server redirected the request. Check BACKEND_URL.',
      );
    }
    final type = response.headers['content-type'] ?? '';
    if (type.contains('text/html') ||
        response.body.trimLeft().startsWith('<')) {
      throw AiCallException(
        'Received a web page (HTTP $code). Check BACKEND_URL points to the app server, not the webhook tunnel.',
      );
    }
    final data = jsonDecode(response.body);
    if (data is! Map<String, dynamic>) {
      throw const AiCallException(
        'Invalid call response. Check the app server address.',
      );
    }
    return data;
  }

  Future<AiCallRequestResult> requestCall({
    required String phone,
    required bool consent,
    bool whatsappConsent = false,
    String aadhaarLast4 = '',
  }) async {
    try {
      final request = http.Request('POST', Uri.parse('$_baseUrl/api/call'))
        ..followRedirects = false
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          'phone': phone,
          'consent': consent,
          'whatsappConsent': whatsappConsent,
          'mobileSignIn': true,
          'aadhaarLast4': aadhaarLast4,
        });
      final res = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
      final body = _callResponse(res);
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
    } on TimeoutException {
      throw const AiCallException(
        'The call server took too long. Wait to see if your phone rings before retrying.',
      );
    } on http.ClientException {
      final host = Uri.parse(_baseUrl).host;
      throw AiCallException(
        host == '127.0.0.1' || host == 'localhost'
            ? 'Cannot reach the local call server. Reconnect USB and restore the Android port connection.'
            : 'Cannot reach the call server. Check your network and try again.',
      );
    } on FormatException {
      throw const AiCallException(
        'The call server returned an unexpected response. Check the backend address.',
      );
    } catch (_) {
      throw const AiCallException(
        'Could not confirm your request. Check your connection before retrying.',
      );
    }
  }

  Future<AiCallStatusResult> checkStatus(String loginToken) async {
    final request = http.Request('GET', Uri.parse('$_baseUrl/api/call/status'))
      ..followRedirects = false
      ..headers['x-login-token'] = loginToken;
    final res = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 6));
    final body = _callResponse(res);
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
    if (body['status'] == 'verified' &&
        (body['sessionToken'] is! String ||
            (body['sessionToken'] as String).isEmpty)) {
      throw const AiCallException(
        'Registration is missing its session. Please retry sign-in.',
      );
    }
    return AiCallStatusResult(
      status: (body['status'] as String?) ?? 'pending',
      name: body['name'] as String?,
      village: body['village'] as String?,
      language: body['language'] as String?,
      phone: body['phone'] as String?,
      sessionToken: body['sessionToken'] as String?,
    );
  }

  Future<String> manualSignIn({
    required String name,
    required String village,
    required String phone,
    required String language,
  }) async {
    try {
      final res = await _client
          .post(
            Uri.parse('$_baseUrl/api/farmer/manual-signin'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'name': name,
              'village': village,
              'phone': phone,
              'language': language,
            }),
          )
          .timeout(const Duration(seconds: 10));
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AiCallException(
          (body['error'] as String?) ?? 'Manual sign-in failed.',
        );
      }
      final token = body['sessionToken'] as String?;
      if (token == null || token.isEmpty) {
        throw const AiCallException('Missing session token.');
      }
      return token;
    } on AiCallException {
      rethrow;
    } catch (_) {
      throw const AiCallException(
        'Could not reach server. Check your connection and retry.',
      );
    }
  }

  Future<List<FarmerFieldModel>> fetchFields(String sessionToken) async {
    try {
      final res = await _client
          .get(
            Uri.parse('$_baseUrl/api/farmer/fields'),
            headers: {'x-farmer-session': sessionToken},
          )
          .timeout(const Duration(seconds: 10));
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AiCallException(
          (body['error'] as String?) ?? 'Could not load saved fields.',
        );
      }
      return ((body['fields'] as List<dynamic>?) ?? [])
          .map((e) => FarmerFieldModel.fromMap(e as Map<String, dynamic>))
          .toList();
    } on AiCallException {
      rethrow;
    } catch (_) {
      throw const AiCallException('Could not load saved fields.');
    }
  }

  Future<List<FarmerBookingModel>> fetchBookings(String sessionToken) async {
    try {
      final res = await _client
          .get(
            Uri.parse('$_baseUrl/api/farmer/bookings'),
            headers: {'x-farmer-session': sessionToken},
          )
          .timeout(const Duration(seconds: 10));
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AiCallException(
          (body['error'] as String?) ?? 'Could not load bookings.',
        );
      }
      return ((body['bookings'] as List<dynamic>?) ?? [])
          .map((e) => FarmerBookingModel.fromMap(e as Map<String, dynamic>))
          .toList();
    } on AiCallException {
      rethrow;
    } catch (_) {
      throw const AiCallException('Could not load bookings.');
    }
  }

  Future<FarmerBookingModel> createBooking({
    required String sessionToken,
    String? fieldId,
    String? fieldName,
    String? village,
    double? areaAcres,
    String? crop,
    required String serviceCode,
    required DateTime requestedSlotStart,
    required DateTime requestedSlotEnd,
    required String paymentMethod,
    required double totalPayableInr,
  }) async {
    try {
      final res = await _client
          .post(
            Uri.parse('$_baseUrl/api/farmer/bookings'),
            headers: {
              'Content-Type': 'application/json',
              'x-farmer-session': sessionToken,
            },
            body: jsonEncode({
              'fieldId': ?fieldId,
              if (fieldId == null)
                'field': {
                  'name': fieldName,
                  'village': village,
                  'areaAcres': areaAcres,
                  'crop': crop,
                },
              'serviceCode': serviceCode,
              'requestedSlotStart': requestedSlotStart
                  .toUtc()
                  .toIso8601String(),
              'requestedSlotEnd': requestedSlotEnd.toUtc().toIso8601String(),
              'paymentMethod': paymentMethod,
              'totalPayableInr': totalPayableInr,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AiCallException(
          (body['error'] as String?) ?? 'Could not save booking.',
        );
      }
      return FarmerBookingModel.fromMap(
        body['booking'] as Map<String, dynamic>,
      );
    } on AiCallException {
      rethrow;
    } catch (_) {
      throw const AiCallException(
        'Could not save booking. Check your connection and retry.',
      );
    }
  }
}
