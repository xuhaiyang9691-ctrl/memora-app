import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_deck/data/seed_phrases.dart';
import 'package:vocab_deck/models/study_stats.dart';
import 'package:vocab_deck/models/vocab_card.dart';
import 'package:vocab_deck/models/vocab_deck.dart';
import 'package:vocab_deck/services/cloud_sync_service.dart';
import 'package:vocab_deck/services/sm2_service.dart';
import 'package:vocab_deck/state/vocab_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('V2.0 核心特性测试', () {
    test('常见英语词组词库 60 条均包含音标读音、中文解释与常见造句', () {
      final phrases = SeedPhrases.buildCards();
      expect(phrases.length, 60);
      for (final p in phrases) {
        expect(p.word.trim().isNotEmpty, isTrue);
        expect(p.phonetic.trim().isNotEmpty, isTrue, reason: '${p.word} 缺少音标读音');
        expect(p.meaning.trim().isNotEmpty, isTrue, reason: '${p.word} 缺少中文解释');
        expect(p.example.trim().isNotEmpty, isTrue, reason: '${p.word} 缺少英文造句');
        expect(
          p.exampleTranslation.trim().isNotEmpty,
          isTrue,
          reason: '${p.word} 缺少造句翻译',
        );
      }
    });

    test('每日自动更新：CEFR A1（零基础生存）1000 词未完成三关次日不更新，通关后次日自动解锁下一批', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 学习模块清空旧词库后仅保留 CEFR A1（零基础生存）1,000 词，严格按 CSV 原顺序排布且无预填 AI 助记
      expect(store.decks.length, 1);
      final cefrDeck = store.deckById('deck_cefr_a1')!;
      expect(cefrDeck.name, 'CEFR A1（零基础生存）');
      expect(cefrDeck.poolTotalCount, 1000);
      expect(cefrDeck.poolReleasedCount, 20);
      final initialCards = store.cardsInDeck('deck_cefr_a1');
      expect(initialCards.length, 20);
      expect(
        initialCards.take(5).map((c) => c.word).toList(),
        ['lunch', 'sandwich', 'rice', 'soup', 'fruit'],
      );
      expect(initialCards.first.note, isEmpty);
      expect(initialCards.first.segments.length, greaterThanOrEqualTo(2));
      expect(
        initialCards.first.segments.map((s) => s.letters).join(),
        'lunch',
      );

      // 场景 1：没有完成当日全部练习 -> 即使到了第二天也不更新
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      final notUpdated = await store.checkAndRunDailyAutoUpdates(now: tomorrow);
      expect(notUpdated, isEmpty);
      expect(store.cardsInDeck('deck_cefr_a1').length, 20);

      // 场景 2：今天把 CEFR A1 当前批次 20 词全部学完，但还没完成选词快测与拼写听写 -> 次日仍不更新！
      final today = DateTime.now();
      for (final cardId in store.deckById('deck_cefr_a1')!.currentBatchCardIds) {
        await store.submitSm2Review(cardId, ReviewQuality.good, now: today);
      }
      expect(store.deckById('deck_cefr_a1')!.lastBatchCompletedDateKey, isNull);
      expect(await store.checkAndRunDailyAutoUpdates(now: tomorrow), isEmpty);

      // 完成选词快测 + 拼写听写两道测验关 -> 锁定本批三关全部通关！
      await store.markQuizSessionCompleted(
        isSpelling: false,
        deckId: 'deck_cefr_a1',
        now: today,
      );
      expect(store.deckById('deck_cefr_a1')!.lastBatchCompletedDateKey, isNull);

      await store.markQuizSessionCompleted(
        isSpelling: true,
        deckId: 'deck_cefr_a1',
        now: today,
      );
      expect(store.deckById('deck_cefr_a1')!.lastBatchCompletedDateKey, isNotNull);

      // 同一天再次检查：不会提前释放下一批
      final sameDay = await store.checkAndRunDailyAutoUpdates(now: today);
      expect(sameDay, isEmpty);
      expect(store.cardsInDeck('deck_cefr_a1').length, 20);

      // 到了第二天：自动解锁 +20 词（共 40 词）！
      final nextDayUpdates =
          await store.checkAndRunDailyAutoUpdates(now: tomorrow);
      expect(nextDayUpdates.length, 1);
      expect(store.cardsInDeck('deck_cefr_a1').length, 40);
      expect(store.deckById('deck_cefr_a1')!.poolReleasedCount, 40);
    });

    test('所有内置与自定义词库均支持自由删除与新增', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      final initialCount = store.decks.length;
      expect(initialCount, 1);

      // 新增自定义词库
      final custom = await store.addDeck(
        name: '我的补充词库',
        description: '自定义测试',
        language: DeckLanguage.english,
        category: DeckCategory.custom,
        colorValue: 0xFF4F46E5,
      );
      expect(store.deckById(custom.id), isNotNull);
      expect(store.decks.length, initialCount + 1);

      // 自由删除词库
      await store.deleteDeck(custom.id);
      expect(store.decks.length, initialCount);
      expect(store.deckById(custom.id), isNull);
    });

    test('多设备云同步智能冲突合并：保留最新 SM-2 进度、打卡最大值及词库删除状态', () {
      const t1 = 1700000000000;
      const t2 = 1700000060000;
      const t3 = 1700000120000;

      final deckA = VocabDeck(
        id: 'd1',
        name: '英语高频',
        description: '',
        language: DeckLanguage.english,
        category: DeckCategory.core,
        colorValue: 0xFF4F46E5,
        createdAt: t1,
        updatedAt: t1,
        poolReleasedCount: 20,
      );
      final deckRemovedOnB = VocabDeck(
        id: 'd2',
        name: '待删词库',
        description: '',
        language: DeckLanguage.french,
        category: DeckCategory.multilingual,
        colorValue: 0xFF7C3AED,
        createdAt: t1,
        updatedAt: t1,
      );

      final cardLocal = VocabCard(
        id: 'c1',
        deckId: 'd1',
        word: 'resilient',
        meaning: '有韧性的',
        repetitions: 1,
        intervalDays: 1,
        lastReviewedAt: t2,
        nextReviewAt: t2 + 86400000,
        createdAt: t1,
        correctCount: 1,
      );
      final cardRemoteNewer = cardLocal.copyWith(
        repetitions: 2,
        intervalDays: 6,
        lastReviewedAt: t3,
        nextReviewAt: t3 + 6 * 86400000,
        correctCount: 2,
        isStarred: true,
      );

      final local = SyncSnapshot(
        exportedAt: t2,
        decks: [deckA, deckRemovedOnB],
        cards: [cardLocal],
        stats: {
          '2026-12-23': const DailyStudyStat(
            dateKey: '2026-12-23',
            reviewedCount: 15,
            correctCount: 14,
          ),
        },
      );

      final remote = SyncSnapshot(
        exportedAt: t3,
        decks: [deckA.copyWith(poolReleasedCount: 40, updatedAt: t3)],
        cards: [cardRemoteNewer],
        stats: {
          '2026-12-23': const DailyStudyStat(
            dateKey: '2026-12-23',
            reviewedCount: 25,
            correctCount: 22,
          ),
        },
        deletedDecks: {'d2': t3},
      );

      final merged = CloudSyncService.mergeSnapshots(local, remote);
      expect(merged.decks.length, 1);
      expect(merged.decks.first.id, 'd1');
      expect(merged.decks.first.poolReleasedCount, 40);
      expect(merged.cards.first.repetitions, 2);
      expect(merged.cards.first.isStarred, isTrue);
      expect(merged.stats['2026-12-23']!.reviewedCount, 25);
    });

    test('自由设置每天学习单词数量时，今日批次实时双向同步（调小退池、调大补池）', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 初始 20 词 -> 调小到 10 词：立即同步退回 10 词到词池，不丢顺序
      await store.updateDailyLearningCount(10, syncToAutoUpdateDecks: true);
      expect(store.settings.dailyGoal, 10);
      expect(store.deckById('deck_cefr_a1')!.dailyBatchSize, 10);
      expect(store.cardsInDeck('deck_cefr_a1').length, 10);
      expect(store.deckById('deck_cefr_a1')!.poolReleasedCount, 10);
      expect(store.dailyBatchStatusForDeck('deck_cefr_a1')!.totalCount, 10);

      // 再从 10 词调大到 35 词：立即自动从词池补足 +25 词到 35 词
      await store.updateDailyLearningCount(35, syncToAutoUpdateDecks: true);
      expect(store.settings.dailyGoal, 35);
      expect(store.deckById('deck_cefr_a1')!.dailyBatchSize, 35);
      expect(store.cardsInDeck('deck_cefr_a1').length, 35);
      expect(store.deckById('deck_cefr_a1')!.poolReleasedCount, 35);
      expect(store.dailyBatchStatusForDeck('deck_cefr_a1')!.totalCount, 35);
    });
  });
}
