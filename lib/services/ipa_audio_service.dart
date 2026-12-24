import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../models/phonics_segment.dart';

/// 离线 46 国际音标（IPA）独立真人发音引擎
/// 支持点击任意单个音标播放标准真人单音、连播整个音节以及全词逐音拼读
class IpaAudioService {
  static const Map<String, String> _symbolToAsset = {
    // 双元音（最长优先匹配）
    'eɪ': 'ei.mp3',
    'aɪ': 'ai.mp3',
    'ɔɪ': 'oi.mp3',
    'aʊ': 'au.mp3',
    'əʊ': 'ou.mp3',
    'oʊ': 'ou.mp3', // 美式变体 -> ou.mp3
    'ɪə': 'ia.mp3',
    'eə': 'ea.mp3',
    'ɛə': 'ea.mp3',
    'ʊə': 'ua.mp3',
    // 长元音与卷舌元音变体
    'iː': 'i_long.mp3',
    'ɑː': 'aa_long.mp3',
    'ɔː': 'aw_long.mp3',
    'uː': 'u_long.mp3',
    'ɜː': 'er_long.mp3',
    'ɝ': 'er_long.mp3',
    'ɚ': 'schwa.mp3',
    // 短元音
    'ɪ': 'ih.mp3',
    'i': 'i_short.mp3',
    'e': 'e.mp3',
    'ɛ': 'e.mp3',
    'æ': 'ae.mp3',
    'ɒ': 'o_short.mp3',
    'ɑ': 'aa_long.mp3',
    'ɔ': 'aw_long.mp3',
    'o': 'ou.mp3',
    'a': 'ah.mp3',
    'ʊ': 'uh.mp3',
    'u': 'u_short.mp3',
    'ʌ': 'ah.mp3',
    'ə': 'schwa.mp3',
    'ɜ': 'er_long.mp3',
    // 破擦音（双字符辅音）
    'tʃ': 'ch.mp3',
    'dʒ': 'jh.mp3',
    // 单字符辅音
    'p': 'p.mp3',
    'b': 'b.mp3',
    't': 't.mp3',
    'd': 'd.mp3',
    'k': 'k.mp3',
    'g': 'g.mp3',
    'ɡ': 'g.mp3', // Unicode IPA ɡ -> g.mp3
    'f': 'f.mp3',
    'v': 'v.mp3',
    'θ': 'th_voiceless.mp3',
    'ð': 'th_voiced.mp3',
    's': 's.mp3',
    'z': 'z.mp3',
    'ʃ': 'sh.mp3',
    'ʒ': 'zh.mp3',
    'm': 'm.mp3',
    'n': 'n.mp3',
    'ŋ': 'ng.mp3',
    'l': 'l.mp3',
    'r': 'r.mp3',
    'j': 'j.mp3',
    'w': 'w.mp3',
    'h': 'h.mp3',
  };

  static final List<String> _sortedKeys = _symbolToAsset.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));

  AudioPlayer? _player;
  bool _audioContextConfigured = false;
  int _sequenceEpoch = 0;

  AudioPlayer _ensurePlayer() {
    final player = _player ??= AudioPlayer();
    if (!_audioContextConfigured && !kIsWeb) {
      _audioContextConfigured = true;
      // 配置允许与系统 TTS 共存混音，避免在 iOS/iPadOS/Android 上播完单音标后静音后续的整词合读
      player
          .setAudioContext(
            AudioContext(
              iOS: AudioContextIOS(
                category: AVAudioSessionCategory.playback,
                options: const {
                  AVAudioSessionOptions.mixWithOthers,
                  AVAudioSessionOptions.duckOthers,
                },
              ),
              android: const AudioContextAndroid(
                isSpeakerphoneOn: false,
                stayAwake: false,
                contentType: AndroidContentType.speech,
                usageType: AndroidUsageType.assistanceSonification,
                audioFocus: AndroidAudioFocus.none,
              ),
            ),
          )
          .catchError((_) {});
    }
    return player;
  }

  /// 将一段 IPA 文本精准拆解为可逐个点击发声的原子音标符号列表
  static List<IpaSymbolToken> parseTokens(String rawIpa) {
    if (rawIpa.trim().isEmpty) return const [];
    final normalized = rawIpa
        .trim()
        .split(';')
        .first
        .replaceAll('/', '')
        .replaceAll('[', '')
        .replaceAll(']', '')
        .replaceAll("'", 'ˈ')
        .replaceAll(':', 'ː')
        .replaceAll(RegExp(r'\([^)]*\)'), '');

    final result = <IpaSymbolToken>[];
    int i = 0;
    while (i < normalized.length) {
      final ch = normalized[i];
      if (ch == 'ˈ' || ch == 'ˌ') {
        result.add(IpaSymbolToken(display: ch, isStressMark: true));
        i += 1;
        continue;
      }
      if (ch == ' ' || ch == '.' || ch == '·' || ch == '-') {
        i += 1;
        continue;
      }

      String? matchedKey;
      for (final key in _sortedKeys) {
        if (normalized.startsWith(key, i)) {
          matchedKey = key;
          break;
        }
      }

      if (matchedKey != null) {
        result.add(
          IpaSymbolToken(
            display: matchedKey,
            assetFileName: _symbolToAsset[matchedKey],
          ),
        );
        i += matchedKey.length;
      } else {
        i += 1;
      }
    }
    return result;
  }

  /// 播放单个音标的标准离线真人音频
  Future<void> playSymbol(IpaSymbolToken token) async {
    final fileName = token.assetFileName;
    if (fileName == null) return;
    _sequenceEpoch += 1;
    await _playAssetOnce(fileName);
  }

  /// 依次播放一组音标符号（通过 [onHighlightIndex] 实时回调当前正在朗读的索引以驱动动画高亮）
  Future<bool> playTokenSequence(
    List<IpaSymbolToken> tokens, {
    void Function(int index)? onHighlightIndex,
    Duration gap = const Duration(milliseconds: 90),
  }) async {
    final epoch = ++_sequenceEpoch;
    try {
      for (int i = 0; i < tokens.length; i++) {
        if (epoch != _sequenceEpoch) return false;
        final token = tokens[i];
        if (!token.isPlayable) continue;
        onHighlightIndex?.call(i);
        await _playAssetOnce(token.assetFileName!, waitComplete: true);
        if (epoch != _sequenceEpoch) return false;
        if (gap > Duration.zero) {
          await Future<void>.delayed(gap);
        }
      }
      if (epoch == _sequenceEpoch) {
        onHighlightIndex?.call(-1);
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('IPA 音标序列播放异常: $e');
      if (epoch == _sequenceEpoch) {
        onHighlightIndex?.call(-1);
      }
      return false;
    }
  }

  /// 停止当前正在播放的音标单音或连读队列
  Future<void> stop() async {
    _sequenceEpoch += 1;
    final player = _player;
    if (player == null) return;
    try {
      await player.stop();
    } catch (e) {
      debugPrint('停止 IPA 音频失败: $e');
    }
  }

  Future<void> _playAssetOnce(
    String fileName, {
    bool waitComplete = false,
  }) async {
    try {
      final player = _ensurePlayer();
      await player.stop();
      Completer<void>? completer;
      StreamSubscription<void>? sub;
      if (waitComplete) {
        completer = Completer<void>();
        sub = player.onPlayerComplete.listen((_) {
          if (!(completer?.isCompleted ?? true)) {
            completer?.complete();
          }
        });
      }

      await player.play(AssetSource('audio/ipa/$fileName'));

      if (completer != null) {
        await completer.future.timeout(
          const Duration(milliseconds: 1400),
          onTimeout: () {},
        );
        await sub?.cancel();
      }
    } catch (e) {
      debugPrint('播放 IPA 音标音频失败 ($fileName): $e');
    }
  }

  void dispose() {
    _sequenceEpoch += 1;
    _player?.dispose();
    _player = null;
  }
}
