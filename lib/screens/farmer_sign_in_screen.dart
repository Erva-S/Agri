import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_strings.dart';
import '../services/ai_call_auth_service.dart';
import '../services/draft_store.dart';
import '../theme/app_theme.dart';
import '../widgets/rental/info_card.dart';

/// Farmer sign-in supporting both Manual (unverified) and AI Call verification.
class FarmerSignInScreen extends StatefulWidget {
  final ValueChanged<FarmerSession> onSignedIn;
  final VoidCallback onBack;
  final VoidCallback onToggleLanguage;
  final AiCallAuthService? aiCallService;
  final Duration pollInterval;
  final Duration maxPollDuration;

  const FarmerSignInScreen({
    super.key,
    required this.onSignedIn,
    required this.onBack,
    required this.onToggleLanguage,
    this.aiCallService,
    this.pollInterval = const Duration(seconds: 3),
    this.maxPollDuration = const Duration(minutes: 5),
  });

  @override
  State<FarmerSignInScreen> createState() => _FarmerSignInScreenState();
}

class _FarmerSignInScreenState extends State<FarmerSignInScreen> {
  static const String _consentText =
      'I agree to an automated call, speech processing by Twilio and Sarvam, '
      'and local storage of my phone, confirmed name, village, language and '
      'optional last four digits.';

  late final AiCallAuthService _aiService;
  bool _manualMode = false;

  // Manual (unverified) controllers
  final _manualFormKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _villageCtrl = TextEditingController();
  final _manualPhoneCtrl = TextEditingController();
  final _manualLast4Ctrl = TextEditingController();

  // AI Call controllers
  final _callFormKey = GlobalKey<FormState>();
  final _callPhoneCtrl = TextEditingController();
  final _callLast4Ctrl = TextEditingController();
  List<CountryDialCode> _countries = const [
    CountryDialCode(code: 'IN', dialCode: '91'),
  ];
  String _selectedDialCode = '91';
  bool _consent = false;
  bool _whatsappConsent = false;
  bool _requestingCall = false;
  bool _manualLoading = false;
  String? _manualError;
  bool _awaitingAnswer = false;
  bool _callExpired = false;
  String? _callError;
  String? _activeToken;
  Timer? _pollTimer;
  DateTime? _pollDeadline;

  @override
  void initState() {
    super.initState();
    _aiService = widget.aiCallService ?? AiCallAuthService();
    _loadCountries();
  }

  @override
  void dispose() {
    _stopPolling();
    _nameCtrl.dispose();
    _villageCtrl.dispose();
    _manualPhoneCtrl.dispose();
    _manualLast4Ctrl.dispose();
    _callPhoneCtrl.dispose();
    _callLast4Ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadCountries() async {
    final rows = await _aiService.fetchCountries();
    if (!mounted) return;
    setState(() {
      _countries = rows;
      if (!rows.any((c) => c.dialCode == _selectedDialCode)) {
        _selectedDialCode = rows.first.dialCode;
      }
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _activeToken = null;
  }

  Future<void> _submitManual() async {
    if (_manualLoading) return;
    if (!(_manualFormKey.currentState?.validate() ?? false)) return;
    final digits = _manualPhoneCtrl.text.replaceAll(RegExp(r'[\s()-]'), '');
    final phone = digits.startsWith('+') ? digits : '+91$digits';
    final lang = AppStrings.of(context).isHindi ? 'hi' : 'en';
    setState(() {
      _manualLoading = true;
      _manualError = null;
    });
    try {
      final token = await _aiService.manualSignIn(
        name: _nameCtrl.text.trim(),
        village: _villageCtrl.text.trim(),
        phone: phone,
        language: lang,
      );
      if (!mounted) return;
      // Manual sign-in has no password/OTP and is explicitly marked unverified.
      widget.onSignedIn(
        FarmerSession(
          name: _nameCtrl.text.trim(),
          village: _villageCtrl.text.trim(),
          phone: phone,
          language: lang,
          verified: false,
          sessionToken: token,
        ),
      );
    } on AiCallException catch (e) {
      if (mounted) setState(() => _manualError = e.message);
    } catch (e) {
      if (mounted) setState(() => _manualError = '$e');
    } finally {
      if (mounted) setState(() => _manualLoading = false);
    }
  }

  Future<void> _requestAiCall() async {
    if (_requestingCall || _awaitingAnswer) return;
    setState(() {
      _callError = null;
      _callExpired = false;
    });
    if (!(_callFormKey.currentState?.validate() ?? false)) return;
    if (!_consent) {
      setState(() {
        _callError = 'Please agree to receive the automated call.';
      });
      return;
    }

    final phone = _callDestination(_callPhoneCtrl.text)!;
    final last4 = _callLast4Ctrl.text.trim();

    setState(() => _requestingCall = true);
    try {
      final result = await _aiService.requestCall(
        phone: phone,
        consent: true,
        whatsappConsent: _whatsappConsent,
        aadhaarLast4: last4,
      );
      if (!mounted) return;
      _startPolling(result.loginToken);
    } on AiCallException catch (e) {
      if (mounted) setState(() => _callError = e.message);
    } catch (e) {
      if (mounted) setState(() => _callError = '$e');
    } finally {
      if (mounted) setState(() => _requestingCall = false);
    }
  }

  String? _callDestination(String input) {
    var digits = input.replaceAll(RegExp(r'[\s()-]'), '');
    if (_selectedDialCode == '91') {
      digits = digits.replaceFirst(RegExp(r'^\+?91(?=\d{10}$)'), '');
      if (!RegExp(r'^\d{10}$').hasMatch(digits)) return null;
    }
    if (!RegExp(r'^\d{4,14}$').hasMatch(digits)) return null;
    return '+$_selectedDialCode$digits';
  }

  void _startPolling(String token) {
    _stopPolling();
    _activeToken = token;
    _pollDeadline = DateTime.now().add(widget.maxPollDuration);
    setState(() {
      _awaitingAnswer = true;
      _callExpired = false;
      _callError = null;
    });
    _pollTimer = Timer.periodic(widget.pollInterval, (_) => _pollOnce());
  }

  Future<void> _pollOnce() async {
    final token = _activeToken;
    if (token == null || !mounted) {
      _stopPolling();
      return;
    }
    if (_pollDeadline != null && DateTime.now().isAfter(_pollDeadline!)) {
      _stopPolling();
      if (mounted) {
        setState(() {
          _awaitingAnswer = false;
          _callExpired = true;
          _callError =
              'Call verification timed out. Please retry or sign in manually.';
        });
      }
      return;
    }

    try {
      final status = await _aiService.checkStatus(token);
      if (!mounted || _activeToken != token) return;
      if (status.status == 'verified') {
        _stopPolling();
        widget.onSignedIn(
          FarmerSession(
            name: status.name ?? 'Farmer',
            village: status.village ?? '',
            phone: status.phone ?? '',
            language: (status.language ?? 'en').startsWith('hi') ? 'hi' : 'en',
            verified: true,
            sessionToken: status.sessionToken,
          ),
        );
      } else if (status.status == 'expired') {
        _stopPolling();
        setState(() {
          _awaitingAnswer = false;
          _callExpired = true;
          _callError =
              'Verification expired. Please retry or use manual sign in.';
        });
      }
    } on AiCallException catch (e) {
      if (!mounted) return;
      setState(() => _callError = e.message);
    } catch (_) {
      // Transient network errors keep polling until deadline or cancel.
    }
  }

  void _cancelCallWait() {
    _stopPolling();
    setState(() {
      _awaitingAnswer = false;
      _callExpired = false;
      _callError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final h = s.isHindi;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(LucideIcons.arrowLeft),
                        onPressed: () {
                          _stopPolling();
                          widget.onBack();
                        },
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: widget.onToggleLanguage,
                        icon: const Icon(Icons.translate, size: 18),
                        label: Text(h ? 'English' : 'हिन्दी'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    h ? 'किसान लॉगिन' : 'Farmer Sign In',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  // Mode switcher: AI Call vs Manual (unverified)
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAECE6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _ModeTab(
                            label: h ? 'AI कॉल लॉगिन' : 'AI Call Sign In',
                            active: !_manualMode,
                            onTap: () => setState(() => _manualMode = false),
                          ),
                        ),
                        Expanded(
                          child: _ModeTab(
                            label: h ? 'मैनुअल लॉगिन' : 'Manual Sign In',
                            active: _manualMode,
                            onTap: () {
                              _stopPolling();
                              setState(() {
                                _manualMode = true;
                                _awaitingAnswer = false;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_manualMode)
                    _buildManualForm(h)
                  else if (_awaitingAnswer)
                    _buildWaitingForAnswer(h)
                  else
                    _buildAiCallForm(h),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildManualForm(bool h) {
    return Form(
      key: _manualFormKey,
      child: InfoCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              h
                  ? 'त्वरित प्रवेश (बिना OTP / असत्यापित)'
                  : 'Quick Sign In (Unverified — no OTP)',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: h ? 'पूरा नाम' : 'Full Name',
                prefixIcon: const Icon(LucideIcons.user),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _villageCtrl,
              decoration: InputDecoration(
                labelText: h ? 'गाँव' : 'Village',
                prefixIcon: const Icon(LucideIcons.mapPin),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Enter your village' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _manualPhoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: h ? 'मोबाइल नंबर' : 'Mobile Number',
                prefixIcon: const Icon(LucideIcons.phone),
                hintText: '9876543210',
              ),
              validator: (v) {
                final digits = (v ?? '').replaceAll(RegExp(r'[\s()+-]'), '');
                if (!RegExp(r'^\d{7,15}$').hasMatch(digits)) {
                  return 'Enter a valid mobile number';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _manualLast4Ctrl,
              keyboardType: TextInputType.number,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: h
                    ? 'आधार के अंतिम 4 अंक (वैकल्पिक)'
                    : 'Aadhaar last 4 digits (optional)',
                counterText: '',
              ),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(t)) {
                  return 'Enter 4 digits or leave blank';
                }
                return null;
              },
            ),
            if (_manualError != null) ...[
              const SizedBox(height: 10),
              Text(
                _manualError!,
                style: const TextStyle(
                  color: AppTheme.dangerRed,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _manualLoading ? null : _submitManual,
              child: _manualLoading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(h ? 'आगे बढ़ें' : 'Continue as Farmer'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAiCallForm(bool h) {
    return Form(
      key: _callFormKey,
      child: InfoCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              h
                  ? 'फ़ोन कॉल द्वारा सत्यापन'
                  : 'Enter your number to receive a verification call.',
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 112,
                  child: DropdownButtonFormField<String>(
                    initialValue: _selectedDialCode,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Code'),
                    items: _countries
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.dialCode,
                            child: Text('${c.code} +${c.dialCode}'),
                          ),
                        )
                        .toList(),
                    onChanged: _requestingCall
                        ? null
                        : (v) {
                            if (v != null) {
                              setState(() => _selectedDialCode = v);
                            }
                          },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _callPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: h ? 'मोबाइल नंबर' : 'Mobile number',
                      hintText: '98765 43210',
                    ),
                    validator: (v) {
                      if (_callDestination(v ?? '') == null) {
                        return 'Enter number without country code';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _callLast4Ctrl,
              keyboardType: TextInputType.number,
              maxLength: 4,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: h
                    ? 'आधार के अंतिम 4 अंक (वैकल्पिक)'
                    : 'Aadhaar last 4 digits (optional)',
                hintText: 'Last four digits only',
                counterText: '',
              ),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(t)) {
                  return 'Enter only the last four digits or leave blank';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _consent,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: _requestingCall
                  ? null
                  : (v) => setState(() => _consent = v ?? false),
              title: const Text(
                _consentText,
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
            ),
            CheckboxListTile(
              value: _whatsappConsent,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: _requestingCall
                  ? null
                  : (v) => setState(() => _whatsappConsent = v ?? false),
              title: const Text(
                'Send my registration audio and booking number on WhatsApp (optional)',
              ),
            ),
            if (_callError != null) ...[
              const SizedBox(height: 8),
              Text(
                _callError!,
                style: const TextStyle(
                  color: AppTheme.dangerRed,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _requestingCall ? null : _requestAiCall,
              icon: _requestingCall
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(LucideIcons.phoneCall),
              label: Text(_requestingCall ? 'Requesting call…' : 'Call Me'),
            ),
            if (_callExpired) ...[
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => setState(() => _manualMode = true),
                child: Text(h ? 'मैनुअल लॉगिन करें' : 'Use Manual Sign In'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWaitingForAnswer(bool h) {
    return InfoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(
            LucideIcons.phoneIncoming,
            size: 46,
            color: AppTheme.primaryGreen,
          ),
          const SizedBox(height: 12),
          Text(
            h ? 'अपना फ़ोन उठाएं' : 'Answer your phone',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            h
                ? 'हमारी एआई कॉल की प्रतीक्षा कर रहे हैं… कॉल पूरी होने पर आप स्वतः लॉगिन हो जाएंगे।'
                : 'Waiting for you to complete the automated registration call…',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          if (_callError != null) ...[
            const SizedBox(height: 10),
            Text(
              _callError!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.dangerRed,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _cancelCallWait,
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    _cancelCallWait();
                    _requestAiCall();
                  },
                  child: const Text('Retry'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () {
              _stopPolling();
              setState(() {
                _awaitingAnswer = false;
                _manualMode = true;
              });
            },
            child: Text(h ? 'मैनुअल लॉगिन करें' : 'Manual sign in'),
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? AppTheme.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: active ? AppTheme.softShadow : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? AppTheme.primaryGreen : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}
