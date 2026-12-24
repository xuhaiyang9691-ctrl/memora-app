import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_deck/models/vocab_card.dart';
import 'package:vocab_deck/models/vocab_deck.dart';
import 'package:vocab_deck/services/dictionary_search_service.dart';
import 'package:vocab_deck/services/sm2_service.dart';
import 'package:vocab_deck/services/translation_service.dart';
import 'package:vocab_deck/services/word_pool_service.dart';
import 'package:vocab_deck/state/vocab_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('V3.0.0 核心特性测试', () {
    test('查词离线词池保持完整不动（8000英语/2000短语/3000日语 + 1000 CEFR A1），学习模块接入 CEFR A1 每日更新', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 1. 验证查词/翻译用的 2000 英语短语词池与 1000 CEFR A1 词池均完整可用
      final phrasePool =
          await store.wordPool.loadPool(WordPoolService.englishPhrasesAsset);
      expect(phrasePool.length, 2000);
      final cefrPool =
          await store.wordPool.loadPool(WordPoolService.cefrA1Asset);
      expect(cefrPool.length, 1000);
      expect(
        cefrPool.take(5).map((e) => e.word).toList(),
        ['lunch', 'sandwich', 'rice', 'soup', 'fruit'],
      );
      int splitCount = 0;
      for (final entry in cefrPool) {
        expect(entry.word.trim().isNotEmpty, isTrue);
        expect(entry.phonetic.trim().isNotEmpty, isTrue);
        expect(entry.meaning.trim().isNotEmpty, isTrue);
        expect(entry.example.trim().isNotEmpty, isTrue);
        expect(entry.note, isEmpty);
        expect(entry.segments, isNotEmpty);
        final rebuilt = StringBuffer();
        for (int i = 0; i < entry.segments.length; i++) {
          if (i > 0 && entry.segments[i].startsNewWord) rebuilt.write(' ');
          rebuilt.write(entry.segments[i].letters);
        }
        expect(rebuilt.toString(), entry.word);
        if (entry.segments.length >= 2) splitCount += 1;
      }
      expect(splitCount, greaterThanOrEqualTo(995));

      // 2. 验证 deck_cefr_a1 已绑定 1000 词池并释放首批 20 条
      final cefrDeck = store.deckById('deck_cefr_a1')!;
      expect(cefrDeck.name, 'CEFR A1（零基础生存）');
      expect(cefrDeck.dailyAutoUpdate, isTrue);
      expect(cefrDeck.poolTotalCount, 1000);
      expect(cefrDeck.poolReleasedCount, 20);
      expect(store.cardsInDeck('deck_cefr_a1').length, 20);

      // 3. 未完成本批练习时，次日不会更新
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final notUpdated = await store.checkAndRunDailyAutoUpdates(now: tomorrow);
      expect(notUpdated, isEmpty);
      expect(store.cardsInDeck('deck_cefr_a1').length, 20);

      // 4. 今日完成本批 20 条练习 + 选词快测 + 拼写听写后，次日自动解锁下一批 (+20 -> 40)
      final today = DateTime.now();
      for (final cardId in cefrDeck.currentBatchCardIds) {
        await store.submitSm2Review(cardId, ReviewQuality.good, now: today);
      }
      await store.markQuizSessionCompleted(
        isSpelling: false,
        deckId: 'deck_cefr_a1',
        now: today,
      );
      await store.markQuizSessionCompleted(
        isSpelling: true,
        deckId: 'deck_cefr_a1',
        now: today,
      );
      final sameDay = await store.checkAndRunDailyAutoUpdates(now: today);
      expect(sameDay, isEmpty);

      final nextDay = await store.checkAndRunDailyAutoUpdates(now: tomorrow);
      expect(nextDay.length, 1);
      expect(store.cardsInDeck('deck_cefr_a1').length, 40);
      expect(store.deckById('deck_cefr_a1')!.poolReleasedCount, 40);

      // 5. 自由修改每日学习数量时实时同步生效
      await store.updateDailyLearningCount(15, syncToAutoUpdateDecks: true);
      expect(store.deckById('deck_cefr_a1')!.dailyBatchSize, 15);
      expect(
        store.dailyBatchStatusForDeck('deck_cefr_a1')!.totalCount,
        15,
      );
    });

    test('全库查词接通英语 6000 词、常见词组 1000 条、日语 3000 词及用户自定义卡片', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 用户新增一个自定义单词，确保也能被查词检索到
      final customDeck = await store.addDeck(
        name: 'V3测试词库',
        description: '验证自定义词条接入查词',
        language: DeckLanguage.english,
        category: DeckCategory.custom,
        colorValue: 0xFF4F46E5,
      );
      await store.addCard(
        deckId: customDeck.id,
        word: 'serendipity',
        phonetic: '/ˌserənˈdɪpəti/',
        meaning: '意外发现珍奇事物的运气',
      );

      final searchService = DictionarySearchService(wordPool: store.wordPool);
      final totalIndex = await searchService.getTotalIndexCount(store);
      expect(totalIndex, greaterThanOrEqualTo(9500));

      // 英文单词查询
      final enWord = await searchService.search('resilient', store);
      expect(enWord, isNotEmpty);
      expect(enWord.first.word.toLowerCase(), 'resilient');

      // 英文短语查询
      final enPhrase = await searchService.search('come up with', store);
      expect(enPhrase, isNotEmpty);
      expect(
        enPhrase.any((e) => e.word.toLowerCase().contains('come up with')),
        isTrue,
      );

      // 中文反查英文/短语（含日常基础词“你好”与高频词“坚持”）
      final helloZh = await searchService.search('你好', store);
      expect(helloZh, isNotEmpty);
      expect(helloZh.any((e) => e.word.toLowerCase() == 'hello'), isTrue);

      final zhQuery = await searchService.search('坚持', store);
      expect(zhQuery, isNotEmpty);
      expect(zhQuery.any((e) => e.meaning.contains('坚持')), isTrue);

      // 日语查询
      final jaQuery = await searchService.search('習慣', store);
      expect(jaQuery, isNotEmpty);

      // 用户自定义卡片查询（且标记已存在 existingCardId）
      final customRes = await searchService.search('serendipity', store);
      expect(customRes, isNotEmpty);
      expect(customRes.first.existingCardId, isNotNull);
    });

    test('离线翻译引擎支持语种检测、英译中（含短语与逐词拆解）、中译英与日译中', () async {
      final translator = TranslationService();

      // 自动语种检测
      expect(
        TranslationService.detectLanguage('Hello world'),
        TranslateLang.en,
      );
      expect(
        TranslationService.detectLanguage('你好世界'),
        TranslateLang.zh,
      );
      expect(
        TranslationService.detectLanguage('ありがとうございます'),
        TranslateLang.ja,
      );

      // 离线英译中（短语/句子 + 逐词拆解）
      final en2zh = await translator.translate(
        text: 'never give up',
        from: TranslateLang.auto,
        to: TranslateLang.zh,
        mode: TranslateEngineMode.offline,
      );
      expect(en2zh.isOffline, isTrue);
      expect(en2zh.translatedText.trim().isNotEmpty, isTrue);
      expect(en2zh.breakdowns, isNotEmpty);

      // 离线中译英
      final zh2en = await translator.translate(
        text: '重要',
        from: TranslateLang.auto,
        to: TranslateLang.auto,
        mode: TranslateEngineMode.offline,
      );
      expect(zh2en.isOffline, isTrue);
      expect(zh2en.sourceLang, TranslateLang.zh);
      expect(zh2en.targetLang, TranslateLang.en);
      expect(zh2en.translatedText.trim().isNotEmpty, isTrue);

      // 离线日译中
      final ja2zh = await translator.translate(
        text: '習慣',
        from: TranslateLang.ja,
        to: TranslateLang.zh,
        mode: TranslateEngineMode.offline,
      );
      expect(ja2zh.isOffline, isTrue);
      expect(ja2zh.translatedText.trim().isNotEmpty, isTrue);
    });
  });
}
