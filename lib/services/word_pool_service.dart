import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../models/phonics_segment.dart';
import '../models/vocab_card.dart';

/// 离线大词池条目（对应 assets/vocab/*.json 压缩格式）
class WordPoolEntry {
  final String word;
  final String phonetic;
  final String partOfSpeech;
  final String meaning;
  final String example;
  final String exampleTranslation;
  final String note;
  final List<String> tags;
  final List<PhonicsSegment> segments;

  const WordPoolEntry({
    required this.word,
    required this.phonetic,
    required this.partOfSpeech,
    required this.meaning,
    this.example = '',
    this.exampleTranslation = '',
    this.note = '',
    this.tags = const [],
    this.segments = const [],
  });

  factory WordPoolEntry.fromCompactJson(Map<String, dynamic> json) {
    return WordPoolEntry(
      word: (json['w'] ?? '').toString(),
      phonetic: (json['p'] ?? '').toString(),
      partOfSpeech: (json['pos'] ?? '').toString(),
      meaning: (json['m'] ?? '').toString(),
      example: (json['ex'] ?? '').toString(),
      exampleTranslation: (json['exz'] ?? '').toString(),
      note: (json['n'] ?? '').toString(),
      tags: (json['t'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      segments: (json['s'] as List<dynamic>?)
              ?.whereType<List<dynamic>>()
              .map(PhonicsSegment.fromCompactList)
              .toList() ??
          const [],
    );
  }
}

/// 离线海量词池按需加载服务（CEFR A1 1000 生存词库 + 查词/翻译用 8000 英语/2000 短语/3000 日语词池）
class WordPoolService {
  static const String cefrA1Asset = 'assets/vocab/cefr_a1_1000.json';
  static const String english6000Asset = 'assets/vocab/en_core_6000.json';
  static const String englishPhrasesAsset = 'assets/vocab/en_phrases_pool.json';
  static const String japaneseCommonAsset = 'assets/vocab/ja_common.json';

  final Map<String, List<WordPoolEntry>> _cache = {};
  final Random _random = Random();

  /// 加载指定离线词池全部条目（首次解析后常驻内存缓存）
  Future<List<WordPoolEntry>> loadPool(String assetPath) async {
    final cached = _cache[assetPath];
    if (cached != null) return cached;

    final raw = await rootBundle.loadString(assetPath);
    final decoded = jsonDecode(raw) as List<dynamic>;
    final entries = decoded
        .whereType<Map<String, dynamic>>()
        .map(WordPoolEntry.fromCompactJson)
        .where((e) => e.word.isNotEmpty && e.meaning.isNotEmpty)
        .toList(growable: false);

    _cache[assetPath] = entries;
    return entries;
  }

  /// 从词池提取最多 [count] 条不重复新单词/短语并转换为 VocabCard
  /// [randomOrder] 为 true 时，从全部未释放的词池中随机打散抽取排布到每日！
  Future<({List<VocabCard> cards, int nextIndex, int totalCount})> sliceCards({
    required String assetPath,
    required String deckId,
    required int startIndex,
    required int count,
    Set<String> existingWordsLower = const {},
    bool randomOrder = true,
  }) async {
    final pool = await loadPool(assetPath);
    final total = pool.length;
    final now = DateTime.now().millisecondsSinceEpoch;
    final result = <VocabCard>[];

    if (randomOrder) {
      // 从所有尚未进入该词库的词条中真正随机打散抽样，每天排布均不重复且告别 A-Z 连排
      final availableIndices = <int>[];
      for (int i = 0; i < total; i++) {
        final key = pool[i].word.trim().toLowerCase();
        if (!existingWordsLower.contains(key)) {
          availableIndices.add(i);
        }
      }
      availableIndices.shuffle(_random);
      final chosen = availableIndices.take(count).toList();
      for (int i = 0; i < chosen.length; i++) {
        final idx = chosen[i];
        final entry = pool[idx];
        result.add(
          VocabCard(
            id: 'pool_${deckId}_${idx}_${now}_$i',
            deckId: deckId,
            word: entry.word,
            phonetic: entry.phonetic,
            partOfSpeech: entry.partOfSpeech,
            meaning: entry.meaning,
            example: entry.example,
            exampleTranslation: entry.exampleTranslation,
            note: entry.note,
            tags: entry.tags,
            segments: entry.segments,
            nextReviewAt: now,
            createdAt: now + i,
          ),
        );
      }
      final nextCount = (existingWordsLower.length + result.length).clamp(0, total);
      return (cards: result, nextIndex: nextCount, totalCount: total);
    }

    // 顺序模式（如 CEFR A1）：严格从词池第 1 条起按 CSV 原顺序扫描，跳过已释放词汇，
    // 即使中途调小又调大每日词数也绝不跳词、绝不打乱顺序
    int cursor = 0;
    while (cursor < total && result.length < count) {
      final entry = pool[cursor];
      final key = entry.word.trim().toLowerCase();
      cursor += 1;
      if (existingWordsLower.contains(key)) {
        continue;
      }
      result.add(
        VocabCard(
          id: 'pool_${deckId}_$cursor',
          deckId: deckId,
          word: entry.word,
          phonetic: entry.phonetic,
          partOfSpeech: entry.partOfSpeech,
          meaning: entry.meaning,
          example: entry.example,
          exampleTranslation: entry.exampleTranslation,
          note: entry.note,
          tags: entry.tags,
          segments: entry.segments,
          nextReviewAt: now,
          createdAt: now + result.length,
        ),
      );
    }

    final nextCount =
        (existingWordsLower.length + result.length).clamp(0, total);
    return (cards: result, nextIndex: nextCount, totalCount: total);
  }
}
