import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// 跨平台语音朗读服务（支持英音、美音、日语、法语、西语等）
class TtsService {
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  String? _currentLocale;
  double _speechRate = 0.48;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    try {
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.setSpeechRate(_speechRate);
      // 在 iOS 上允许在静音模式下外放音频（可忽略不支持平台的错误）
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await _tts.setSharedInstance(true);
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [
            IosTextToSpeechAudioCategoryOptions.allowBluetooth,
            IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          ],
          IosTextToSpeechAudioMode.defaultMode,
        );
      }
      _initialized = true;
    } catch (e) {
      debugPrint('TTS 初始化失败（设备可能不支持语音引擎）: $e');
    }
  }

  /// 更新语速
  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(0.25, 0.85);
    try {
      await _ensureInitialized();
      await _tts.setSpeechRate(_speechRate);
    } catch (e) {
      debugPrint('TTS 设置语速失败: $e');
    }
  }

  /// 朗读指定文本，返回是否成功触发朗读
  Future<bool> speak(
    String text, {
    required String locale,
    double? speechRate,
  }) async {
    final cleaned = _cleanTextForSpeech(text);
    if (cleaned.isEmpty) return false;

    try {
      await _ensureInitialized();
      await _tts.stop();

      if (speechRate != null && (speechRate - _speechRate).abs() > 0.01) {
        _speechRate = speechRate.clamp(0.25, 0.85);
        await _tts.setSpeechRate(_speechRate);
      }

      if (_currentLocale != locale) {
        await _tts.setLanguage(locale);
        _currentLocale = locale;
      }

      await _tts.speak(cleaned);
      return true;
    } catch (e) {
      debugPrint('TTS 朗读失败 ($locale): $e');
      return false;
    }
  }

  /// 朗读指定文本并等待播放结束（用于音节合读与整词连读顺序衔接）
  Future<bool> speakAndWait(
    String text, {
    required String locale,
    double? speechRate,
    Duration timeout = const Duration(milliseconds: 2400),
  }) async {
    final cleaned = _cleanTextForSpeech(text);
    if (cleaned.isEmpty) return false;

    try {
      await _ensureInitialized();
      await _tts.stop();

      if (speechRate != null && (speechRate - _speechRate).abs() > 0.01) {
        _speechRate = speechRate.clamp(0.25, 0.85);
        await _tts.setSpeechRate(_speechRate);
      }

      if (_currentLocale != locale) {
        await _tts.setLanguage(locale);
        _currentLocale = locale;
      }

      try {
        await _tts.awaitSpeakCompletion(true);
      } catch (_) {}

      await _tts.speak(cleaned).timeout(timeout, onTimeout: () {});
      return true;
    } catch (e) {
      debugPrint('TTS 顺序朗读失败 ($locale): $e');
      return false;
    } finally {
      try {
        await _tts.awaitSpeakCompletion(false);
      } catch (_) {}
    }
  }

  /// 停止当前朗读
  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (e) {
      debugPrint('TTS 停止失败: $e');
    }
  }

  /// 清理文本中可能干扰语音合成的括号注释
  String _cleanTextForSpeech(String raw) {
    return raw
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
