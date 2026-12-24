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

/// 英语发音口音与声线风格（6 档风格鲜明口音与声线，向下兼容旧版 en-US / en-GB）
enum EnglishAccent {
  us(
    code: 'us_female',
    locale: 'en-US',
    label: '美式温柔女声 (US)',
    pitch: 1.04,
    rateScale: 1.0,
    preferredVoices: ['ava', 'jenny', 'aria', 'samantha', 'zira', 'sfg', 'female'],
  ),
  usSweet(
    code: 'us_sweet',
    locale: 'en-US',
    label: '美式轻柔慢语女声 (US)',
    pitch: 1.12,
    rateScale: 0.90,
    preferredVoices: ['emma', 'ana', 'michelle', 'nicky', 'samantha', 'aria'],
  ),
  usMale(
    code: 'us_male',
    locale: 'en-US',
    label: '美式磁性男声 (US)',
    pitch: 0.90,
    rateScale: 1.0,
    preferredVoices: ['andrew', 'guy', 'brian', 'christopher', 'alex', 'david', 'iol', 'male'],
  ),
  uk(
    code: 'uk_female',
    locale: 'en-GB',
    label: '英式优雅女声 (UK)',
    pitch: 1.03,
    rateScale: 1.0,
    preferredVoices: ['sonia', 'libby', 'hollie', 'martha', 'hazel', 'serena', 'gba', 'female'],
  ),
  ukMale(
    code: 'uk_male',
    locale: 'en-GB',
    label: '英式绅士男声 (UK)',
    pitch: 0.90,
    rateScale: 1.0,
    preferredVoices: ['ryan', 'oliver', 'daniel', 'george', 'arthur', 'gbd', 'male'],
  ),
  au(
    code: 'au_female',
    locale: 'en-AU',
    label: '澳式清甜女声 (AU)',
    pitch: 1.05,
    rateScale: 1.0,
    preferredVoices: ['natasha', 'karen', 'catherine', 'aua', 'female'],
  );

  final String code;
  final String locale;
  final String label;
  final double pitch;
  final double rateScale;
  final List<String> preferredVoices;

  const EnglishAccent({
    required this.code,
    required this.locale,
    required this.label,
    required this.pitch,
    required this.rateScale,
    required this.preferredVoices,
  });

  static EnglishAccent fromLocale(String? raw) {
    if (raw == null || raw.isEmpty) return EnglishAccent.us;
    for (final e in EnglishAccent.values) {
      if (e.code == raw) return e;
    }
    if (raw == 'en-GB') return EnglishAccent.uk;
    if (raw == 'en-AU') return EnglishAccent.au;
    return EnglishAccent.us;
  }
}

/// 日语发音声线风格（内置 3 套离线神经网络高清声库 + 设备系统女声）
enum JapaneseVoiceStyle {
  nanami(
    code: 'nanami',
    label: '温柔甜美女声 · Nanami',
    assetFolder: 'audio/ja',
    ttsPitch: 1.06,
    ttsRateScale: 0.96,
  ),
  sweet(
    code: 'sweet',
    label: '软糯轻柔甜声 · 娇柔慢语',
    assetFolder: 'audio/ja_sweet',
    ttsPitch: 1.15,
    ttsRateScale: 0.88,
  ),
  keita(
    code: 'keita',
    label: '清爽标准男声 · Keita',
    assetFolder: 'audio/ja_keita',
    ttsPitch: 0.90,
    ttsRateScale: 1.0,
  ),
  systemFemale(
    code: 'system',
    label: '设备内置日语女声 (TTS)',
    assetFolder: null,
    ttsPitch: 1.06,
    ttsRateScale: 0.96,
  );

  final String code;
  final String label;
  final String? assetFolder;
  final double ttsPitch;
  final double ttsRateScale;

  const JapaneseVoiceStyle({
    required this.code,
    required this.label,
    required this.assetFolder,
    required this.ttsPitch,
    required this.ttsRateScale,
  });

  static JapaneseVoiceStyle fromCode(String? raw) {
    for (final e in JapaneseVoiceStyle.values) {
      if (e.code == raw) return e;
    }
    return JapaneseVoiceStyle.nanami;
  }
}

/// 应用全局偏好设置
class AppSettings {
  /// 每日学习目标（卡片数）
  final int dailyGoal;

  /// 默认英语发音口音与声线
  final EnglishAccent englishAccent;

  /// 默认日语发音声线（离线神经网络多声线 + 系统 TTS）
  final JapaneseVoiceStyle japaneseVoice;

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
    this.japaneseVoice = JapaneseVoiceStyle.nanami,
    this.speechRate = 0.48,
    this.autoPlayAudio = true,
    this.showPhonicsBreakdown = true,
    this.themeMode = ThemeMode.system,
    this.lastWeeklyMistakeReviewDateKey,
  });

  AppSettings copyWith({
    int? dailyGoal,
    EnglishAccent? englishAccent,
    JapaneseVoiceStyle? japaneseVoice,
    double? speechRate,
    bool? autoPlayAudio,
    bool? showPhonicsBreakdown,
    ThemeMode? themeMode,
    String? lastWeeklyMistakeReviewDateKey,
  }) {
    return AppSettings(
      dailyGoal: dailyGoal ?? this.dailyGoal,
      englishAccent: englishAccent ?? this.englishAccent,
      japaneseVoice: japaneseVoice ?? this.japaneseVoice,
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
      'englishAccent': englishAccent.code,
      'japaneseVoice': japaneseVoice.code,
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
      japaneseVoice:
          JapaneseVoiceStyle.fromCode(json['japaneseVoice']?.toString()),
      speechRate: (json['speechRate'] as num?)?.toDouble() ?? 0.48,
      autoPlayAudio: json['autoPlayAudio'] != false,
      showPhonicsBreakdown: json['showPhonicsBreakdown'] != false,
      themeMode: mode,
      lastWeeklyMistakeReviewDateKey:
          json['lastWeeklyMistakeReviewDateKey']?.toString(),
    );
  }
}
