import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'draft_store.dart';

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
  final String receipt;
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
    this.receipt = '',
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
    final lines = <String>[];
    final total = map['estimate'] ?? map['total_payable_inr'];
    num paid = 0;
    for (final e in map['dharti_events'] ?? []) {
      final info = e['info'];
      switch (e['kind']) {
        case 'invoice':
          lines.add(
            "${info['actualAcres']} ac · ${info['hours']} hr · idle ${info['idle']} hr",
          );
        case 'issue':
          lines.add(
            "Deposit ₹1000 · due ${DateTime.parse(info['due']).toLocal()}",
          );
        case 'return':
          lines.add(
            "${info['days']} days · late ${info['lateDays']} days ₹${info['lateFee']} · damage ₹${info['damage']} · refund ₹${info['refund']}",
          );
        case 'payment':
        case 'correction':
          paid += e['amount'] as num;
          lines.add("${info['method'] ?? 'Correction'} ₹${e['amount']}");
      }
    }
    if (map['position'] != null) lines.add("Queue #${map['position']}");
    for (final n in map['booking_notifications'] ?? []) {
      if ((n['body'] ?? '').toString().contains('delay') ||
          (n['body'] ?? '').toString().contains('Revised')) {
        lines.add(n['body']);
      }
    }
    if (map['rate'] != null) {
      lines.add("₹${map['rate']} / ${map['billing_unit']}");
    }
    if (total is num) {
      if (map['status'] == 'completed') {
        if (total > paid) {
          lines.add('भुगतान बाकी है · Payment due');
        }
        lines.add(
          'GST ₹0 · Total ₹$total · Due ₹${(total - paid).toStringAsFixed(2)}',
        );
      } else if (!['cancelled', 'rejected'].contains(map['status'])) {
        lines.add('Estimate ₹$total');
      }
    }
    return FarmerBookingModel(
      receipt: lines.join('\n'),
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

class FarmerApiException implements Exception {
  final String message;
  final bool isUnauthorized;

  const FarmerApiException(this.message, {this.isUnauthorized = false});

  @override
  String toString() => message;
}

/// Farmer backend client. Voice provider credentials stay on the server.
class FarmerApiService {
  FarmerApiService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrl = (baseUrl ?? AppConfig.backendUrl).replaceAll(
        RegExp(r'/$'),
        '',
      );

  final http.Client _client;
  final String _baseUrl;

  Future<Map<String, dynamic>> _signInRequest(
    String path, {
    Map<String, dynamic>? data,
    String? loginToken,
  }) async {
    final uri = Uri.parse('$_baseUrl/api/$path');
    final response =
        await (loginToken == null
                ? _client.post(
                    uri,
                    headers: {'Content-Type': 'application/json'},
                    body: jsonEncode(data),
                  )
                : _client.get(uri, headers: {'x-login-token': loginToken}))
            .timeout(const Duration(seconds: 25));
    if (path == 'farmer/manual-signin' && response.statusCode == 409) {
      throw const FarmerApiException(
        'This number is already verified. Use AI Call Sign In.',
      );
    }
    final body =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FarmerApiException(
        body['error'] as String? ?? 'Sign-in unavailable.',
      );
    }
    return body;
  }

  Future<FarmerSession> manualSignIn(
    String phone,
    String name,
    String village,
    String language,
  ) async {
    final body = await _signInRequest(
      'farmer/manual-signin',
      data: {
        'phone': phone,
        'name': name,
        'village': village,
        'language': language,
      },
    );
    return validateSession(body['sessionToken'] as String);
  }

  Future<String> requestRegistrationCall(String phone) async {
    final body = await _signInRequest(
      'call',
      data: {
        'phone': phone,
        'mobileSignIn': true,
        'bookEquipment': true,
        'consent': true,
      },
    );
    final token = body['loginToken'];
    if (token is! String || token.isEmpty) {
      throw const FarmerApiException('Missing call confirmation.');
    }
    return token;
  }

  Future<FarmerSession?> registrationStatus(String loginToken) async {
    final body = await _signInRequest('call/status', loginToken: loginToken);
    if (body['status'] == 'pending') return null;
    if (body['status'] != 'verified') {
      throw const FarmerApiException(
        'Call expired. Please request another call.',
      );
    }
    final session = await validateSession(body['sessionToken'] as String);
    if (!session.verified) {
      throw const FarmerApiException('Phone verification failed.');
    }
    return session;
  }

  Future<int> capacity(
    String token,
    String code,
    DateTime start,
    int hours,
    String village,
  ) async {
    final uri = Uri.parse('$_baseUrl/api/farmer/capacity').replace(
      queryParameters: {
        'code': code,
        'start': start.toUtc().toIso8601String(),
        'hours': '$hours',
        'village': village,
      },
    );
    final response = await _client
        .get(uri, headers: {'x-farmer-session': token})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw Exception('Unable to check slot');
    return jsonDecode(response.body)['free'] as int;
  }

  Future<Map<String, dynamic>> fetchFleet(String token) async {
    final response = await _client
        .get(
          Uri.parse('$_baseUrl/api/farmer/fleet'),
          headers: {'x-farmer-session': token},
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) throw Exception('Fleet unavailable');
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Validates an existing backend-issued `x-farmer-session` token via
  /// `GET /api/farmer/me`. Rejects expired, revoked, or missing tokens.
  Future<FarmerSession> validateSession(String sessionToken) async {
    final token = sessionToken.trim();
    if (token.isEmpty) {
      throw const FarmerApiException(
        'Missing verified session token.',
        isUnauthorized: true,
      );
    }
    try {
      final res = await _client
          .get(
            Uri.parse('$_baseUrl/api/farmer/me'),
            headers: {'x-farmer-session': token},
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 401 || res.statusCode == 403) {
        throw const FarmerApiException(
          'Your session expired or was revoked. Please sign in again.',
          isUnauthorized: true,
        );
      }
      Map<String, dynamic> body = const {};
      if (res.body.trim().isNotEmpty) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw FarmerApiException(
          (body['error'] as String?) ??
              'Server returned HTTP ${res.statusCode} while validating session.',
        );
      }
      final farmer = (body['farmer'] as Map<String, dynamic>?) ?? {};
      final name = (farmer['full_name'] as String?) ?? '';
      final phone = (farmer['phone'] as String?) ?? '';
      if (name.trim().isEmpty || phone.trim().isEmpty) {
        throw const FarmerApiException(
          'Invalid account response from server.',
          isUnauthorized: true,
        );
      }
      return FarmerSession(
        name: name,
        village: (farmer['village'] as String?) ?? '',
        phone: phone,
        language: ((farmer['language'] as String?) ?? 'en').startsWith('hi')
            ? 'hi'
            : 'en',
        verified: (body['verified'] as bool?) ?? false,
        sessionToken: token,
      );
    } on FarmerApiException {
      rethrow;
    } on TimeoutException {
      throw const FarmerApiException(
        'Server timed out while validating your session. Check your connection.',
      );
    } catch (_) {
      throw const FarmerApiException(
        'Could not reach server to validate your session. Check your connection.',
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
        throw FarmerApiException(
          (body['error'] as String?) ?? 'Could not load saved fields.',
          isUnauthorized: res.statusCode == 401 || res.statusCode == 403,
        );
      }
      return ((body['fields'] as List<dynamic>?) ?? [])
          .map((e) => FarmerFieldModel.fromMap(e as Map<String, dynamic>))
          .toList();
    } on FarmerApiException {
      rethrow;
    } catch (_) {
      throw const FarmerApiException('Could not load saved fields.');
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
        throw FarmerApiException(
          (body['error'] as String?) ?? 'Could not load bookings.',
          isUnauthorized: res.statusCode == 401 || res.statusCode == 403,
        );
      }
      return ((body['bookings'] as List<dynamic>?) ?? [])
          .map((e) => FarmerBookingModel.fromMap(e as Map<String, dynamic>))
          .toList();
    } on FarmerApiException {
      rethrow;
    } catch (_) {
      throw const FarmerApiException('Could not load bookings.');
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
        throw FarmerApiException(
          (body['error'] as String?) ?? 'Could not save booking.',
          isUnauthorized: res.statusCode == 401 || res.statusCode == 403,
        );
      }
      return FarmerBookingModel.fromMap(
        body['booking'] as Map<String, dynamic>,
      );
    } on FarmerApiException {
      rethrow;
    } catch (_) {
      throw const FarmerApiException(
        'Could not save booking. Check your connection and retry.',
      );
    }
  }
}
