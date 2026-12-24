import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vocab_deck/models/japanese_course.dart';
import 'package:vocab_deck/services/sm2_service.dart';
import 'package:vocab_deck/state/vocab_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('日语独立学习模块测试（五十音 + 200必背词 + 双轨彻底隔离）', () {
    test('完整加载用户两份 Excel 导出的五十音与 200 零基础必背词数据及 307 条 NanamiNeural 离线音频索引', () async {
      final service = JapaneseCourseService();
      final kana = await service.loadKanaGuide();
      final core = await service.load200Core();

      // 验证离线温柔女声语音清单
      final manifestRaw =
          await rootBundle.loadString('assets/audio/ja/manifest.json');
      final manifest = jsonDecode(manifestRaw) as Map<String, dynamic>;
      expect(manifest.length, greaterThanOrEqualTo(500));
      expect(manifest['あ'], isNotNull);
      expect(manifest['ありがとう'], isNotNull);
      expect(manifest['食べる'], isNotNull);

      // 五十音全套校验
      expect(kana.dayPlans.length, 5);
      expect(kana.redLines.length, 6);
      expect(kana.seion.length, 46);
      expect(kana.seion.first.hira, 'あ');
      expect(kana.seion.last.hira, 'ん');
      expect(kana.dakuonRules.length, 5);
      expect(
        kana.dakuonRules.fold<int>(0, (s, r) => s + r.items.length),
        25,
      );
      expect(kana.yoonRows.length, 11);
      expect(
        kana.yoonRows.fold<int>(0, (s, r) => s + r.combos.length),
        33,
      );
      expect(kana.specialRules.length, 3);
      expect(kana.confusedGroups.length, 8);
      expect(kana.selfTest.length, 20);

      // 200 必背核心词校验
      expect(core.dayTopics.length, 10);
      expect(core.reviewNodes.length, 3);
      expect(core.words.length, 200);
      expect(core.words.first.kana, 'あい');
      expect(core.words.first.kanji, '愛');
      expect(core.words.last.kana, 'すみません');

      // 罗马音 / 平假名 / 汉字双输入判分校验（含多读音 いい / よい）
      final arigatou = core.words.firstWhere((w) => w.kana == 'ありがとう');
      expect(arigatou.matchesInput('arigatou'), isTrue);
      expect(arigatou.matchesInput('ARIGATOU'), isTrue);
      expect(arigatou.matchesInput('ありがとう'), isTrue);
      expect(arigatou.matchesInput('sumimasen'), isFalse);

      final yoi = core.words.firstWhere((w) => w.kanji == '良い');
      expect(yoi.matchesInput('ii'), isTrue);
      expect(yoi.matchesInput('yoi'), isTrue);
      expect(yoi.matchesInput('良い'), isTrue);
    });

    test('日语每日目标、打卡统计与重置完全独立于英语板块，互不干扰', () async {
      SharedPreferences.setMockInitialValues({});
      final store = VocabStore();
      await store.initialize();

      // 英语默认目标 20，日语单独改成 10 -> 英语保持 20 不受影响
      expect(store.settings.dailyGoal, 20);
      await store.setJaDailyGoal(10);
      expect(store.jaProgress.dailyGoal, 10);
      expect(store.settings.dailyGoal, 20);

      // 英语背 1 词，日语背 2 词 + 五十音打卡 1 音
      final enCard = store.cardsInDeck('deck_cefr_a1').first;
      await store.submitSm2Review(enCard.id, ReviewQuality.good);
      expect(store.todayStat.reviewedCount, 1);
      expect(store.jaTodayStat.reviewedCount, 0);

      await store.recordJaWordReview(
        wordId: 1,
        status: JaMasteryStatus.mastered,
        isCorrect: true,
      );
      await store.recordJaWordReview(
        wordId: 2,
        status: JaMasteryStatus.learning,
        isCorrect: false,
      );
      await store.setJaKanaStatus(
        'あ',
        JaMasteryStatus.mastered,
        countInTodayStat: true,
      );
      expect(store.jaTodayStat.reviewedCount, 3);
      expect(store.jaProgress.masteredWordCount, 1);
      expect(store.jaProgress.learningWordCount, 1);
      expect(store.jaProgress.masteredKanaCount, 1);
      // 英语今日复习数依然严格为 1
      expect(store.todayStat.reviewedCount, 1);

      // 重置日语全部进度 -> 日语清零，英语毫发无损！
      await store.resetJaProgress(
        resetTodayStatOnly: false,
        resetAllWords: true,
        resetAllKana: true,
      );
      expect(store.jaTodayStat.reviewedCount, 0);
      expect(store.jaProgress.masteredWordCount, 0);
      expect(store.jaProgress.masteredKanaCount, 0);
      expect(store.todayStat.reviewedCount, 1);
      expect(store.dailyBatchStatusForDeck('deck_cefr_a1')!.doneCount, 1);
    });
  });
}
