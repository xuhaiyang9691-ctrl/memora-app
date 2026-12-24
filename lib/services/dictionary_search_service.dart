import '../data/seed_decks.dart';
import '../models/phonics_segment.dart';
import '../models/vocab_card.dart';
import '../state/vocab_store.dart';
import 'word_pool_service.dart';

/// 查词结果条目（统一封装用户词库卡片与未解锁离线大词池条目）
class DictionaryEntry {
  final String word;
  final String phonetic;
  final String partOfSpeech;
  final String meaning;
  final String example;
  final String exampleTranslation;
  final String note;
  final List<String> tags;
  final List<PhonicsSegment> segments;
  final DeckLanguage language;

  /// 来源标签（如「英语高频 6000 词池」「常见英语词组池」「我的词库 · 职场英语」）
  final String sourceLabel;

  /// 若已在用户词库中，记录其 cardId 与 deckId
  final String? existingCardId;
  final String? existingDeckId;

  const DictionaryEntry({
    required this.word,
    this.phonetic = '',
    this.partOfSpeech = '',
    required this.meaning,
    this.example = '',
    this.exampleTranslation = '',
    this.note = '',
    this.tags = const [],
    this.segments = const [],
    required this.language,
    required this.sourceLabel,
    this.existingCardId,
    this.existingDeckId,
  });

  bool get isInUserDeck => existingCardId != null;

  VocabCard toPreviewCard() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return VocabCard(
      id: existingCardId ?? 'dict_${word.hashCode}',
      deckId: existingDeckId ?? SeedData.cefrA1DeckId,
      word: word,
      phonetic: phonetic,
      partOfSpeech: partOfSpeech,
      meaning: meaning,
      example: example,
      exampleTranslation: exampleTranslation,
      note: note,
      tags: tags,
      segments: segments,
      nextReviewAt: now,
      createdAt: now,
    );
  }
}

/// 全库中英日双向查词服务：整合用户词库 + 6000 英语 + 1000 英语词组 + 3000 日语词池
class DictionarySearchService {
  final WordPoolService _wordPool;

  List<DictionaryEntry>? _staticPoolCache;

  DictionarySearchService({WordPoolService? wordPool})
      : _wordPool = wordPool ?? WordPoolService();

  /// 懒加载并缓存全部离线静态大词池（约 10,000+ 词条）
  Future<List<DictionaryEntry>> _ensureStaticPoolsLoaded() async {
    if (_staticPoolCache != null) return _staticPoolCache!;

    final entries = <DictionaryEntry>[];
    final seen = <String>{};

    void addPool(
      List<WordPoolEntry> pool,
      DeckLanguage lang,
      String sourceLabel,
    ) {
      for (final e in pool) {
        final key = '${lang.code}::${e.word.trim().toLowerCase()}';
        if (seen.contains(key)) continue;
        seen.add(key);
        entries.add(
          DictionaryEntry(
            word: e.word,
            phonetic: e.phonetic,
            partOfSpeech: e.partOfSpeech,
            meaning: e.meaning,
            example: e.example,
            exampleTranslation: e.exampleTranslation,
            note: e.note,
            tags: e.tags,
            segments: e.segments,
            language: lang,
            sourceLabel: sourceLabel,
          ),
        );
      }
    }

    // 0. 补充最常用基础日常问候与高频交流词条，确保基础中文词（如“你好”“早上好”“谢谢”“晚安”）离线必有精准匹配
    const dailyEssentials = <DictionaryEntry>[
      DictionaryEntry(
        word: 'hello',
        phonetic: '/həˈloʊ/',
        partOfSpeech: 'int.',
        meaning: '你好；喂；哈喽；打招呼',
        example: 'Hello! Nice to meet you.',
        exampleTranslation: '你好！很高兴认识你。',
        language: DeckLanguage.english,
        sourceLabel: '基础高频日常词',
      ),
      DictionaryEntry(
        word: 'good morning',
        phonetic: '/ɡʊd ˈmɔːrnɪŋ/',
        partOfSpeech: 'phrase',
        meaning: '早上好；早安',
        example: 'Good morning! Did you sleep well?',
        exampleTranslation: '早上好！你睡得好吗？',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'good afternoon',
        phonetic: '/ɡʊd ˌæftərˈnuːn/',
        partOfSpeech: 'phrase',
        meaning: '下午好',
        example: 'Good afternoon, everyone.',
        exampleTranslation: '大家下午好。',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'good evening',
        phonetic: '/ɡʊd ˈiːvnɪŋ/',
        partOfSpeech: 'phrase',
        meaning: '晚上好',
        example: 'Good evening, welcome to our hotel.',
        exampleTranslation: '晚上好，欢迎光临我们酒店。',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'good night',
        phonetic: '/ɡʊd naɪt/',
        partOfSpeech: 'phrase',
        meaning: '晚安',
        example: 'Good night, sweet dreams!',
        exampleTranslation: '晚安，做个好梦！',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'how are you',
        phonetic: '/haʊ ɑːr juː/',
        partOfSpeech: 'phrase',
        meaning: '你好吗；你最近怎么样',
        example: 'Hi Tom, how are you doing today?',
        exampleTranslation: '嗨汤姆，你今天怎么样？',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'nice to meet you',
        phonetic: '/naɪs tuː miːt juː/',
        partOfSpeech: 'phrase',
        meaning: '很高兴认识你；幸会',
        example: 'Hello, I am Alex. Nice to meet you!',
        exampleTranslation: '你好，我是亚历克斯。很高兴认识你！',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'thank you',
        phonetic: '/θæŋk juː/',
        partOfSpeech: 'phrase',
        meaning: '谢谢；谢谢你；感谢',
        example: 'Thank you so much for your help.',
        exampleTranslation: '非常感谢你的帮助。',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: "you're welcome",
        phonetic: '/jʊr ˈwelkəm/',
        partOfSpeech: 'phrase',
        meaning: '不客气；不用谢',
        example: "You're welcome! Anytime.",
        exampleTranslation: '不客气！随时效劳。',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'excuse me',
        phonetic: '/ɪkˈskjuːz miː/',
        partOfSpeech: 'phrase',
        meaning: '打扰一下；请问；劳驾；不好意思',
        example: 'Excuse me, where is the nearest subway station?',
        exampleTranslation: '打扰一下，最近的地铁站在哪里？',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'see you',
        phonetic: '/siː juː/',
        partOfSpeech: 'phrase',
        meaning: '再见；回头见；下次见',
        example: 'See you tomorrow morning!',
        exampleTranslation: '明天早上见！',
        language: DeckLanguage.english,
        sourceLabel: '常见英语词组 (日常)',
      ),
      DictionaryEntry(
        word: 'こんにちは',
        phonetic: 'konnichiwa',
        partOfSpeech: '感叹',
        meaning: '你好（日语白天常用问候）',
        example: 'こんにちは、お元気ですか。',
        exampleTranslation: '你好，你最近好吗？',
        language: DeckLanguage.japanese,
        sourceLabel: '日语日常核心',
      ),
      DictionaryEntry(
        word: 'おはようございます',
        phonetic: 'ohayou gozaimasu',
        partOfSpeech: '感叹',
        meaning: '早上好；早安（敬语）',
        example: 'おはようございます、今日もよろしくお願いします。',
        exampleTranslation: '早上好，今天也请多关照。',
        language: DeckLanguage.japanese,
        sourceLabel: '日语日常核心',
      ),
      DictionaryEntry(
        word: 'ありがとうございます',
        phonetic: 'arigatou gozaimasu',
        partOfSpeech: '感叹',
        meaning: '谢谢；非常感谢（敬语）',
        example: '本当にありがとうございます。',
        exampleTranslation: '真的非常感谢。',
        language: DeckLanguage.japanese,
        sourceLabel: '日语日常核心',
      ),
      DictionaryEntry(
        word: 'すみません',
        phonetic: 'sumimasen',
        partOfSpeech: '感叹',
        meaning: '对不起；不好意思；打扰一下；请问',
        example: 'すみません、駅はどこですか。',
        exampleTranslation: '请问，车站在哪里？',
        language: DeckLanguage.japanese,
        sourceLabel: '日语日常核心',
      ),
      DictionaryEntry(
        word: 'さようなら',
        phonetic: 'sayounara',
        partOfSpeech: '感叹',
        meaning: '再见；拜拜',
        example: 'さようなら、また会いましょう。',
        exampleTranslation: '再见，下次再见吧。',
        language: DeckLanguage.japanese,
        sourceLabel: '日语日常核心',
      ),
    ];
    for (final e in dailyEssentials) {
      final key = '${e.language.code}::${e.word.trim().toLowerCase()}';
      if (seen.add(key)) {
        entries.add(e);
      }
    }

    try {
      final results = await Future.wait([
        _wordPool.loadPool(WordPoolService.cefrA1Asset),
        _wordPool.loadPool(WordPoolService.english6000Asset),
        _wordPool.loadPool(WordPoolService.englishPhrasesAsset),
        _wordPool.loadPool(WordPoolService.japaneseCommonAsset),
      ]);
      addPool(results[0], DeckLanguage.english, 'CEFR A1（零基础生存 1000词）');
      addPool(results[2], DeckLanguage.english, '英语常见短语 (2000词池)');
      addPool(results[1], DeckLanguage.english, '英语常见单词 (8000词池)');
      addPool(results[3], DeckLanguage.japanese, '日语常用核心 (3000词池)');
    } catch (_) {
      // 忽略异常，继续合并内置种子词条
    }

    // 兜底补充其他内置精选词条（日常口语/职场商务/雅思/法西语）
    final seedDecks = {for (final d in SeedData.buildDecks()) d.id: d};
    for (final c in SeedData.buildCards()) {
      final deck = seedDecks[c.deckId];
      final lang = deck?.language ?? DeckLanguage.english;
      final key = '${lang.code}::${c.word.trim().toLowerCase()}';
      if (seen.contains(key)) continue;
      seen.add(key);
      entries.add(
        DictionaryEntry(
          word: c.word,
          phonetic: c.phonetic,
          partOfSpeech: c.partOfSpeech,
          meaning: c.meaning,
          example: c.example,
          exampleTranslation: c.exampleTranslation,
          note: c.note,
          tags: c.tags,
          segments: c.segments,
          language: lang,
          sourceLabel: '内置精选 · ${deck?.name ?? "词库"}',
        ),
      );
    }

    _staticPoolCache = entries;
    return entries;
  }

  /// 获取总可查询词条量
  Future<int> getTotalIndexCount(VocabStore store) async {
    final staticEntries = await _ensureStaticPoolsLoaded();
    return staticEntries.length + store.cards.length;
  }

  /// 中英文/日语双向检索（支持精准匹配优先、前缀匹配、中文释义匹配与分类过滤）
  /// [scope]: 'all' | 'english' | 'phrases' | 'japanese' | 'mine'
  Future<List<DictionaryEntry>> search(
    String rawQuery,
    VocabStore store, {
    String scope = 'all',
    int limit = 50,
  }) async {
    final query = rawQuery.trim().toLowerCase();
    if (query.isEmpty) return const [];

    final staticEntries = await _ensureStaticPoolsLoaded();
    final scored = <({DictionaryEntry entry, int score})>[];
    final seenKeys = <String>{};

    bool matchesScope(DictionaryEntry e) {
      switch (scope) {
        case 'english':
          return e.language == DeckLanguage.english && !e.word.contains(' ');
        case 'phrases':
          return e.language == DeckLanguage.english &&
              (e.word.contains(' ') || e.sourceLabel.contains('词组'));
        case 'japanese':
          return e.language == DeckLanguage.japanese;
        case 'mine':
          return e.isInUserDeck;
        default:
          return true;
      }
    }

    int scoreEntry(DictionaryEntry e) {
      final w = e.word.toLowerCase();
      final m = e.meaning.toLowerCase();
      final p = e.phonetic.toLowerCase();

      if (w == query) return 1000 + (e.isInUserDeck ? 30 : 0);
      if (w.startsWith(query)) return 800 - (w.length - query.length).clamp(0, 80);
      if (m == query) return 750;

      // 中文精确分号/逗号词义命中（如搜“坚持”优先命中“坚持；忍耐”）
      if (m.contains(query)) {
        final idx = m.indexOf(query);
        final bonus = (idx == 0 || '；;，,（('.contains(m[idx - 1])) ? 120 : 0;
        return 560 + bonus - idx.clamp(0, 60);
      }

      if (w.contains(query)) return 520 - w.indexOf(query).clamp(0, 50);
      if (p.contains(query)) return 460;
      if (e.example.toLowerCase().contains(query)) return 240;
      if (e.exampleTranslation.toLowerCase().contains(query)) return 220;
      return 0;
    }

    // 1. 优先索引用户当前所有词库卡片（包括用户手动新建和导入的卡片）
    for (final card in store.cards) {
      final deck = store.deckById(card.deckId);
      final lang = deck?.language ?? DeckLanguage.english;
      final entry = DictionaryEntry(
        word: card.word,
        phonetic: card.phonetic,
        partOfSpeech: card.partOfSpeech,
        meaning: card.meaning,
        example: card.example,
        exampleTranslation: card.exampleTranslation,
        note: card.note,
        tags: card.tags,
        segments: card.segments,
        language: lang,
        sourceLabel: '我的词库 · ${deck?.name ?? "自定义"}',
        existingCardId: card.id,
        existingDeckId: card.deckId,
      );
      final key = '${lang.code}::${card.word.trim().toLowerCase()}';
      seenKeys.add(key);

      if (!matchesScope(entry)) continue;
      final sc = scoreEntry(entry);
      if (sc > 0) {
        scored.add((entry: entry, score: sc + 20));
      }
    }

    // 2. 检索全量 10,000+ 离线大词池
    if (scope != 'mine') {
      for (final entry in staticEntries) {
        final key = '${entry.language.code}::${entry.word.trim().toLowerCase()}';
        if (seenKeys.contains(key)) continue;
        if (!matchesScope(entry)) continue;
        final sc = scoreEntry(entry);
        if (sc > 0) {
          scored.add((entry: entry, score: sc));
        }
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(limit).map((e) => e.entry).toList();
  }
}
