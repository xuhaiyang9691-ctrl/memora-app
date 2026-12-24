import 'package:flutter/material.dart';

/// 每日学习统计记录（按 YYYY-MM-DD 聚合）
class DailyStudyStat {
  final String dateKey;
  final int reviewedCount;
  final int newLearnedCount;
  final int correctCount;
  final int quizCount;

  const DailyStudyStat({
    required this.dateKey,
    this.reviewedCount = 0,
    this.newLearnedCount = 0,
    this.correctCount = 0,
    this.quizCount = 0,
  });

  double get accuracy =>
      reviewedCount == 0 ? 0.0 : (correctCount / reviewedCount).clamp(0.0, 1.0);

  DailyStudyStat copyWith({
    String? dateKey,
    int? reviewedCount,
    int? newLearnedCount,
    int? correctCount,
    int? quizCount,
  }) {
    return DailyStudyStat(
      dateKey: dateKey ?? this.dateKey,
      reviewedCount: reviewedCount ?? this.reviewedCount,
      newLearnedCount: newLearnedCount ?? this.newLearnedCount,
      correctCount: correctCount ?? this.correctCount,
      quizCount: quizCount ?? this.quizCount,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'dateKey': dateKey,
      'reviewedCount': reviewedCount,
      'newLearnedCount': newLearnedCount,
      'correctCount': correctCount,
      'quizCount': quizCount,
    };
  }

  factory DailyStudyStat.fromJson(Map<String, dynamic> json) {
    return DailyStudyStat(
      dateKey: (json['dateKey'] ?? '').toString(),
      reviewedCount: (json['reviewedCount'] as num?)?.toInt() ?? 0,
      newLearnedCount: (json['newLearnedCount'] as num?)?.toInt() ?? 0,
      correctCount: (json['correctCount'] as num?)?.toInt() ?? 0,
      quizCount: (json['quizCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 英语发音口音偏好
enum EnglishAccent {
  us('en-US', '美式发音 (US)'),
  uk('en-GB', '英式发音 (UK)');

  final String locale;
  final String label;
  const EnglishAccent(this.locale, this.label);

  static EnglishAccent fromLocale(String? locale) {
    return EnglishAccent.values.firstWhere(
      (e) => e.locale == locale,
      orElse: () => EnglishAccent.us,
    );
  }
}

/// 应用全局偏好设置
class AppSettings {
  /// 每日学习目标（卡片数）
  final int dailyGoal;

  /// 默认英语发音口音（美音 / 英音）
  final EnglishAccent englishAccent;

  /// 语音朗读语速（0.3 ~ 0.8，flutter_tts 标准范围 0.5 为正常语速）
  final double speechRate;

  /// 切换卡片时是否自动朗读单词
  final bool autoPlayAudio;

  /// 是否默认开启音节拆分与音标分段点读视图
  final bool showPhonicsBreakdown;

  /// 主题模式
  final ThemeMode themeMode;

  /// 最近一次完成「每周错题周期回顾」的日期键（YYYY-MM-DD）
  final String? lastWeeklyMistakeReviewDateKey;

  const AppSettings({
    this.dailyGoal = 20,
    this.englishAccent = EnglishAccent.us,
    this.speechRate = 0.48,
    this.autoPlayAudio = true,
    this.showPhonicsBreakdown = true,
    this.themeMode = ThemeMode.system,
    this.lastWeeklyMistakeReviewDateKey,
  });

  AppSettings copyWith({
    int? dailyGoal,
    EnglishAccent? englishAccent,
    double? speechRate,
    bool? autoPlayAudio,
    bool? showPhonicsBreakdown,
    ThemeMode? themeMode,
    String? lastWeeklyMistakeReviewDateKey,
  }) {
    return AppSettings(
      dailyGoal: dailyGoal ?? this.dailyGoal,
      englishAccent: englishAccent ?? this.englishAccent,
      speechRate: speechRate ?? this.speechRate,
      autoPlayAudio: autoPlayAudio ?? this.autoPlayAudio,
      showPhonicsBreakdown: showPhonicsBreakdown ?? this.showPhonicsBreakdown,
      themeMode: themeMode ?? this.themeMode,
      lastWeeklyMistakeReviewDateKey: lastWeeklyMistakeReviewDateKey ??
          this.lastWeeklyMistakeReviewDateKey,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'dailyGoal': dailyGoal,
      'englishAccent': englishAccent.locale,
      'speechRate': speechRate,
      'autoPlayAudio': autoPlayAudio,
      'showPhonicsBreakdown': showPhonicsBreakdown,
      'themeMode': themeMode.name,
      if (lastWeeklyMistakeReviewDateKey != null)
        'lastWeeklyMistakeReviewDateKey': lastWeeklyMistakeReviewDateKey,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final themeName = json['themeMode']?.toString();
    final mode = ThemeMode.values.firstWhere(
      (e) => e.name == themeName,
      orElse: () => ThemeMode.system,
    );
    return AppSettings(
      dailyGoal: (json['dailyGoal'] as num?)?.toInt() ?? 20,
      englishAccent: EnglishAccent.fromLocale(json['englishAccent']?.toString()),
      speechRate: (json['speechRate'] as num?)?.toDouble() ?? 0.48,
      autoPlayAudio: json['autoPlayAudio'] != false,
      showPhonicsBreakdown: json['showPhonicsBreakdown'] != false,
      themeMode: mode,
      lastWeeklyMistakeReviewDateKey:
          json['lastWeeklyMistakeReviewDateKey']?.toString(),
    );
  }
}
