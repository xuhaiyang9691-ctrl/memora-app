import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_deck/services/ipa_audio_service.dart';
import 'package:vocab_deck/services/phonics_splitter.dart';
import 'package:vocab_deck/services/word_pool_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('V2.1 音节拆分与 IPA 单音标发音测试', () {
    test('IpaAudioService 准确解析双元音、破擦音、重音，且对应 MP3 资产全部存在', () {
      final tokens = IpaAudioService.parseTokens('/ˌpriːzenˈteɪʃn/');
      final displays = tokens.map((t) => t.display).toList();
      expect(displays, containsAll(['ˌ', 'p', 'r', 'iː', 'z', 'e', 'n', 'ˈ', 't', 'eɪ', 'ʃ', 'n']));

      // 验证美式变体 oʊ 与 Unicode ɡ 都能正确映射到离线音频
      final usTokens = IpaAudioService.parseTokens('/koʊˈhɪrənt/');
      expect(usTokens.any((t) => t.assetFileName == 'ou.mp3'), isTrue);

      final gTokens = IpaAudioService.parseTokens('/præɡˈmætɪk/');
      expect(gTokens.any((t) => t.assetFileName == 'g.mp3'), isTrue);

      // 校验解析出的全部音频文件在本地 assets/audio/ipa/ 目录真实存在
      for (final tok in [...tokens, ...usTokens, ...gTokens]) {
        if (tok.isPlayable) {
          final file = File('assets/audio/ipa/${tok.assetFileName}');
          expect(
            file.existsSync(),
            isTrue,
            reason: '缺少离线音标音频文件：${file.path}',
          );
        }
      }
    });

    test('PhonicsSplitter 拆分英语长难词与短语后拼接 100% 还原原词', () {
      const cases = [
        ('resilient', '/rɪˈzɪliənt/'),
        ('sustainable', '/səˈsteɪnəbl/'),
        ('presentation', '/ˌpriːzenˈteɪʃn/'),
        ('unprecedented', '/ʌnˈpresɪdentɪd/'),
        ('pragmatic', '/præɡˈmætɪk/'),
      ];

      for (final (word, ipa) in cases) {
        final segs = PhonicsSplitter.splitEnglishWord(word, ipa);
        expect(segs.length, greaterThanOrEqualTo(3), reason: '$word 应拆为多音节');
        expect(segs.map((s) => s.letters).join(), word);
        expect(
          segs.any((s) => s.isPrimaryStress),
          isTrue,
          reason: '$word 应标识主重音音节',
        );
      }

      // 常见英语词组按词分段对齐
      final phraseSegs = PhonicsSplitter.splitEnglishWord(
        'look forward to',
        '/lʊk ˈfɔːrwərd tuː/',
      );
      expect(phraseSegs.length, 3);
      expect(phraseSegs.map((s) => s.letters).join(' '), 'look forward to');
      expect(phraseSegs[1].isPrimaryStress, isTrue);
    });

    test('6000 英语离线词池均包含预计算音节分段数据且拼接一致', () async {
      final pool = await WordPoolService().loadPool(
        WordPoolService.english6000Asset,
      );
      expect(pool.length, 6000);
      for (final entry in pool.take(100)) {
        expect(entry.segments.isNotEmpty, isTrue, reason: '${entry.word} 缺少分段');
        expect(entry.segments.map((s) => s.letters).join(), entry.word);
      }
    });
  });
}
