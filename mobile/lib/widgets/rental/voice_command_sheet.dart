import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/farmer_speech_service.dart';
import '../../services/farmer_voice_router.dart';
import '../../theme/app_theme.dart';

/// Modal bottom sheet for short in-app Hindi/English farmer voice commands.
/// Shows listening state, live recognized phrase, cancel, retry, and clear
/// error/clarification guidance. Never triggers bookings or payments.
class VoiceCommandSheet extends StatefulWidget {
  final bool isHindi;
  final FarmerSpeechService speechService;
  final void Function(VoiceNavigationResult result) onNavigate;
  final VoidCallback onBrowseEquipment;

  const VoiceCommandSheet({
    super.key,
    required this.isHindi,
    required this.speechService,
    required this.onNavigate,
    required this.onBrowseEquipment,
  });

  @override
  State<VoiceCommandSheet> createState() => _VoiceCommandSheetState();
}

class _VoiceCommandSheetState extends State<VoiceCommandSheet> {
  bool _listening = false;
  String _recognized = '';
  String? _statusMessage;
  bool _isError = false;
  Timer? _silenceTimer;

  @override
  void initState() {
    super.initState();
    _startListening();
  }

  @override
  void dispose() {
    _silenceTimer?.cancel();
    widget.speechService.cancel();
    super.dispose();
  }

  String _errorMessage(SpeechErrorKind kind) {
    final h = widget.isHindi;
    return switch (kind) {
      SpeechErrorKind.permissionDenied =>
        h
            ? 'माइक्रोफ़ोन की अनुमति नहीं मिली। फ़ोन सेटिंग्स में माइक अनुमति दें या नीचे से चुनें।'
            : 'Microphone permission was denied. Enable it in phone Settings or browse manually.',
      SpeechErrorKind.unavailable =>
        h
            ? 'इस फ़ोन पर वॉइस पहचान उपलब्ध नहीं है। कृपया खोज या श्रेणियों का उपयोग करें।'
            : 'Speech recognition is unavailable on this device. Please use search or categories.',
      SpeechErrorKind.silence =>
        h
            ? 'कोई आवाज़ नहीं सुनाई दी। पुनः प्रयास करें या उपकरण देखें।'
            : "We didn't hear anything. Tap Try Again or browse equipment.",
      SpeechErrorKind.networkError =>
        h ? 'नेटवर्क समस्या के कारण आवाज़ नहीं समझ पाए। पुनः प्रयास करें।' : 'Could not recognize speech due to a network error. Please try again.',
      SpeechErrorKind.unknown =>
        h
            ? 'आवाज़ नहीं समझ पाए। कृपया फिर से बोलें।'
            : 'Could not understand speech. Please try again.',
    };
  }

  Future<void> _startListening() async {
    _silenceTimer?.cancel();
    setState(() {
      _listening = false;
      _recognized = '';
      _statusMessage = null;
      _isError = false;
    });

    final availability = await widget.speechService.initialize(
      onError: (kind) {
        if (!mounted) return;
        _silenceTimer?.cancel();
        setState(() {
          _listening = false;
          _isError = true;
          _statusMessage = _errorMessage(kind);
        });
      },
    );

    if (!mounted) return;
    if (!availability.available) {
      setState(() {
        _listening = false;
        _isError = true;
        _statusMessage = _errorMessage(
          availability.error ?? SpeechErrorKind.unavailable,
        );
      });
      return;
    }

    setState(() => _listening = true);
    final locale = widget.isHindi ? 'hi_IN' : 'en_IN';

    // Guard against hanging forever on silent microphones.
    _silenceTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted || !_listening) return;
      widget.speechService.stop();
      if (_recognized.trim().isEmpty) {
        setState(() {
          _listening = false;
          _isError = true;
          _statusMessage = _errorMessage(SpeechErrorKind.silence);
        });
      } else {
        _handleFinalPhrase(_recognized);
      }
    });

    await widget.speechService.listen(
      localeId: locale,
      onResult: (text, isFinal) {
        if (!mounted) return;
        setState(() => _recognized = text);
        if (isFinal) {
          _silenceTimer?.cancel();
          _handleFinalPhrase(text);
        }
      },
    );
  }

  void _handleFinalPhrase(String text) {
    final result = FarmerVoiceRouter.resolve(text);
    final actionable =
        result.intent == VoiceIntentType.openEquipmentDetails ||
        result.intent == VoiceIntentType.openCategoryList ||
        result.intent == VoiceIntentType.openMyBookings;

    if (actionable) {
      setState(() {
        _listening = false;
        _isError = false;
        _statusMessage = result.message(isHindi: widget.isHindi);
      });
      Navigator.of(context).pop();
      widget.onNavigate(result);
      return;
    }

    setState(() {
      _listening = false;
      _isError = true;
      _statusMessage = result.message(isHindi: widget.isHindi);
    });
  }

  Future<void> _cancel() async {
    _silenceTimer?.cancel();
    await widget.speechService.cancel();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.isHindi;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: _listening ? 86 : 74,
                height: _listening ? 86 : 74,
                decoration: BoxDecoration(
                  color: _listening
                      ? AppTheme.primaryGreenSoft
                      : (_isError
                            ? AppTheme.dangerRedSoft
                            : AppTheme.primaryGreenSoft),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _listening
                        ? AppTheme.primaryGreen.withValues(alpha: 0.35)
                        : (_isError
                              ? AppTheme.dangerRed.withValues(alpha: 0.3)
                              : AppTheme.border),
                    width: _listening ? 2.5 : 1.5,
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: _listening
                          ? AppTheme.primaryGreen
                          : (_isError
                                ? AppTheme.dangerRed
                                : AppTheme.primaryGreen),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _listening
                          ? LucideIcons.mic
                          : (_isError ? LucideIcons.micOff : LucideIcons.mic),
                      size: 28,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _listening
                  ? (h ? 'सुन रहे हैं… बोलें' : 'Listening… speak now')
                  : (_isError
                        ? (h ? 'आवाज़ समझ नहीं आई' : 'Could not complete')
                        : (h ? 'वॉइस नेविगेशन' : 'Voice Navigation')),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            if (_recognized.isNotEmpty) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Text(
                  '“$_recognized”',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_statusMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _isError
                      ? AppTheme.dangerRedSoft
                      : AppTheme.primaryGreenSoft,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  border: Border.all(
                    color: _isError
                        ? AppTheme.dangerRed.withValues(alpha: 0.35)
                        : AppTheme.primaryGreen.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  _statusMessage!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: _isError
                        ? AppTheme.dangerRed
                        : AppTheme.primaryGreen,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (_listening && _recognized.isEmpty) ...[
              Text(
                h
                    ? 'उदाहरण: “मुझे ट्रैक्टर किराये पर चाहिए”, “सीड ड्रिल चाहिए”, “मेरी बुकिंग दिखाओ”'
                    : 'Try: “I want to rent a tractor”, “Show me a harvester”, “मेरी बुकिंग दिखाओ”',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_listening)
              OutlinedButton.icon(
                onPressed: _cancel,
                icon: const Icon(LucideIcons.x),
                label: Text(h ? 'रद्द करें' : 'Cancel'),
              )
            else ...[
              ElevatedButton.icon(
                onPressed: _startListening,
                icon: const Icon(LucideIcons.mic),
                label: Text(h ? 'फिर से बोलें' : 'Try Again'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onBrowseEquipment();
                },
                child: Text(h ? 'उपकरण देखें' : 'Browse Equipment'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
