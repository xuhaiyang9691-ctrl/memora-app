import 'phonics_segment.dart';

/// 支持的学习语言类型
enum DeckLanguage {
  english('en', '英语', 'en-US'),
  japanese('ja', '日语', 'ja-JP'),
  french('fr', '法语', 'fr-FR'),
  spanish('es', '西班牙语', 'es-ES'),
  other('other', '其他外语', 'en-US');

  final String code;
  final String label;
  final String defaultTtsLocale;

  const DeckLanguage(this.code, this.label, this.defaultTtsLocale);

  static DeckLanguage fromCode(String? code) {
    return DeckLanguage.values.firstWhere(
      (e) => e.code == code,
      orElse: () => DeckLanguage.english,
    );
  }
}

/// 卡片掌握状态
enum CardMasteryStatus {
  newCard('未学习'),
  learning('学习中'),
  review('复习中'),
  mastered('已掌握');

  final String label;
  const CardMasteryStatus(this.label);
}

/// 单词卡片数据模型（包含 SM-2 算法调度状态与学习统计）
class VocabCard {
  final String id;
  final String deckId;

  /// 正面词条（英文单词 / 日语汉字或假名等）
  final String word;

  /// 音标或注音（如 /rɪˈzɪliənt/ 或 あきらめる · akirameru）
  final String phonetic;

  /// 词性（如 n. / v. / adj. / 动1）
  final String partOfSpeech;

  /// 核心中文释义
  final String meaning;

  /// 外语例句
  final String example;

  /// 例句中文翻译
  final String exampleTranslation;

  /// 个人助记笔记
  final String note;

  /// 标签列表
  final List<String> tags;

  /// 是否手动收藏到生词本
  final bool isStarred;

  /// 语音朗读覆盖语言代码（留空则跟随所属词库语言）
  final String? ttsLocaleOverride;

  /// 预计算的音节-IPA 分段拆分数据（留空时由客户端 PhonicsSplitter 实时切分）
  final List<PhonicsSegment> segments;

  // ---- SM-2 间隔重复算法核心字段 ----
  /// 连续正确复习次数
  final int repetitions;

  /// 当前复习间隔（天）
  final int intervalDays;

  /// 简易度因子（默认 2.5，最低 1.3）
  final double easeFactor;

  /// 下次应复习时间（毫秒时间戳）
  final int nextReviewAt;

  /// 最近一次复习时间（毫秒时间戳，null 表示从未学习）
  final int? lastReviewedAt;

  /// 累计答对次数
  final int correctCount;

  /// 累计遗忘/答错次数
  final int lapseCount;

  /// 错题监控：当前处于错题状态后的连续核对答对次数（必须 >= 2 才能进入白名单）
  final int mistakeConsecutiveCorrect;

  /// 错题监控：最近一次答错/遗忘的时间戳（毫秒，用于近 7 天每周错题周期回顾）
  final int? lastMistakeAt;

  /// 错题监控：最近一次错题复核答对的时间戳（毫秒）
  final int? lastMistakeVerifyAt;

  /// 错题监控：是否已通过 2 次独立核对获得白名单（若再次答错会立刻撤销白名单）
  final bool mistakeCleared;

  /// 创建时间（毫秒时间戳）
  final int createdAt;

  const VocabCard({
    required this.id,
    required this.deckId,
    required this.word,
    this.phonetic = '',
    this.partOfSpeech = '',
    required this.meaning,
    this.example = '',
    this.exampleTranslation = '',
    this.note = '',
    this.tags = const [],
    this.isStarred = false,
    this.ttsLocaleOverride,
    this.segments = const [],
    this.repetitions = 0,
    this.intervalDays = 0,
    this.easeFactor = 2.5,
    required this.nextReviewAt,
    this.lastReviewedAt,
    this.correctCount = 0,
    this.lapseCount = 0,
    this.mistakeConsecutiveCorrect = 0,
    this.lastMistakeAt,
    this.lastMistakeVerifyAt,
    this.mistakeCleared = false,
    required this.createdAt,
  });

  /// 当前卡片的掌握阶段
  CardMasteryStatus get status {
    if (lastReviewedAt == null && repetitions == 0) {
      return CardMasteryStatus.newCard;
    }
    if (repetitions >= 3 && intervalDays >= 21) {
      return CardMasteryStatus.mastered;
    }
    if (repetitions <= 1 || intervalDays < 6) {
      return CardMasteryStatus.learning;
    }
    return CardMasteryStatus.review;
  }

  /// 是否到期需要复习（新词或到达复习时间）
  bool isDue([DateTime? now]) {
    final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return lastReviewedAt == null || nextReviewAt <= currentMs;
  }

  /// 是否处于活跃错题监控中（曾出错且尚未通过 2 次独立核对获得白名单）
  bool get isActiveMistake => lapseCount > 0 && !mistakeCleared;

  /// 是否已做对 1 次、正等待后续二次核对（仍未获得白名单！）
  bool get isPendingSecondCheck =>
      isActiveMistake && mistakeConsecutiveCorrect == 1;

  /// 是否已通过二次核对获得白名单
  bool get isMistakeWhitelisted => lapseCount > 0 && mistakeCleared;

  /// 是否属于近 7 天积累的本周错题（用于每周周期回顾：即便本周内已通过核对，周末/周期回顾仍会统一再做一次！）
  bool isWeeklyMistake([DateTime? now]) {
    if (lapseCount <= 0) return false;
    final ref = now ?? DateTime.now();
    final cutoffMs = ref.subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    if (lastMistakeAt != null) {
      return lastMistakeAt! >= cutoffMs;
    }
    // 兼容旧数据：若没有 lastMistakeAt，则看最近复习是否在 7 天内或仍处于活跃错题中
    return isActiveMistake || (lastReviewedAt != null && lastReviewedAt! >= cutoffMs);
  }

  /// 是否属于生词/错题本（已收藏或处于活跃错题监控中）
  bool get isInNotebook => isStarred || isActiveMistake;

  VocabCard copyWith({
    String? id,
    String? deckId,
    String? word,
    String? phonetic,
    String? partOfSpeech,
    String? meaning,
    String? example,
    String? exampleTranslation,
    String? note,
    List<String>? tags,
    bool? isStarred,
    String? ttsLocaleOverride,
    bool clearTtsLocaleOverride = false,
    List<PhonicsSegment>? segments,
    int? repetitions,
    int? intervalDays,
    double? easeFactor,
    int? nextReviewAt,
    int? lastReviewedAt,
    bool clearLastReviewedAt = false,
    int? correctCount,
    int? lapseCount,
    int? mistakeConsecutiveCorrect,
    int? lastMistakeAt,
    bool clearLastMistakeAt = false,
    int? lastMistakeVerifyAt,
    bool clearLastMistakeVerifyAt = false,
    bool? mistakeCleared,
    int? createdAt,
  }) {
    return VocabCard(
      id: id ?? this.id,
      deckId: deckId ?? this.deckId,
      word: word ?? this.word,
      phonetic: phonetic ?? this.phonetic,
      partOfSpeech: partOfSpeech ?? this.partOfSpeech,
      meaning: meaning ?? this.meaning,
      example: example ?? this.example,
      exampleTranslation: exampleTranslation ?? this.exampleTranslation,
      note: note ?? this.note,
      tags: tags ?? this.tags,
      isStarred: isStarred ?? this.isStarred,
      ttsLocaleOverride: clearTtsLocaleOverride
          ? null
          : (ttsLocaleOverride ?? this.ttsLocaleOverride),
      segments: segments ?? this.segments,
      repetitions: repetitions ?? this.repetitions,
      intervalDays: intervalDays ?? this.intervalDays,
      easeFactor: easeFactor ?? this.easeFactor,
      nextReviewAt: nextReviewAt ?? this.nextReviewAt,
      lastReviewedAt: clearLastReviewedAt
          ? null
          : (lastReviewedAt ?? this.lastReviewedAt),
      correctCount: correctCount ?? this.correctCount,
      lapseCount: lapseCount ?? this.lapseCount,
      mistakeConsecutiveCorrect:
          mistakeConsecutiveCorrect ?? this.mistakeConsecutiveCorrect,
      lastMistakeAt: clearLastMistakeAt
          ? null
          : (lastMistakeAt ?? this.lastMistakeAt),
      lastMistakeVerifyAt: clearLastMistakeVerifyAt
          ? null
          : (lastMistakeVerifyAt ?? this.lastMistakeVerifyAt),
      mistakeCleared: mistakeCleared ?? this.mistakeCleared,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'deckId': deckId,
      'word': word,
      'phonetic': phonetic,
      'partOfSpeech': partOfSpeech,
      'meaning': meaning,
      'example': example,
      'exampleTranslation': exampleTranslation,
      'note': note,
      'tags': tags,
      'isStarred': isStarred,
      'ttsLocaleOverride': ttsLocaleOverride,
      if (segments.isNotEmpty)
        'segments': segments.map((s) => s.toCompactList()).toList(),
      'repetitions': repetitions,
      'intervalDays': intervalDays,
      'easeFactor': easeFactor,
      'nextReviewAt': nextReviewAt,
      'lastReviewedAt': lastReviewedAt,
      'correctCount': correctCount,
      'lapseCount': lapseCount,
      'mistakeConsecutiveCorrect': mistakeConsecutiveCorrect,
      'lastMistakeAt': lastMistakeAt,
      'lastMistakeVerifyAt': lastMistakeVerifyAt,
      'mistakeCleared': mistakeCleared,
      'createdAt': createdAt,
    };
  }

  factory VocabCard.fromJson(Map<String, dynamic> json) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return VocabCard(
      id: (json['id'] ?? '').toString(),
      deckId: (json['deckId'] ?? '').toString(),
      word: (json['word'] ?? '').toString(),
      phonetic: (json['phonetic'] ?? '').toString(),
      partOfSpeech: (json['partOfSpeech'] ?? '').toString(),
      meaning: (json['meaning'] ?? '').toString(),
      example: (json['example'] ?? '').toString(),
      exampleTranslation: (json['exampleTranslation'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
      tags: (json['tags'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      isStarred: json['isStarred'] == true,
      ttsLocaleOverride: json['ttsLocaleOverride']?.toString(),
      segments: (json['segments'] as List<dynamic>?)
              ?.whereType<List<dynamic>>()
              .map(PhonicsSegment.fromCompactList)
              .toList() ??
          const [],
      repetitions: (json['repetitions'] as num?)?.toInt() ?? 0,
      intervalDays: (json['intervalDays'] as num?)?.toInt() ?? 0,
      easeFactor: (json['easeFactor'] as num?)?.toDouble() ?? 2.5,
      nextReviewAt: (json['nextReviewAt'] as num?)?.toInt() ?? nowMs,
      lastReviewedAt: (json['lastReviewedAt'] as num?)?.toInt(),
      correctCount: (json['correctCount'] as num?)?.toInt() ?? 0,
      lapseCount: (json['lapseCount'] as num?)?.toInt() ?? 0,
      mistakeConsecutiveCorrect:
          (json['mistakeConsecutiveCorrect'] as num?)?.toInt() ?? 0,
      lastMistakeAt: (json['lastMistakeAt'] as num?)?.toInt(),
      lastMistakeVerifyAt: (json['lastMistakeVerifyAt'] as num?)?.toInt(),
      mistakeCleared: json['mistakeCleared'] == true,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? nowMs,
    );
  }
}
