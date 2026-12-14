import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Unified Text-to-Speech (TTS) and Speech-to-Text (STT) service for Bee.
/// Reuses the single `flutter_tts` instance and adds `speech_to_text` so there
/// are no duplicate voice services in the application.
class VoiceService {
  VoiceService({
    FlutterTts? tts,
    SpeechToText? speechToText,
  }) : _tts = tts ?? FlutterTts(),
       _stt = speechToText ?? SpeechToText();

  final FlutterTts _tts;
  final SpeechToText _stt;

  bool _ttsInitialized = false;
  bool _ttsUnavailable = false;
  bool _sttInitialized = false;
  bool _isSpeaking = false;
  bool _isListening = false;
  VoidCallback? _onComplete;

  bool get isSpeaking => _isSpeaking;
  bool get isListening => _isListening;

  Future<void> init({
    double speechRate = 0.5,
    double volume = 1.0,
    VoidCallback? onComplete,
  }) async {
    _onComplete = onComplete;
    if (_ttsInitialized || _ttsUnavailable) return;
    try {
      await _tts.setLanguage('en-US');
      await _tts.setPitch(1.0);
      await _tts.setSpeechRate(speechRate);
      await _tts.setVolume(volume.clamp(0.0, 1.0));
      _tts.setCompletionHandler(() {
        _isSpeaking = false;
        _onComplete?.call();
      });
      _tts.setCancelHandler(() {
        _isSpeaking = false;
        _onComplete?.call();
      });
      _tts.setErrorHandler((_) {
        _isSpeaking = false;
        _onComplete?.call();
      });
      _ttsInitialized = true;
    } catch (e) {
      _ttsUnavailable = true;
      debugPrint('VoiceService TTS init skipped: $e');
    }
  }

  Future<void> setSpeechRate(double rate) async {
    if (!_ttsInitialized) return;
    try {
      await _tts.setSpeechRate(rate);
    } catch (_) {}
  }

  Future<void> setVolume(double volume) async {
    if (!_ttsInitialized) return;
    try {
      await _tts.setVolume(volume.clamp(0.0, 1.0));
    } catch (_) {}
  }

  Future<void> speak(
    String text, {
    double speechRate = 0.5,
    double volume = 1.0,
  }) async {
    if (text.trim().isEmpty) return;
    await init(
      speechRate: speechRate,
      volume: volume,
      onComplete: _onComplete,
    );
    if (_ttsUnavailable) {
      _isSpeaking = false;
      _onComplete?.call();
      return;
    }
    try {
      await stopListening();
      await _tts.stop();
      await _tts.setSpeechRate(speechRate);
      await _tts.setVolume(volume.clamp(0.0, 1.0));
      _isSpeaking = true;
      await _tts.speak(text);
    } catch (e) {
      _ttsUnavailable = true;
      debugPrint('VoiceService speak fallback: $e');
      _isSpeaking = false;
      _onComplete?.call();
    }
  }

  Future<void> stop() async {
    _isSpeaking = false;
    if (!_ttsInitialized) return;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<bool> initSpeech({
    ValueChanged<String>? onError,
    ValueChanged<String>? onStatus,
  }) async {
    if (_sttInitialized) return true;
    try {
      final available = await _stt.initialize(
        onError: (err) {
          _isListening = false;
          onError?.call(err.errorMsg);
        },
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _isListening = false;
          }
          onStatus?.call(status);
        },
      );
      _sttInitialized = available;
      return available;
    } catch (e) {
      debugPrint('VoiceService STT init unavailable: $e');
      onError?.call('Speech recognition is unavailable on this device.');
      return false;
    }
  }

  Future<bool> startListening({
    required ValueChanged<String> onPartialResult,
    required ValueChanged<String> onFinalResult,
    ValueChanged<String>? onError,
    VoidCallback? onDone,
  }) async {
    await stop();
    final ready = await initSpeech(
      onError: onError,
      onStatus: (status) {
        if (status == 'done' || status == 'notListening') {
          onDone?.call();
        }
      },
    );
    if (!ready) return false;

    try {
      _isListening = true;
      await _stt.listen(
        onResult: (result) {
          final words = result.recognizedWords.trim();
          if (words.isEmpty) return;
          if (result.finalResult) {
            _isListening = false;
            onFinalResult(words);
          } else {
            onPartialResult(words);
          }
        },
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.confirmation,
          partialResults: true,
          cancelOnError: true,
          listenFor: const Duration(seconds: 15),
          pauseFor: const Duration(seconds: 3),
        ),
      );
      return true;
    } catch (e) {
      _isListening = false;
      debugPrint('VoiceService startListening error: $e');
      onError?.call('Could not start microphone listening.');
      return false;
    }
  }

  Future<void> stopListening() async {
    if (!_isListening) return;
    _isListening = false;
    try {
      await _stt.stop();
    } catch (_) {}
  }

  Future<void> cancelListening() async {
    if (!_isListening) return;
    _isListening = false;
    try {
      await _stt.cancel();
    } catch (_) {}
  }
}
