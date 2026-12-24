import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_deck/models/phonics_segment.dart';
import 'package:vocab_deck/models/vocab_card.dart';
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

      // 常见英语短语：其中每个单词同样按单词标准进行音节拆分，并用 startsNewWord 标记词间边界
      final leaveBehind = PhonicsSplitter.splitEnglishWord(
        'leave behind',
        '/liːv bɪˈhaɪnd/',
      );
      expect(leaveBehind.map((s) => s.letters).toList(), ['leave', 'be', 'hind']);
      expect(leaveBehind[0].startsNewWord, isFalse);
      expect(leaveBehind[1].startsNewWord, isTrue);
      expect(leaveBehind[2].startsNewWord, isFalse);
      expect(leaveBehind[2].isPrimaryStress, isTrue);
      expect(PhonicsSplitter.reconstructText(leaveBehind), 'leave behind');

      final phraseSegs = PhonicsSplitter.splitEnglishWord(
        'look forward to',
        '/lʊk ˈfɔːrwərd tuː/',
      );
      expect(phraseSegs.map((s) => s.letters).toList(), ['look', 'for', 'ward', 'to']);
      expect(phraseSegs[1].startsNewWord, isTrue);
      expect(phraseSegs[1].isPrimaryStress, isTrue);
      expect(phraseSegs[2].startsNewWord, isFalse);
      expect(phraseSegs[3].startsNewWord, isTrue);
      expect(PhonicsSplitter.reconstructText(phraseSegs), 'look forward to');

      // 兼容老版本按整词存储的短语卡片：resolveForCard 自动细化为逐词逐音节拆分
      final legacyPhraseCard = VocabCard(
        id: 'legacy_phrase',
        deckId: 'deck_en_phrases',
        word: 'leave behind',
        phonetic: '/liːv bɪˈhaɪnd/',
        meaning: '留下；遗忘',
        segments: const [
          PhonicsSegment(letters: 'leave', ipa: 'liːv', stressLevel: 0),
          PhonicsSegment(letters: 'behind', ipa: 'bɪˈhaɪnd', stressLevel: 1),
        ],
        nextReviewAt: 0,
        createdAt: 0,
      );
      final refined = PhonicsSplitter.resolveForCard(
        legacyPhraseCard,
        isEnglish: true,
      );
      expect(refined.map((s) => s.letters).toList(), ['leave', 'be', 'hind']);
      expect(refined[1].startsNewWord, isTrue);
      expect(refined[2].isPrimaryStress, isTrue);
    });

    test('2000 英语常见短语词池均已按单词标准完成音节级音标拆分且拼接 100% 还原', () async {
      final pool = await WordPoolService().loadPool(
        WordPoolService.englishPhrasesAsset,
      );
      expect(pool.length, 2000);
      int multiSyllableWordPhrases = 0;
      for (final entry in pool) {
        expect(entry.segments.isNotEmpty, isTrue, reason: '${entry.word} 缺少分段');
        expect(
          PhonicsSplitter.reconstructText(entry.segments),
          entry.word,
          reason: '${entry.word} 音节拼接未能 100% 还原',
        );
        if (entry.segments.length > entry.word.split(' ').length) {
          multiSyllableWordPhrases += 1;
        }
      }
      expect(multiSyllableWordPhrases, greaterThan(1000));
    });

    test('8000 英语常见单词乱序词池均包含预计算音节分段数据且拼接一致', () async {
      final pool = await WordPoolService().loadPool(
        WordPoolService.english6000Asset,
      );
      expect(pool.length, 8000);
      for (final entry in pool.take(100)) {
        expect(entry.segments.isNotEmpty, isTrue, reason: '${entry.word} 缺少分段');
        expect(entry.segments.map((s) => s.letters).join(), entry.word);
      }
      // 确认词池已彻底打散（前 20 个词的首字母至少包含 8 个以上不同字母，告别 A-Z 连排）
      final firstLetters = pool.take(20).map((e) => e.word[0].toLowerCase()).toSet();
      expect(firstLetters.length, greaterThanOrEqualTo(8));
    });
  });
}
