import '../models/vocab_card.dart';

/// 用户的回忆反馈等级（对应 SM-2 质量分）
enum ReviewQuality {
  again(1, '忘记', '稍后重学'),
  hard(3, '模糊', '缩短间隔'),
  good(4, '认识', '正常推进'),
  easy(5, '太简单', '延长间隔');

  final int score;
  final String label;
  final String hint;

  const ReviewQuality(this.score, this.label, this.hint);
}

/// 标准 SuperMemo-2 (SM-2) 间隔重复调度算法服务
class Sm2Service {
  static const double minEaseFactor = 1.3;
  static const double defaultEaseFactor = 2.5;

  /// 根据当前卡片与用户评分，计算下一次复习计划并返回新卡片实例
  static VocabCard review(
    VocabCard card,
    ReviewQuality quality, {
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    final currentMs = currentTime.millisecondsSinceEpoch;
    final q = quality.score;

    double newEase = card.easeFactor;
    int newRepetitions = card.repetitions;
    int newIntervalDays = card.intervalDays;
    int newCorrectCount = card.correctCount;
    int newLapseCount = card.lapseCount;
    int newMistakeConsecutiveCorrect = card.mistakeConsecutiveCorrect;
    int? newLastMistakeAt = card.lastMistakeAt;
    int? newLastMistakeVerifyAt = card.lastMistakeVerifyAt;
    bool newMistakeCleared = card.mistakeCleared;
    DateTime nextReviewDate;

    if (quality == ReviewQuality.again) {
      // 忘记/答错：重置连续复习次数，立刻纳入（或重返）错题监控，撤销白名单，必须重新连续独立核对 2 次才能给白名单！
      newRepetitions = 0;
      newIntervalDays = 0;
      newEase = (card.easeFactor - 0.2).clamp(minEaseFactor, 4.0);
      newLapseCount += 1;
      newMistakeConsecutiveCorrect = 0;
      newLastMistakeAt = currentMs;
      newMistakeCleared = false;
      nextReviewDate = currentTime.add(const Duration(minutes: 10));
    } else {
      // 标准 SM-2 EaseFactor 调整公式：
      // EF' = EF + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02))
      final delta = 0.1 - (5 - q) * (0.08 + (5 - q) * 0.02);
      newEase = (card.easeFactor + delta).clamp(minEaseFactor, 4.0);
      newCorrectCount += 1;

      // 错题双重核对白名单监控：
      // 处于错题监控中的单词，第 1 次做对仅推进到 1/2（不给白名单！），后续再次核对做对（>=2 次）才正式授予白名单
      if (card.isActiveMistake &&
          (quality == ReviewQuality.good || quality == ReviewQuality.easy)) {
        newMistakeConsecutiveCorrect = card.mistakeConsecutiveCorrect + 1;
        newLastMistakeVerifyAt = currentMs;
        if (newMistakeConsecutiveCorrect >= 2) {
          newMistakeCleared = true;
        }
      }

      if (card.repetitions == 0) {
        if (quality == ReviewQuality.hard) {
          newIntervalDays = 1;
        } else if (quality == ReviewQuality.good) {
          newIntervalDays = 1;
        } else {
          // 太简单：首学直接跳过 1 天，4 天后复习
          newIntervalDays = 4;
        }
        newRepetitions = 1;
      } else if (card.repetitions == 1) {
        if (quality == ReviewQuality.hard) {
          newIntervalDays = 3;
        } else if (quality == ReviewQuality.good) {
          newIntervalDays = 6;
        } else {
          newIntervalDays = 10;
        }
        newRepetitions = 2;
      } else {
        double rawDays = card.intervalDays * newEase;
        if (quality == ReviewQuality.hard) {
          rawDays = (card.intervalDays * 1.2).clamp(1.0, rawDays);
        } else if (quality == ReviewQuality.easy) {
          rawDays = rawDays * 1.3;
        }
        newIntervalDays = rawDays.round().clamp(1, 3650);
        newRepetitions = card.repetitions + 1;
      }

      nextReviewDate = currentTime.add(Duration(days: newIntervalDays));
    }

    return card.copyWith(
      repetitions: newRepetitions,
      intervalDays: newIntervalDays,
      easeFactor: double.parse(newEase.toStringAsFixed(2)),
      nextReviewAt: nextReviewDate.millisecondsSinceEpoch,
      lastReviewedAt: currentMs,
      correctCount: newCorrectCount,
      lapseCount: newLapseCount,
      mistakeConsecutiveCorrect: newMistakeConsecutiveCorrect,
      lastMistakeAt: newLastMistakeAt,
      lastMistakeVerifyAt: newLastMistakeVerifyAt,
      mistakeCleared: newMistakeCleared,
    );
  }

  /// 预览选择某评分后的下次复习时间文本，显示在评分按钮上
  static String previewNextIntervalLabel(
    VocabCard card,
    ReviewQuality quality,
  ) {
    if (quality == ReviewQuality.again) {
      return '10 分钟后';
    }
    final simulated = review(card, quality);
    final days = simulated.intervalDays;
    if (days <= 0) {
      return '今天';
    }
    if (days == 1) {
      return '1 天后';
    }
    if (days < 14) {
      return '$days 天后';
    }
    if (days < 60) {
      final weeks = (days / 7).round();
      return '$weeks 周后';
    }
    if (days < 365) {
      final months = (days / 30).round();
      return '$months 个月后';
    }
    final years = (days / 365).toStringAsFixed(1);
    return '$years 年后';
  }
}
