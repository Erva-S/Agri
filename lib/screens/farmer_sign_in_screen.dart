import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_strings.dart';
import '../services/biometric_auth_service.dart';
import '../services/draft_store.dart';
import '../services/farmer_api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/rental/info_card.dart';

/// Farmer mobile sign-in using native fingerprint or face authentication only.
///
/// AI Call Sign In and regular Manual Sign In have been removed from mobile.
/// Every biometric unlock MUST pass backend session validation (`GET /api/farmer/me`)
/// before entering protected screens.
class FarmerSignInScreen extends StatefulWidget {
  final ValueChanged<FarmerSession> onSignedIn;
  final VoidCallback onBack;
  final VoidCallback onToggleLanguage;
  final FarmerApiService? farmerApiService;
  final BiometricAuthService? biometricService;

  const FarmerSignInScreen({
    super.key,
    required this.onSignedIn,
    required this.onBack,
    required this.onToggleLanguage,
    this.farmerApiService,
    this.biometricService,
  });

  @override
  State<FarmerSignInScreen> createState() => _FarmerSignInScreenState();
}

class _FarmerSignInScreenState extends State<FarmerSignInScreen> {
  late final FarmerApiService _apiService;
  late final BiometricAuthService _biometricService;

  bool _checkingEnrollment = true;
  bool _hasEnrollment = false;
  String? _enrolledName;
  bool _busy = false;
  String? _error;

  // One-time verified enrollment / new-device recovery state (gated flow).
  bool _showEnrollment = false;
  final _tokenCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _apiService = widget.farmerApiService ?? FarmerApiService();
    _biometricService = widget.biometricService ?? BiometricAuthService();
    _loadEnrollmentState();
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEnrollmentState() async {
    final enrolled = await _biometricService.hasCredential('farmer');
    final name = enrolled
        ? await _biometricService.enrolledDisplayName('farmer')
        : null;
    if (!mounted) return;
    setState(() {
      _hasEnrollment = enrolled;
      _enrolledName = name;
      _checkingEnrollment = false;
    });
  }

  Future<void> _signInWithBiometrics() async {
    if (_busy) return;
    final h = AppStrings.of(context).isHindi;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _biometricService.authenticateForRole(
        role: 'farmer',
        isHindi: h,
      );
      if (!mounted) return;
      if (!result.isSuccess) {
        setState(() => _error = result.message(isHindi: h));
        return;
      }
      // Biometric prompt alone NEVER creates a session — validate on backend.
      final session = await _apiService.validateSession(
        result.credential!.token,
      );
      if (!mounted) return;
      widget.onSignedIn(session);
    } on FarmerApiException catch (e) {
      if (e.isUnauthorized) {
        await _biometricService.clearCredential('farmer');
        if (mounted) {
          setState(() {
            _hasEnrollment = false;
            _enrolledName = null;
            _error = h
                ? 'आपका सत्र समाप्त या निरस्त हो गया है। इस फ़ोन को पुनः एनरोल करें।'
                : e.message;
          });
        }
      } else if (mounted) {
        setState(() => _error = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = h
              ? 'लॉगिन की पुष्टि नहीं हो सकी। पुनः प्रयास करें।'
              : 'Could not verify sign-in. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enrollWithVerifiedToken() async {
    if (_busy) return;
    final h = AppStrings.of(context).isHindi;
    final token = _tokenCtrl.text.trim();
    if (token.isEmpty) {
      setState(
        () => _error = h
            ? 'वेरिफ़ाइड सेशन टोकन दर्ज करें।'
            : 'Enter a verified session token issued through web or staff setup.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Step 1: Verify the token against the real backend BEFORE binding biometrics.
      final session = await _apiService.validateSession(token);
      if (!mounted) return;
      // Step 2: Require live native fingerprint/face confirmation to bind credential.
      final enroll = await _biometricService.enrollCredential(
        credential: BiometricCredential(
          role: 'farmer',
          accountId: session.phone,
          token: token,
          displayName: session.name,
        ),
        isHindi: h,
      );
      if (!mounted) return;
      if (!enroll.isSuccess) {
        setState(() => _error = enroll.message(isHindi: h));
        return;
      }
      _tokenCtrl.clear();
      setState(() {
        _hasEnrollment = true;
        _enrolledName = session.name;
        _showEnrollment = false;
      });
      widget.onSignedIn(session);
    } on FarmerApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = h
              ? 'एनरोलमेंट पूरा नहीं हो सका। पुनः प्रयास करें।'
              : 'Enrollment failed. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
                  const SizedBox(height: 6),
                  Text(
                    h
                        ? 'फिंगरप्रिंट या चेहरे से सुरक्षित रूप से साइन इन करें'
                        : 'Sign in securely with fingerprint or face',
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppTheme.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  if (_checkingEnrollment)
                    const Center(child: CircularProgressIndicator())
                  else if (_showEnrollment)
                    _buildEnrollmentCard(h)
                  else
                    _buildBiometricCard(h),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBiometricCard(bool h) {
    return InfoCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 68,
            height: 68,
            margin: const EdgeInsets.symmetric(horizontal: 120),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              LucideIcons.fingerprintPattern,
              size: 36,
              color: AppTheme.primaryGreen,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _hasEnrollment
                ? (h
                      ? '${_enrolledName ?? "आपका खाता"} तैयार है'
                      : '${_enrolledName ?? "Your account"} is enrolled')
                : (h
                      ? 'इस फ़ोन पर कोई खाता एनरोल नहीं है'
                      : 'No account enrolled on this phone'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            _hasEnrollment
                ? (h
                      ? 'जारी रखने के लिए अपना फिंगरप्रिंट या चेहरा सत्यापित करें। पिन या पासवर्ड का उपयोग नहीं होता।'
                      : 'Verify your fingerprint or face to continue. Device PIN or password fallback is disabled.')
                : (h
                      ? 'पहली बार सेटअप या नए फ़ोन के लिए सत्यापित वेब/स्टाफ़ एनरोलमेंट टोकन का उपयोग करें।'
                      : 'For first-time setup or a new phone, enroll using a verified web or staff-issued session token.'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.dangerRed),
              ),
              child: Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.dangerRed,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: _busy ? null : _signInWithBiometrics,
            icon: _busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(LucideIcons.fingerprintPattern),
            label: Text(
              h
                  ? 'फिंगरप्रिंट / फेस से साइन इन करें'
                  : 'Sign in with Fingerprint / Face',
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _error = null;
                    _showEnrollment = true;
                  }),
            icon: const Icon(LucideIcons.shieldCheck, size: 18),
            label: Text(
              h
                  ? 'पहली बार सेटअप / नया डिवाइस रिकवरी'
                  : 'One-time setup / Recover device',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEnrollmentCard(bool h) {
    return InfoCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            h
                ? 'सत्यापित डिवाइस एनरोलमेंट'
                : 'Verified Device Enrollment',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            h
                ? 'नए या खोए हुए फ़ोन को जोड़ने के लिए पहले वेब या धरती स्टाफ़ से अपना सत्यापित सेशन टोकन प्राप्त करें। फिर उसे फिंगरप्रिंट/चेहरे से लॉक करें।'
                : 'Link an existing verified farmer account using a verified session token issued via web sign-in or staff-assisted recovery, then bind it to your fingerprint or face.',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.accentAmber),
            ),
            child: Text(
              h
                  ? 'नोट: बिना वेब/स्टाफ़ सत्यापन के नए किसान के लिए स्वयं-सेवा मोबाइल एनरोलमेंट अभी उपलब्ध नहीं है।'
                  : 'Cutover note: Self-service enrollment for brand-new mobile-only farmers requires a backend enrollment/recovery endpoint (not yet added).',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF92400E),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _tokenCtrl,
            obscureText: true,
            decoration: InputDecoration(
              labelText: h
                  ? 'वेरिफ़ाइड सेशन टोकन'
                  : 'Verified session token',
              prefixIcon: const Icon(LucideIcons.keyRound),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(
                color: AppTheme.dangerRed,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _busy ? null : _enrollWithVerifiedToken,
            icon: _busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(LucideIcons.fingerprintPattern),
            label: Text(
              h
                  ? 'सत्यापित करें और बायोमेट्रिक जोड़ें'
                  : 'Verify & Enable Biometrics',
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _error = null;
                    _showEnrollment = false;
                  }),
            child: Text(h ? 'वापस जाएं' : 'Back to biometric sign-in'),
          ),
        ],
      ),
    );
  }
}
