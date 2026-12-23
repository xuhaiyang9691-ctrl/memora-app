import 'dart:convert';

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

/// 离线海量词池按需加载服务（支持 6000 英语词池与 3000 日语词池，内存缓存避免重复解析）
class WordPoolService {
  static const String english6000Asset = 'assets/vocab/en_core_6000.json';
  static const String englishPhrasesAsset = 'assets/vocab/en_phrases_pool.json';
  static const String japaneseCommonAsset = 'assets/vocab/ja_common.json';

  final Map<String, List<WordPoolEntry>> _cache = {};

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

  /// 从词池的 [startIndex] 起提取最多 [count] 条新单词并转换为 VocabCard
  Future<({List<VocabCard> cards, int nextIndex, int totalCount})> sliceCards({
    required String assetPath,
    required String deckId,
    required int startIndex,
    required int count,
    Set<String> existingWordsLower = const {},
  }) async {
    final pool = await loadPool(assetPath);
    final total = pool.length;
    final now = DateTime.now().millisecondsSinceEpoch;

    final result = <VocabCard>[];
    int cursor = startIndex.clamp(0, total);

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

    return (cards: result, nextIndex: cursor, totalCount: total);
  }
}
