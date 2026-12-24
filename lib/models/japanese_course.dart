import 'dart:convert';

import 'package:flutter/services.dart';

import 'study_stats.dart';

/// 日语专属三态掌握进度（与 Excel 打卡表「未学习 / 记忆中 / 已掌握」一一对应）
enum JaMasteryStatus {
  unlearned('unlearned', '未学习'),
  learning('learning', '记忆中'),
  mastered('mastered', '已掌握');

  final String code;
  final String label;

  const JaMasteryStatus(this.code, this.label);

  static JaMasteryStatus fromCode(String? raw) {
    for (final v in values) {
      if (v.code == raw) return v;
    }
    return JaMasteryStatus.unlearned;
  }

  JaMasteryStatus get next {
    switch (this) {
      case JaMasteryStatus.unlearned:
        return JaMasteryStatus.learning;
      case JaMasteryStatus.learning:
        return JaMasteryStatus.mastered;
      case JaMasteryStatus.mastered:
        return JaMasteryStatus.unlearned;
    }
  }
}

class JaKanaDayPlan {
  final String day;
  final String coverage;
  final int count;

  const JaKanaDayPlan({
    required this.day,
    required this.coverage,
    required this.count,
  });

  factory JaKanaDayPlan.fromJson(Map<String, dynamic> j) => JaKanaDayPlan(
        day: (j['day'] ?? '').toString(),
        coverage: (j['coverage'] ?? '').toString(),
        count: (j['count'] as num?)?.toInt() ?? 0,
      );
}

class JaRedLine {
  final String title;
  final String detail;

  const JaRedLine({required this.title, required this.detail});

  factory JaRedLine.fromJson(Map<String, dynamic> j) => JaRedLine(
        title: (j['title'] ?? '').toString(),
        detail: (j['detail'] ?? '').toString(),
      );
}

class JaSeionItem {
  final int id;
  final String day;
  final String row;
  final String hira;
  final String kata;
  final String romaji;
  final String approxZh;
  final String mnemonic;
  final String warning;
  final bool isPitfall;

  const JaSeionItem({
    required this.id,
    required this.day,
    required this.row,
    required this.hira,
    required this.kata,
    required this.romaji,
    required this.approxZh,
    required this.mnemonic,
    required this.warning,
    required this.isPitfall,
  });

  factory JaSeionItem.fromJson(Map<String, dynamic> j) => JaSeionItem(
        id: (j['id'] as num?)?.toInt() ?? 0,
        day: (j['day'] ?? '').toString(),
        row: (j['row'] ?? '').toString(),
        hira: (j['hira'] ?? '').toString(),
        kata: (j['kata'] ?? '').toString(),
        romaji: (j['romaji'] ?? '').toString(),
        approxZh: (j['approxZh'] ?? '').toString(),
        mnemonic: (j['mnemonic'] ?? '').toString(),
        warning: (j['warning'] ?? '').toString(),
        isPitfall: j['isPitfall'] == true,
      );
}

class JaKanaPair {
  final String hira;
  final String kata;
  final String romaji;

  const JaKanaPair({
    required this.hira,
    required this.kata,
    required this.romaji,
  });

  factory JaKanaPair.fromJson(Map<String, dynamic> j) => JaKanaPair(
        hira: (j['hira'] ?? '').toString(),
        kata: (j['kata'] ?? '').toString(),
        romaji: (j['romaji'] ?? '').toString(),
      );
}

class JaDakuonRule {
  final String category;
  final String baseRow;
  final String targetRow;
  final String mark;
  final List<JaKanaPair> items;
  final String tip;

  const JaDakuonRule({
    required this.category,
    required this.baseRow,
    required this.targetRow,
    required this.mark,
    required this.items,
    required this.tip,
  });

  factory JaDakuonRule.fromJson(Map<String, dynamic> j) => JaDakuonRule(
        category: (j['category'] ?? '').toString(),
        baseRow: (j['baseRow'] ?? '').toString(),
        targetRow: (j['targetRow'] ?? '').toString(),
        mark: (j['mark'] ?? '').toString(),
        items: (j['items'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaKanaPair.fromJson)
            .toList(),
        tip: (j['tip'] ?? '').toString(),
      );
}

class JaYoonRow {
  final String category;
  final String base;
  final List<JaKanaPair> combos;
  final String examples;

  const JaYoonRow({
    required this.category,
    required this.base,
    required this.combos,
    required this.examples,
  });

  factory JaYoonRow.fromJson(Map<String, dynamic> j) => JaYoonRow(
        category: (j['category'] ?? '').toString(),
        base: (j['base'] ?? '').toString(),
        combos: (j['combos'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaKanaPair.fromJson)
            .toList(),
        examples: (j['examples'] ?? '').toString(),
      );
}

class JaSpecialSoundRule {
  final String kind;
  final String symbol;
  final String rule;
  final String examples;

  const JaSpecialSoundRule({
    required this.kind,
    required this.symbol,
    required this.rule,
    required this.examples,
  });

  factory JaSpecialSoundRule.fromJson(Map<String, dynamic> j) =>
      JaSpecialSoundRule(
        kind: (j['kind'] ?? '').toString(),
        symbol: (j['symbol'] ?? '').toString(),
        rule: (j['rule'] ?? '').toString(),
        examples: (j['examples'] ?? '').toString(),
      );
}

class JaConfusedGroup {
  final String pair;
  final String readings;
  final String tip;

  const JaConfusedGroup({
    required this.pair,
    required this.readings,
    required this.tip,
  });

  factory JaConfusedGroup.fromJson(Map<String, dynamic> j) => JaConfusedGroup(
        pair: (j['pair'] ?? '').toString(),
        readings: (j['readings'] ?? '').toString(),
        tip: (j['tip'] ?? '').toString(),
      );

  /// 拆出该组里的单个假名，方便逐个点读对比
  List<String> get individualKana => pair
      .split(RegExp(r'\s*vs\s*', caseSensitive: false))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}

class JaSelfTestQuestion {
  final int id;
  final String kana;
  final String day;
  final String hint;
  final String answer;

  const JaSelfTestQuestion({
    required this.id,
    required this.kana,
    required this.day,
    required this.hint,
    required this.answer,
  });

  factory JaSelfTestQuestion.fromJson(Map<String, dynamic> j) =>
      JaSelfTestQuestion(
        id: (j['id'] as num?)?.toInt() ?? 0,
        kana: (j['kana'] ?? '').toString(),
        day: (j['day'] ?? '').toString(),
        hint: (j['hint'] ?? '').toString(),
        answer: (j['answer'] ?? '').toString().toLowerCase(),
      );
}

class JaKanaGuideData {
  final List<JaKanaDayPlan> dayPlans;
  final List<JaRedLine> redLines;
  final List<JaSeionItem> seion;
  final List<JaDakuonRule> dakuonRules;
  final List<JaYoonRow> yoonRows;
  final List<JaSpecialSoundRule> specialRules;
  final List<JaConfusedGroup> confusedGroups;
  final List<JaSelfTestQuestion> selfTest;

  const JaKanaGuideData({
    required this.dayPlans,
    required this.redLines,
    required this.seion,
    required this.dakuonRules,
    required this.yoonRows,
    required this.specialRules,
    required this.confusedGroups,
    required this.selfTest,
  });

  factory JaKanaGuideData.fromJson(Map<String, dynamic> j) => JaKanaGuideData(
        dayPlans: (j['dayPlans'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaKanaDayPlan.fromJson)
            .toList(),
        redLines: (j['redLines'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaRedLine.fromJson)
            .toList(),
        seion: (j['seion'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaSeionItem.fromJson)
            .toList(),
        dakuonRules: (j['dakuonRules'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaDakuonRule.fromJson)
            .toList(),
        yoonRows: (j['yoonRows'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaYoonRow.fromJson)
            .toList(),
        specialRules: (j['specialRules'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaSpecialSoundRule.fromJson)
            .toList(),
        confusedGroups: (j['confusedGroups'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaConfusedGroup.fromJson)
            .toList(),
        selfTest: (j['selfTest'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaSelfTestQuestion.fromJson)
            .toList(),
      );
}

class JaWordDayTopic {
  final String day;
  final String topic;
  final int count;

  const JaWordDayTopic({
    required this.day,
    required this.topic,
    required this.count,
  });

  factory JaWordDayTopic.fromJson(Map<String, dynamic> j) => JaWordDayTopic(
        day: (j['day'] ?? '').toString(),
        topic: (j['topic'] ?? '').toString(),
        count: (j['count'] as num?)?.toInt() ?? 20,
      );
}

class JaReviewNode {
  final String milestone;
  final String advice;

  const JaReviewNode({required this.milestone, required this.advice});

  factory JaReviewNode.fromJson(Map<String, dynamic> j) => JaReviewNode(
        milestone: (j['milestone'] ?? '').toString(),
        advice: (j['advice'] ?? '').toString(),
      );
}

class JaCoreWord {
  final int id;
  final String day;
  final String topic;
  final String kana;
  final String kanji;
  final String romaji;
  final String meaning;
  final String note;

  const JaCoreWord({
    required this.id,
    required this.day,
    required this.topic,
    required this.kana,
    required this.kanji,
    required this.romaji,
    required this.meaning,
    required this.note,
  });

  factory JaCoreWord.fromJson(Map<String, dynamic> j) => JaCoreWord(
        id: (j['id'] as num?)?.toInt() ?? 0,
        day: (j['day'] ?? '').toString(),
        topic: (j['topic'] ?? '').toString(),
        kana: (j['kana'] ?? '').toString(),
        kanji: (j['kanji'] ?? '').toString(),
        romaji: (j['romaji'] ?? '').toString(),
        meaning: (j['meaning'] ?? '').toString(),
        note: (j['note'] ?? '').toString(),
      );

  /// 朗读文本（遇到 "いい / よい" 这类双读音取首个自然读音）
  String get speakText => kana.split('/').first.trim();

  /// 听写时全部可接受的正确答案（假名、汉字、罗马音均支持自动判对）
  Set<String> get acceptedAnswers {
    final set = <String>{};
    for (final part in kana.split('/')) {
      final t = part.trim();
      if (t.isNotEmpty) set.add(t);
    }
    if (kanji.isNotEmpty) {
      for (final part in kanji.split('/')) {
        final t = part.trim();
        if (t.isNotEmpty) set.add(t);
      }
    }
    for (final part in romaji.split('/')) {
      final t = part.trim().toLowerCase().replaceAll(' ', '');
      if (t.isNotEmpty) set.add(t);
    }
    return set;
  }

  bool matchesInput(String rawInput) {
    final normalized = rawInput.trim().toLowerCase().replaceAll(' ', '');
    if (normalized.isEmpty) return false;
    return acceptedAnswers.contains(normalized) ||
        acceptedAnswers.contains(rawInput.trim());
  }
}

class Ja200CoreData {
  final List<JaWordDayTopic> dayTopics;
  final List<JaReviewNode> reviewNodes;
  final List<JaCoreWord> words;

  const Ja200CoreData({
    required this.dayTopics,
    required this.reviewNodes,
    required this.words,
  });

  factory Ja200CoreData.fromJson(Map<String, dynamic> j) => Ja200CoreData(
        dayTopics: (j['dayTopics'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaWordDayTopic.fromJson)
            .toList(),
        reviewNodes: (j['reviewNodes'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaReviewNode.fromJson)
            .toList(),
        words: (j['words'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(JaCoreWord.fromJson)
            .toList(),
      );
}

/// 日语专属独立进度存储模型（与英语板块 100% 隔离，互不影响）
class JaStudyProgress {
  /// 清音 46 音打卡状态（key: 平假名, value: unlearned/learning/mastered）
  final Map<String, String> kanaStatus;

  /// 200 必背词打卡状态（key: 词序号 1..200, value: unlearned/learning/mastered）
  final Map<int, String> wordStatus;

  /// 200 必背词复习次数
  final Map<int, int> wordReviewCount;

  /// 200 必背词个人易错笔记
  final Map<int, String> wordNotes;

  /// 日语专属每日目标词数（独立于英语 dailyGoal）
  final int dailyGoal;

  /// 翻卡正面是否隐藏罗马音（呼应红线 #6：尽早丢罗马音）
  final bool hideRomaji;

  /// 日语独立每日打卡统计（key: yyyy-MM-dd）
  final Map<String, DailyStudyStat> dailyStats;

  const JaStudyProgress({
    this.kanaStatus = const {},
    this.wordStatus = const {},
    this.wordReviewCount = const {},
    this.wordNotes = const {},
    this.dailyGoal = 20,
    this.hideRomaji = false,
    this.dailyStats = const {},
  });

  JaMasteryStatus statusOfKana(String hira) =>
      JaMasteryStatus.fromCode(kanaStatus[hira]);

  JaMasteryStatus statusOfWord(int id) =>
      JaMasteryStatus.fromCode(wordStatus[id]);

  int reviewCountOfWord(int id) => wordReviewCount[id] ?? 0;

  String noteOfWord(int id) => wordNotes[id] ?? '';

  int get masteredKanaCount =>
      kanaStatus.values.where((v) => v == JaMasteryStatus.mastered.code).length;

  int get learningKanaCount =>
      kanaStatus.values.where((v) => v == JaMasteryStatus.learning.code).length;

  int get masteredWordCount =>
      wordStatus.values.where((v) => v == JaMasteryStatus.mastered.code).length;

  int get learningWordCount =>
      wordStatus.values.where((v) => v == JaMasteryStatus.learning.code).length;

  JaStudyProgress copyWith({
    Map<String, String>? kanaStatus,
    Map<int, String>? wordStatus,
    Map<int, int>? wordReviewCount,
    Map<int, String>? wordNotes,
    int? dailyGoal,
    bool? hideRomaji,
    Map<String, DailyStudyStat>? dailyStats,
  }) {
    return JaStudyProgress(
      kanaStatus: kanaStatus ?? this.kanaStatus,
      wordStatus: wordStatus ?? this.wordStatus,
      wordReviewCount: wordReviewCount ?? this.wordReviewCount,
      wordNotes: wordNotes ?? this.wordNotes,
      dailyGoal: dailyGoal ?? this.dailyGoal,
      hideRomaji: hideRomaji ?? this.hideRomaji,
      dailyStats: dailyStats ?? this.dailyStats,
    );
  }

  Map<String, dynamic> toJson() => {
        'kanaStatus': kanaStatus,
        'wordStatus': wordStatus.map((k, v) => MapEntry(k.toString(), v)),
        'wordReviewCount':
            wordReviewCount.map((k, v) => MapEntry(k.toString(), v)),
        'wordNotes': wordNotes.map((k, v) => MapEntry(k.toString(), v)),
        'dailyGoal': dailyGoal,
        'hideRomaji': hideRomaji,
        'dailyStats': dailyStats.map((k, v) => MapEntry(k, v.toJson())),
      };

  factory JaStudyProgress.fromJson(Map<String, dynamic> j) {
    final ks = <String, String>{};
    if (j['kanaStatus'] is Map) {
      (j['kanaStatus'] as Map).forEach((k, v) {
        ks[k.toString()] = v.toString();
      });
    }
    final ws = <int, String>{};
    if (j['wordStatus'] is Map) {
      (j['wordStatus'] as Map).forEach((k, v) {
        final id = int.tryParse(k.toString());
        if (id != null) ws[id] = v.toString();
      });
    }
    final wrc = <int, int>{};
    if (j['wordReviewCount'] is Map) {
      (j['wordReviewCount'] as Map).forEach((k, v) {
        final id = int.tryParse(k.toString());
        if (id != null && v is num) wrc[id] = v.toInt();
      });
    }
    final wn = <int, String>{};
    if (j['wordNotes'] is Map) {
      (j['wordNotes'] as Map).forEach((k, v) {
        final id = int.tryParse(k.toString());
        if (id != null && v.toString().isNotEmpty) wn[id] = v.toString();
      });
    }
    final ds = <String, DailyStudyStat>{};
    if (j['dailyStats'] is Map) {
      (j['dailyStats'] as Map).forEach((k, v) {
        if (v is Map<String, dynamic>) {
          ds[k.toString()] = DailyStudyStat.fromJson(v);
        }
      });
    }
    return JaStudyProgress(
      kanaStatus: ks,
      wordStatus: ws,
      wordReviewCount: wrc,
      wordNotes: wn,
      dailyGoal: ((j['dailyGoal'] as num?)?.toInt() ?? 20).clamp(5, 200),
      hideRomaji: j['hideRomaji'] == true,
      dailyStats: ds,
    );
  }
}

/// 日语专属课程离线资产加载器
class JapaneseCourseService {
  static const String kanaGuideAsset = 'assets/vocab/ja_kana_guide.json';
  static const String core200Asset = 'assets/vocab/ja_200_core.json';

  JaKanaGuideData? _kanaCache;
  Ja200CoreData? _core200Cache;

  Future<JaKanaGuideData> loadKanaGuide() async {
    if (_kanaCache != null) return _kanaCache!;
    final raw = await rootBundle.loadString(kanaGuideAsset);
    final data = JaKanaGuideData.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
    _kanaCache = data;
    return data;
  }

  Future<Ja200CoreData> load200Core() async {
    if (_core200Cache != null) return _core200Cache!;
    final raw = await rootBundle.loadString(core200Asset);
    final data = Ja200CoreData.fromJson(
      jsonDecode(raw) as Map<String, dynamic>,
    );
    _core200Cache = data;
    return data;
  }
}
