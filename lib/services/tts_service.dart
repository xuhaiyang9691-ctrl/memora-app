import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// 跨平台语音朗读服务（支持英音、美音、日语、法语、西语等）
class TtsService {
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  String? _currentLocale;
  String? _currentVoiceKey;
  double _speechRate = 0.48;
  List<Map<String, String>>? _cachedVoices;

  Future<List<Map<String, String>>> _loadAvailableVoices() async {
    if (_cachedVoices != null) return _cachedVoices!;
    final result = <Map<String, String>>[];
    try {
      final voices = await _tts.getVoices;
      if (voices is List) {
        for (final v in voices) {
          if (v is Map) {
            final name = (v['name'] ?? '').toString();
            final locale = (v['locale'] ?? '').toString();
            if (name.isNotEmpty && locale.isNotEmpty) {
              result.add({'name': name, 'locale': locale});
            }
          }
        }
      }
    } catch (_) {}
    _cachedVoices = result;
    return result;
  }

  /// 按语言前缀与期望声线关键词，自动在设备语音库中挑选最匹配的高质量女声/男声
  Future<void> _selectVoiceIfMatched({
    required String locale,
    required List<String> preferredKeywords,
    required String voiceKey,
  }) async {
    if (_currentVoiceKey == voiceKey) return;
    _currentVoiceKey = voiceKey;
    try {
      final voices = await _loadAvailableVoices();
      if (voices.isEmpty) return;
      final normLocale = locale.toLowerCase().replaceAll('_', '-');
      final langPrefix = normLocale.split('-').first;

      final exactMatches = voices.where((v) {
        final vl = v['locale']!.toLowerCase().replaceAll('_', '-');
        return vl == normLocale || vl.startsWith(normLocale);
      }).toList();
      final candidates = exactMatches.isNotEmpty
          ? exactMatches
          : voices
              .where((v) =>
                  v['locale']!.toLowerCase().startsWith(langPrefix))
              .toList();
      if (candidates.isEmpty) return;

      Map<String, String>? best;
      for (final kw in preferredKeywords) {
        for (final v in candidates) {
          if (v['name']!.toLowerCase().contains(kw.toLowerCase())) {
            best = v;
            break;
          }
        }
        if (best != null) break;
      }
      best ??= candidates.first;
      await _tts.setVoice(best);
    } catch (_) {}
  }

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
    double? pitch,
    List<String>? preferredVoices,
    String? voiceKey,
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

      final keywords = preferredVoices ??
          (locale.toLowerCase().startsWith('ja')
              ? const [
                  'nanami',
                  'shiori',
                  'mayu',
                  'aoi',
                  'kyoko',
                  'o-ren',
                  'haruka',
                  'sayaka',
                  'female',
                ]
              : const <String>[]);
      if (keywords.isNotEmpty) {
        await _selectVoiceIfMatched(
          locale: locale,
          preferredKeywords: keywords,
          voiceKey: voiceKey ?? '$locale:${keywords.first}',
        );
      }
      await _tts.setPitch((pitch ?? (locale.toLowerCase().startsWith('ja') ? 1.06 : 1.0)).clamp(0.7, 1.35));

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
    double? pitch,
    List<String>? preferredVoices,
    String? voiceKey,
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
      if (preferredVoices != null && preferredVoices.isNotEmpty) {
        await _selectVoiceIfMatched(
          locale: locale,
          preferredKeywords: preferredVoices,
          voiceKey: voiceKey ?? '$locale:${preferredVoices.first}',
        );
      }
      await _tts.setPitch((pitch ?? 1.0).clamp(0.7, 1.35));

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
