import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// 跨平台实时语音识别服务（支持 Android、iOS 与 Chrome Web 实时语音转文字）
class VoiceInputService {
  final SpeechToText _speech = SpeechToText();
  bool _initialized = false;

  bool get isListening => _speech.isListening;

  Future<bool> ensureInitialized({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async {
    if (_initialized) return true;
    try {
      _initialized = await _speech.initialize(
        onStatus: (s) => onStatus?.call(s),
        onError: (e) => onError?.call(e.errorMsg),
      );
      return _initialized;
    } catch (e) {
      debugPrint('语音识别初始化失败: $e');
      return false;
    }
  }

  /// 开始实时流式语音识别
  Future<bool> startListening({
    required String localeId,
    required void Function(String recognizedWords, bool isFinal) onResult,
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async {
    final ready = await ensureInitialized(
      onStatus: onStatus,
      onError: onError,
    );
    if (!ready) return false;

    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        partialResults: true,
        cancelOnError: true,
      ),
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
    );
    return true;
  }

  Future<void> stop() async {
    try {
      await _speech.stop();
    } catch (_) {}
  }
}
