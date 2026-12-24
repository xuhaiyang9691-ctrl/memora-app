import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 日语专属高清神经网络离线发音引擎（ja-JP-NanamiNeural 温柔甜美女声）
/// 内置全部 104 个五十音 + 200 个零基础必背词 + 易混对比词的离线 MP3 音频，
/// 彻底告别系统 TTS 机械音与浏览器无日语语音包报错；若遇到长句/动态词则优雅回退 TTS。
class JaAudioService {
  static const String _manifestAsset = 'assets/audio/ja/manifest.json';

  Map<String, String>? _manifest;
  AudioPlayer? _player;
  bool _audioContextConfigured = false;

  Future<Map<String, String>> _loadManifest() async {
    if (_manifest != null) return _manifest!;
    try {
      final raw = await rootBundle.loadString(_manifestAsset);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      _manifest = decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (e) {
      debugPrint('加载日语离线语音索引失败: $e');
      _manifest = const {};
    }
    return _manifest!;
  }

  AudioPlayer _ensurePlayer() {
    final player = _player ??= AudioPlayer();
    if (!_audioContextConfigured && !kIsWeb) {
      _audioContextConfigured = true;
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
                usageType: AndroidUsageType.media,
                audioFocus: AndroidAudioFocus.gainTransientMayDuck,
              ),
            ),
          )
          .catchError((_) {});
    }
    return player;
  }

  /// 查找并播放指定日语假名/单词对应声线的离线高清音频。
  /// [assetFolder] 可切换 'audio/ja'（Nanami柔声） / 'audio/ja_sweet'（软糯娇柔甜声） / 'audio/ja_keita'（清爽东京男声）
  /// 返回 true 表示已由高清离线音频播放；返回 false 表示词表外文本或选了系统 TTS（优雅回退 TTS）。
  Future<bool> playIfAvailable(
    String text, {
    String? assetFolder = 'audio/ja',
    bool slow = false,
  }) async {
    if (assetFolder == null || assetFolder.isEmpty) return false;
    final key = text.trim();
    if (key.isEmpty) return false;

    final map = await _loadManifest();
    final primaryKey = key.split('/').first.trim();
    final fileName = map[key] ?? map[primaryKey];
    if (fileName == null || fileName.isEmpty) return false;

    try {
      final player = _ensurePlayer();
      await player.stop();
      await player.setPlaybackRate(slow ? 0.76 : 1.0);
      await player.play(AssetSource('$assetFolder/$fileName'));
      return true;
    } catch (e) {
      debugPrint('播放日语高清音频失败 ($assetFolder/$fileName): $e');
      return false;
    }
  }

  Future<void> stop() async {
    final player = _player;
    if (player == null) return;
    try {
      await player.stop();
    } catch (_) {}
  }

  void dispose() {
    _player?.dispose();
    _player = null;
  }
}
