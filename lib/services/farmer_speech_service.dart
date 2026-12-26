import 'package:speech_to_text/speech_to_text.dart';

enum SpeechErrorKind {
  permissionDenied,
  unavailable,
  silence,
  networkError,
  unknown,
}

class SpeechAvailability {
  final bool available;
  final SpeechErrorKind? error;

  const SpeechAvailability({required this.available, this.error});
}

/// Abstract adapter over on-device speech recognition so widget tests can
/// test Hindi/mixed commands, silence, cancellation, and permission errors.
abstract class FarmerSpeechService {
  Future<SpeechAvailability> initialize({
    required void Function(SpeechErrorKind error) onError,
  });

  Future<void> listen({
    required String localeId,
    required void Function(String text, bool isFinal) onResult,
  });

  Future<void> stop();
  Future<void> cancel();
}

class DeviceFarmerSpeechService implements FarmerSpeechService {
  DeviceFarmerSpeechService([SpeechToText? stt]) : _stt = stt ?? SpeechToText();

  final SpeechToText _stt;

  @override
  Future<SpeechAvailability> initialize({
    required void Function(SpeechErrorKind error) onError,
  }) async {
    try {
      final hasPermission = await _stt.hasPermission;
      final ok = await _stt.initialize(
        onError: (err) {
          final msg = err.errorMsg.toLowerCase();
          if (msg.contains('permission')) {
            onError(SpeechErrorKind.permissionDenied);
          } else if (msg.contains('no_match') || msg.contains('timeout')) {
            onError(SpeechErrorKind.silence);
          } else if (msg.contains('network')) {
            onError(SpeechErrorKind.networkError);
          } else {
            onError(SpeechErrorKind.unknown);
          }
        },
      );
      if (!ok) {
        return SpeechAvailability(
          available: false,
          error: hasPermission
              ? SpeechErrorKind.unavailable
              : SpeechErrorKind.permissionDenied,
        );
      }
      return const SpeechAvailability(available: true);
    } catch (_) {
      return const SpeechAvailability(
        available: false,
        error: SpeechErrorKind.unavailable,
      );
    }
  }

  @override
  Future<void> listen({
    required String localeId,
    required void Function(String text, bool isFinal) onResult,
  }) async {
    await _stt.listen(
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        listenFor: const Duration(seconds: 8),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
      ),
      onResult: (res) => onResult(res.recognizedWords, res.finalResult),
    );
  }

  @override
  Future<void> stop() => _stt.stop();

  @override
  Future<void> cancel() => _stt.cancel();
}
