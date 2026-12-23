import 'package:flutter_test/flutter_test.dart';
import 'package:vocab_deck/models/vocab_card.dart';
import 'package:vocab_deck/services/sm2_service.dart';

void main() {
  VocabCard createSampleCard() {
    final now = DateTime(2026, 1, 1, 9, 0).millisecondsSinceEpoch;
    return VocabCard(
      id: 'card_test_1',
      deckId: 'deck_en_core',
      word: 'resilient',
      meaning: '有韧性的',
      nextReviewAt: now,
      createdAt: now,
    );
  }

  group('Sm2Service 间隔重复调度测试', () {
    test('新词连续点击认识时，复习间隔按 1 天 -> 6 天 -> EF 乘积递增', () {
      final baseTime = DateTime(2026, 1, 1, 9, 0);
      var card = createSampleCard();

      // 第 1 次认识：1 天后
      card = Sm2Service.review(card, ReviewQuality.good, now: baseTime);
      expect(card.repetitions, 1);
      expect(card.intervalDays, 1);
      expect(card.correctCount, 1);

      // 第 2 次认识：6 天后
      card = Sm2Service.review(
        card,
        ReviewQuality.good,
        now: baseTime.add(const Duration(days: 1)),
      );
      expect(card.repetitions, 2);
      expect(card.intervalDays, 6);

      // 第 3 次认识：6 * EF (~2.5) = 15 天后
      card = Sm2Service.review(
        card,
        ReviewQuality.good,
        now: baseTime.add(const Duration(days: 7)),
      );
      expect(card.repetitions, 3);
      expect(card.intervalDays, greaterThanOrEqualTo(14));
    });

    test('点击忘记时重置连续次数、增加遗忘计数，且 EaseFactor 不低于 1.3', () {
      var card = createSampleCard().copyWith(
        repetitions: 4,
        intervalDays: 25,
        easeFactor: 1.4,
      );

      card = Sm2Service.review(card, ReviewQuality.again);
      expect(card.repetitions, 0);
      expect(card.intervalDays, 0);
      expect(card.lapseCount, 1);
      expect(card.easeFactor, greaterThanOrEqualTo(Sm2Service.minEaseFactor));
      expect(card.isInNotebook, isTrue);
    });

    test('预览标签返回可读中文间隔文案', () {
      final card = createSampleCard();
      expect(
        Sm2Service.previewNextIntervalLabel(card, ReviewQuality.again),
        '10 分钟后',
      );
      expect(
        Sm2Service.previewNextIntervalLabel(card, ReviewQuality.good),
        '1 天后',
      );
      expect(
        Sm2Service.previewNextIntervalLabel(card, ReviewQuality.easy),
        '4 天后',
      );
    });
  });
}
