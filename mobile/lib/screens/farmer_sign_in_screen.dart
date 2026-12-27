import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_strings.dart';
import '../services/draft_store.dart';
import '../services/farmer_api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/rental/info_card.dart';

enum _Method { manual, call }

class FarmerSignInScreen extends StatefulWidget {
  final ValueChanged<FarmerSession> onSignedIn;
  final VoidCallback onBack;
  final VoidCallback onToggleLanguage;
  final FarmerApiService? farmerApiService;

  const FarmerSignInScreen({
    super.key,
    required this.onSignedIn,
    required this.onBack,
    required this.onToggleLanguage,
    this.farmerApiService,
  });

  @override
  State<FarmerSignInScreen> createState() => _FarmerSignInScreenState();
}

class _FarmerSignInScreenState extends State<FarmerSignInScreen> {
  late final FarmerApiService _apiService;
  bool _busy = false;
  String? _error;

  _Method _method = _Method.call;
  bool _consent = false;
  final _phone = TextEditingController();
  final _name = TextEditingController();
  final _village = TextEditingController();
  String? _loginToken;
  int _attempt = 0;

  void _choose(_Method method) {
    if (_busy && _loginToken == null) return;
    setState(() {
      _attempt++;
      _busy = false;
      _error = null;
      _method = method;
      _consent = false;
      _loginToken = null;
    });
  }

  Future<void> _submit(bool h) async {
    if (_busy) return;
    final voice = _method == _Method.call;
    var number = _phone.text.replaceAll(RegExp(r'[\s()-]'), '');
    if (RegExp(r'^\d{10}$').hasMatch(number)) number = '+91$number';
    if (!RegExp(r'^\+[1-9]\d{6,14}$').hasMatch(number)) {
      setState(
        () => _error = h
            ? 'सही मोबाइल नंबर दर्ज करें'
            : 'Enter a 10-digit Indian number or include the country code.',
      );
      return;
    }
    if (!voice && (_name.text.trim().isEmpty || _village.text.trim().isEmpty)) {
      setState(
        () => _error = h
            ? 'नाम और गाँव दर्ज करें'
            : 'Enter your name and village.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    final attempt = ++_attempt;
    bool active() => mounted && attempt == _attempt;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!voice) {
        final session = await _apiService.manualSignIn(
          number,
          _name.text.trim(),
          _village.text.trim(),
          h ? 'hi' : 'en',
        );
        if (active()) widget.onSignedIn(session);
        return;
      }
      final token =
          _loginToken ?? await _apiService.requestRegistrationCall(number);
      if (!active()) return;
      setState(() => _loginToken = token);
      while (active()) {
        await Future<void>.delayed(const Duration(seconds: 3));
        if (!active()) return;
        final session = await _apiService.registrationStatus(token);
        if (session != null) {
          if (active() && session.phone == number) {
            widget.onSignedIn(session);
          } else if (active()) {
            throw const FarmerApiException('Phone number mismatch.');
          }
          return;
        }
      }
    } on FarmerApiException catch (e) {
      if (active()) {
        setState(() {
          _error = e.message.contains('voice tunnel')
              ? (h
                    ? 'कॉल सेवा अभी उपलब्ध नहीं है। थोड़ी देर बाद कोशिश करें या मैनुअल लॉगिन चुनें।'
                    : 'Calling is temporarily unavailable. Try again shortly or use Manual Sign In.')
              : e.message;
          _loginToken = null;
        });
      }
    } catch (_) {
      if (active()) {
        setState(
          () => _error = h
              ? 'सर्वर से संपर्क नहीं हुआ। पुनः प्रयास करें।'
              : 'Could not reach the server. Please try again.',
        );
      }
    } finally {
      if (active()) setState(() => _busy = false);
    }
  }

  Widget _form(bool h) {
    final voice = _method == _Method.call;
    Widget field(TextEditingController controller, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: controller,
        enabled: !_busy && _loginToken == null,
        keyboardType: controller == _phone
            ? TextInputType.phone
            : TextInputType.name,
        decoration: InputDecoration(
          prefixIcon: Icon(
            controller == _name
                ? LucideIcons.user
                : controller == _village
                ? LucideIcons.mapPin
                : LucideIcons.phone,
          ),
          labelText: label,
          hintText: controller == _phone ? '+91 98765 43210' : null,
        ),
      ),
    );
    return InfoCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            voice
                ? (h
                      ? 'कॉल पाने के लिए अपना नंबर दर्ज करें।'
                      : 'Enter your number to receive a verification call.')
                : (h
                      ? 'त्वरित लॉगिन (बिना OTP)'
                      : 'Quick Sign In (Unverified — no OTP)'),
            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 16),
          if (!voice) ...[
            field(_name, h ? 'पूरा नाम' : 'Full name'),
            field(_village, h ? 'गाँव' : 'Village'),
          ],
          field(_phone, h ? 'मोबाइल नंबर' : 'Mobile number'),
          if (voice && _loginToken == null)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _consent,
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _consent = value ?? false),
              title: Text(
                h
                    ? 'मैं इस नंबर पर स्वचालित कॉल के लिए सहमत हूँ।'
                    : 'I agree to receive an automated call at this number.',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            )
          else if (voice) ...[
            const Icon(
              LucideIcons.phoneIncoming,
              color: AppTheme.primaryGreen,
              size: 36,
            ),
            Text(
              (h
                  ? 'नाम और गाँव की पुष्टि करें। फिर एकड़, उपकरण, तारीख, समय और अवधि बताकर बुकिंग करें। बुकिंग छोड़ने के लिए 0 दबाएँ।'
                  : 'Confirm your name and village. Then give the acreage, equipment, date, start time and duration. Press 0 to skip booking. Return here after the call.'),
            ),
          ],
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 16),
          if (_busy)
            const LinearProgressIndicator()
          else
            FilledButton.icon(
              icon: Icon(
                voice ? LucideIcons.phoneCall : LucideIcons.arrowRight,
              ),
              onPressed: voice && !_consent ? null : () => _submit(h),
              label: Text(
                !voice
                    ? (h ? 'आगे बढ़ें' : 'Continue as Farmer')
                    : _loginToken != null
                    ? (h ? 'स्थिति देखें' : 'Check status')
                    : (h ? 'मुझे कॉल करें' : 'Call Me'),
              ),
            ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _apiService = widget.farmerApiService ?? FarmerApiService();
  }

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    _village.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = AppStrings.of(context).isHindi;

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
                        onPressed: widget.onBack,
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
                  const SizedBox(height: 12),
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
                            active: _method == _Method.call,
                            onTap: () => _choose(_Method.call),
                          ),
                        ),
                        Expanded(
                          child: _ModeTab(
                            label: h ? 'मैनुअल लॉगिन' : 'Manual Sign In',
                            active: _method != _Method.call,
                            onTap: () => _choose(_Method.manual),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _form(h),
                  if (_loginToken != null)
                    TextButton(
                      onPressed: () => _choose(_Method.call),
                      child: Text(h ? 'प्रतीक्षा बंद करें' : 'Stop waiting'),
                    ),
                ],
              ),
            ),
          ),
        ),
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
