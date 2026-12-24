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

      // 验证三大每日更新词库全部精准变为 10 词且英文词库已更名为「英语常见单词」「英语常见短语」
      expect(store.deckById('deck_en_core')!.name, '英语常见单词');
      expect(store.deckById('deck_en_phrases')!.name, '英语常见短语');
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

    test('第 2 天测验自动概率混入第 1 天学过的往期单词进行回顾，且三关未完成前严格锁定次日更新', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      final day1 = DateTime.now();
      final day2 = day1.add(const Duration(days: 1));
      final day1Ids =
          List<String>.from(store.deckById('deck_en_core')!.currentBatchCardIds);
      expect(day1Ids.length, 20);

      // 第 1 天还没背完时，门禁不允许开启今日通关测验
      expect(store.canStartDailyQuiz(deckId: 'deck_en_core'), isFalse);

      // 第 1 天背完 20 词 -> 解锁当日选词/拼写测验，但尚未完成测验前，第 2 天不解锁新词！
      for (final id in day1Ids) {
        await store.submitSm2Review(id, ReviewQuality.good, now: day1);
      }
      expect(store.canStartDailyQuiz(deckId: 'deck_en_core'), isTrue);
      expect(await store.checkAndRunDailyAutoUpdates(now: day2), isEmpty);

      // 只完成选词快测（缺拼写听写）-> 第 2 天依然不解锁！
      await store.markQuizSessionCompleted(
        isSpelling: false,
        deckId: 'deck_en_core',
        now: day1,
      );
      expect(await store.checkAndRunDailyAutoUpdates(now: day2), isEmpty);

      // 完成拼写听写 -> 第 1 天三关全部通关 -> 第 2 天自动解锁第 2 批 20 词！
      await store.markQuizSessionCompleted(
        isSpelling: true,
        deckId: 'deck_en_core',
        now: day1,
      );
      final day2Released = await store.checkAndRunDailyAutoUpdates(now: day2);
      expect(day2Released.length, 1);

      final day2Ids =
          List<String>.from(store.deckById('deck_en_core')!.currentBatchCardIds);
      expect(day2Ids.length, 20);
      expect(day2Ids.toSet().intersection(day1Ids.toSet()), isEmpty);

      // 第 2 天刚解锁新批时，必须先背完第 2 天新词才可开启第 2 天测验
      expect(store.canStartDailyQuiz(deckId: 'deck_en_core'), isFalse);
      for (final id in day2Ids) {
        await store.submitSm2Review(id, ReviewQuality.good, now: day2);
      }
      expect(store.canStartDailyQuiz(deckId: 'deck_en_core'), isTrue);

      // 第 2 天抽取 20 道测验题：必须同时包含第 2 天新词与第 1 天的往期回顾词！
      final day2Quiz = store.buildQuizCards(deckId: 'deck_en_core', limit: 20);
      expect(day2Quiz.length, 20);
      final fromDay1 = day2Quiz.where((c) => day1Ids.contains(c.id)).length;
      final fromDay2 = day2Quiz.where((c) => day2Ids.contains(c.id)).length;
      expect(fromDay1, greaterThanOrEqualTo(1), reason: '第 2 天测验应包含第 1 天往期回顾词');
      expect(fromDay2, greaterThanOrEqualTo(1), reason: '第 2 天测验应包含第 2 天新学词');
    });

    test('错题双重核对白名单监控 + 每周错题周期回顾（近 7 天错题重做）', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      final t0 = DateTime.now();
      final card = store.cardsInDeck('deck_en_core').first;

      // 1. 答错一次 -> 进入活跃错题监控 (0/2)，无白名单，且进入本周错题周期回顾
      final afterWrong = await store.recordQuizOutcome(card.id, false, now: t0);
      expect(afterWrong!.isActiveMistake, isTrue);
      expect(afterWrong.mistakeConsecutiveCorrect, 0);
      expect(afterWrong.isMistakeWhitelisted, isFalse);
      expect(store.activeMistakeCards.any((c) => c.id == card.id), isTrue);
      expect(store.weeklyMistakeCards(now: t0).any((c) => c.id == card.id), isTrue);

      // 2. 第 1 次做对 -> 绝不直接给白名单！变为「待二次复核 (1/2)」，继续保留在错题监控中
      final afterFirstRight = await store.recordQuizOutcome(
        card.id,
        true,
        now: t0.add(const Duration(hours: 1)),
      );
      expect(afterFirstRight!.isActiveMistake, isTrue);
      expect(afterFirstRight.isPendingSecondCheck, isTrue);
      expect(afterFirstRight.mistakeConsecutiveCorrect, 1);
      expect(afterFirstRight.isMistakeWhitelisted, isFalse);
      expect(store.pendingSecondCheckCards.any((c) => c.id == card.id), isTrue);

      // 3. 后续再次核对做对（第 2 次做对）-> 正式授予白名单 (2/2)！
      final afterSecondRight = await store.recordQuizOutcome(
        card.id,
        true,
        now: t0.add(const Duration(days: 1)),
      );
      expect(afterSecondRight!.isActiveMistake, isFalse);
      expect(afterSecondRight.isMistakeWhitelisted, isTrue);
      expect(store.whitelistedMistakeCards.any((c) => c.id == card.id), isTrue);

      // 4. 周末（3 天后）进行每周错题周期回顾：该词仍属于近 7 天积累错题，会被拉出来统一重做一次！
      final day3 = t0.add(const Duration(days: 3));
      final weeklyPool = store.buildQuizCards(
        weeklyMistakeOnly: true,
        now: day3,
      );
      expect(weeklyPool.any((c) => c.id == card.id), isTrue);

      // 5. 若在周期回顾中再次答错 -> 立即撤销白名单，重新回到错题监控 0/2！
      final relapsed = await store.recordQuizOutcome(card.id, false, now: day3);
      expect(relapsed!.isMistakeWhitelisted, isFalse);
      expect(relapsed.isActiveMistake, isTrue);
      expect(relapsed.mistakeConsecutiveCorrect, 0);

      // 完成周回顾打卡记录上次周期回顾日期
      await store.markQuizSessionCompleted(
        isSpelling: false,
        isWeeklyMistakeReview: true,
        now: day3,
      );
      expect(store.settings.lastWeeklyMistakeReviewDateKey, isNotNull);
    });

    test('手滑误触撤销与重置：支持翻卡撤回、单卡重置未学与仅重置本批今日词', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      final cards = store.cardsInDeck('deck_en_core');
      final first = cards[0];
      final second = cards[1];
      expect(first.lastReviewedAt, isNull);

      // 1. 手滑误点了第一张词 -> 立即撤回，卡片与今日统计原样复原
      await store.submitSm2Review(first.id, ReviewQuality.good);
      expect(store.todayStat.reviewedCount, 1);
      expect(store.dailyBatchStatusForDeck('deck_en_core')!.doneCount, 1);

      await store.undoSm2Review(
        previousCard: first,
        wasNew: true,
        wasCorrect: true,
      );
      expect(store.todayStat.reviewedCount, 0);
      expect(store.dailyBatchStatusForDeck('deck_en_core')!.doneCount, 0);
      expect(
        store.cards.firstWhere((c) => c.id == first.id).lastReviewedAt,
        isNull,
      );

      // 2. 事后单卡重置未学
      await store.submitSm2Review(first.id, ReviewQuality.good);
      await store.submitSm2Review(second.id, ReviewQuality.good);
      expect(store.dailyBatchStatusForDeck('deck_en_core')!.doneCount, 2);

      await store.resetCardProgress(first.id);
      expect(store.dailyBatchStatusForDeck('deck_en_core')!.doneCount, 1);
      expect(
        store.cards.firstWhere((c) => c.id == first.id).lastReviewedAt,
        isNull,
      );
      expect(
        store.cards.firstWhere((c) => c.id == second.id).lastReviewedAt,
        isNotNull,
      );

      // 3. 仅重置本批今日词
      await store.resetCurrentBatchProgress('deck_en_core');
      expect(store.dailyBatchStatusForDeck('deck_en_core')!.doneCount, 0);
    });

    test('改 10 词时即便有昨日到期错题也严格显示学 10，且自由删选关闭日语后不阻塞也不参与测验', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 调为 10 词/天
      await store.updateDailyLearningCount(10, syncToAutoUpdateDecks: true);
      final day1 = DateTime.now();
      final day2 = day1.add(const Duration(days: 1));
      final day1Ids =
          List<String>.from(store.deckById('deck_en_core')!.currentBatchCardIds);

      // 模拟第 1 天学完英语 10 词（其中 2 个点了忘记成为到期错题）+ 通关测验 -> 第 2 天解锁新 10 词
      for (int i = 0; i < day1Ids.length; i++) {
        await store.submitSm2Review(
          day1Ids[i],
          i < 2 ? ReviewQuality.again : ReviewQuality.good,
          now: day1,
        );
      }
      await store.markQuizSessionCompleted(
        isSpelling: false,
        deckId: 'deck_en_core',
        now: day1,
      );
      await store.markQuizSessionCompleted(
        isSpelling: true,
        deckId: 'deck_en_core',
        now: day1,
      );
      await store.checkAndRunDailyAutoUpdates(now: day2);

      // 验证：第 2 天新批次为 10 词，即便有 2 个昨日错题到期，待学数也严格显示 10（绝不显示 12！）
      expect(store.dailyBatchStatusForDeck('deck_en_core')!.totalCount, 10);
      expect(store.dueCountForDeck('deck_en_core'), 10);
      final queue = store.buildStudyQueue(deckId: 'deck_en_core', limit: 10);
      expect(queue.length, 10);
      expect(queue.every((c) => c.lastReviewedAt == null), isTrue);

      // 验证自由删选：临时取消勾选日语词库 -> 今日待学立刻减少 10，且不出现在 autoUpdateDecks 与全局测验中
      final dueBefore = store.totalDueCount;
      await store.setDeckDailyPlanEnabled('deck_ja_n5n4', false);
      expect(store.autoUpdateDecks.any((d) => d.id == 'deck_ja_n5n4'), isFalse);
      expect(store.dueCountForDeck('deck_ja_n5n4'), 0);
      expect(store.totalDueCount, dueBefore - 10);

      // 重新勾选恢复日语词库 -> 进度完好无损
      await store.setDeckDailyPlanEnabled('deck_ja_n5n4', true);
      expect(store.autoUpdateDecks.any((d) => d.id == 'deck_ja_n5n4'), isTrue);
      expect(store.dueCountForDeck('deck_ja_n5n4'), 10);
    });
  });
}
