import '../models/study_stats.dart';

/// 日期键格式化与打卡连续天数计算工具
class StudyDateUtils {
  /// 将 DateTime 格式化为 YYYY-MM-DD
  static String toDateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// 获取今日的 YYYY-MM-DD 键
  static String todayKey([DateTime? now]) => toDateKey(now ?? DateTime.now());

  /// 获取最近 N 天（包含今天）的日期列表，按时间升序排列
  static List<DateTime> recentDays(int count, {DateTime? now}) {
    final base = now ?? DateTime.now();
    final today = DateTime(base.year, base.month, base.day);
    return List.generate(
      count,
      (index) => today.subtract(Duration(days: count - 1 - index)),
    );
  }

  /// 计算当前连续学习打卡天数（若今天还没学，则允许从昨天起算当前保持中的连击）
  static int calculateCurrentStreak(
    Map<String, DailyStudyStat> stats, {
    DateTime? now,
  }) {
    final base = now ?? DateTime.now();
    DateTime cursor = DateTime(base.year, base.month, base.day);
    final todayStat = stats[toDateKey(cursor)];

    if (todayStat == null || todayStat.reviewedCount == 0) {
      cursor = cursor.subtract(const Duration(days: 1));
    }

    int streak = 0;
    while (true) {
      final stat = stats[toDateKey(cursor)];
      if (stat != null && stat.reviewedCount > 0) {
        streak += 1;
        cursor = cursor.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return streak;
  }

  /// 计算历史最长连续打卡天数
  static int calculateLongestStreak(Map<String, DailyStudyStat> stats) {
    final activeDates = stats.values
        .where((s) => s.reviewedCount > 0)
        .map((s) => DateTime.tryParse(s.dateKey))
        .whereType<DateTime>()
        .toList()
      ..sort();

    if (activeDates.isEmpty) return 0;

    int longest = 1;
    int current = 1;
    for (int i = 1; i < activeDates.length; i++) {
      final diff = activeDates[i].difference(activeDates[i - 1]).inDays;
      if (diff == 1) {
        current += 1;
        if (current > longest) longest = current;
      } else if (diff > 1) {
        current = 1;
      }
    }
    return longest;
  }

  /// 简短星期标签
  static String weekdayShort(int weekday) {
    const labels = ['一', '二', '三', '四', '五', '六', '日'];
    if (weekday < 1 || weekday > 7) return '';
    return labels[weekday - 1];
  }
}
