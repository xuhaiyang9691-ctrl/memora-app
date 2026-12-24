import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_deck/services/cloud_sync_service.dart';
import 'package:vocab_deck/services/sm2_service.dart';
import 'package:vocab_deck/state/vocab_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('V5.0.0 核心修复与巩固实战营测试', () {
    test('把每日词数从 20 减到 10 时：词库内容、待学数与进度分母实时同步为 10，且云同步不会回弹', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 模拟调整前的远端云快照（20词）
      final oldRemote = SyncSnapshot(
        exportedAt: DateTime.now().millisecondsSinceEpoch - 5000,
        decks: List.from(store.decks),
        cards: List.from(store.cards),
        stats: Map.from(store.stats),
      );

      // 模拟用户先学了英语前 5 个词，再把每日数量减到 10 词
      final enCards = store.cardsInDeck('deck_en_core').take(5).toList();
      for (final c in enCards) {
        await store.submitSm2Review(c.id, ReviewQuality.good);
      }

      await store.updateDailyLearningCount(10, syncToAutoUpdateDecks: true);

      // 验证三大每日更新词库全部精准变为 10 词
      for (final deckId in ['deck_en_core', 'deck_en_phrases', 'deck_ja_n5n4']) {
        final deck = store.deckById(deckId)!;
        final batch = store.dailyBatchStatusForDeck(deckId)!;
        expect(deck.dailyBatchSize, 10, reason: '$deckId dailyBatchSize 应为 10');
        expect(batch.totalCount, 10, reason: '$deckId 本批总数应为 10');
        expect(store.cardsInDeck(deckId).length, 10, reason: '$deckId 卡片数应为 10');
      }
      expect(store.dueCountForDeck('deck_en_core'), 5);
      expect(store.dueCountForDeck('deck_en_phrases'), 10);
      expect(store.dueCountForDeck('deck_ja_n5n4'), 10);

      // 验证与旧 20 词远端快照合并后，不会把退池的 10 个词又合并回来
      final localAfterResize = SyncSnapshot(
        exportedAt: DateTime.now().millisecondsSinceEpoch,
        decks: List.from(store.decks),
        cards: List.from(store.cards),
        stats: Map.from(store.stats),
      );
      final merged = CloudSyncService.mergeSnapshots(localAfterResize, oldRemote);
      final mergedEn = merged.decks.firstWhere((d) => d.id == 'deck_en_core');
      expect(mergedEn.dailyBatchSize, 10);
      expect(mergedEn.currentBatchCardIds.length, 10);
    });

    test('巩固实战营严格与每日更新计划联动：选词快测/拼写听写仅从已学过的词中抽题，绝不考未学词', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 1. 刚初始化还未学过任何单词 -> 测验题目必须为空
      expect(store.totalLearnedCount, 0);
      expect(store.buildQuizCards(limit: 20), isEmpty);

      // 2. 在英语词库学 3 个词、在日语词库学 2 个词
      final en3 = store.cardsInDeck('deck_en_core').take(3).toList();
      final ja2 = store.cardsInDeck('deck_ja_n5n4').take(2).toList();
      for (final c in [...en3, ...ja2]) {
        await store.submitSm2Review(c.id, ReviewQuality.good);
      }
      final learnedIds = {...en3.map((e) => e.id), ...ja2.map((e) => e.id)};

      expect(store.totalLearnedCount, 5);

      // 3. 抽取测验题（无论请求 20 题还是 50 题），只能返回这 5 个已学词，绝无未学词
      final quizItems = store.buildQuizCards(limit: 20);
      expect(quizItems.length, 5);
      for (final q in quizItems) {
        expect(q.lastReviewedAt, isNotNull);
        expect(learnedIds.contains(q.id), isTrue);
      }
    });
  });
}
