import '../models/ai_config.dart';
import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../state/vocab_store.dart';
import '../utils/date_utils.dart';
import 'word_pool_service.dart';

/// 今日词汇采集包（区分已复习词、薄弱遗忘词与兜底待学词）
class TodayStudyBundle {
  final List<VocabCard> studiedToday;
  final List<VocabCard> weakCards;
  final List<VocabCard> fallbackDueCards;

  const TodayStudyBundle({
    required this.studiedToday,
    required this.weakCards,
    required this.fallbackDueCards,
  });

  List<VocabCard> get primaryCards =>
      studiedToday.isNotEmpty ? studiedToday : fallbackDueCards;

  bool get isUsingFallbackDue => studiedToday.isEmpty && fallbackDueCards.isNotEmpty;

  int get totalCount => primaryCards.length;
}

/// Memora ⇄ 官方 Gemini 客户端傻瓜式双向联动引擎（零配置一键导出 & 一键回流吸词）
class GeminiBridgeService {
  static const String defaultInboxDeckId = 'deck_gemini_inbox';
  static const String defaultInboxDeckName = 'Gemini 联动生词本';

  /// 采集今日词汇包：
  /// - 若指定 [deckId]，则只精准采集该词库的今日批次/今日已学词汇（英语/词组/日语互不混杂）
  /// - 否则汇总全库今日已学词汇（含薄弱标记），若今日还没开背则自动取今日待学前 N 词
  static TodayStudyBundle collectTodayBundle(
    VocabStore store, {
    String? deckId,
    List<VocabCard>? sessionCards,
    List<VocabCard>? sessionWeakCards,
    int maxFallback = 20,
  }) {
    if (sessionCards != null && sessionCards.isNotEmpty) {
      return TodayStudyBundle(
        studiedToday: sessionCards,
        weakCards: sessionWeakCards ?? const [],
        fallbackDueCards: const [],
      );
    }

    final todayKey = StudyDateUtils.todayKey();
    final sourceCards =
        deckId != null ? store.cardsInDeck(deckId) : store.cards;
    final studied = <VocabCard>[];
    final weak = <VocabCard>[];

    for (final c in sourceCards) {
      if (c.lastReviewedAt == null) continue;
      final key = StudyDateUtils.toDateKey(
        DateTime.fromMillisecondsSinceEpoch(c.lastReviewedAt!),
      );
      if (key == todayKey) {
        studied.add(c);
        if (c.lapseCount > 0 || c.repetitions == 0 || c.isStarred) {
          weak.add(c);
        }
      }
    }

    studied.sort((a, b) => (b.lastReviewedAt ?? 0).compareTo(a.lastReviewedAt ?? 0));

    List<VocabCard> fallback = const <VocabCard>[];
    if (studied.isEmpty) {
      if (deckId != null) {
        final deck = store.deckById(deckId);
        // 优先取该每日更新词库当前批次的全部词条
        if (deck != null && deck.currentBatchCardIds.isNotEmpty) {
          final idSet = deck.currentBatchCardIds.toSet();
          fallback = sourceCards.where((c) => idSet.contains(c.id)).toList();
        }
        if (fallback.isEmpty) {
          fallback = store.buildStudyQueue(deckId: deckId, limit: maxFallback);
        }
      } else {
        fallback = store.buildStudyQueue(limit: maxFallback);
      }
    }

    return TodayStudyBundle(
      studiedToday: studied,
      weakCards: weak,
      fallbackDueCards: fallback,
    );
  }

  /// 一键生成可直接粘贴/分享给官方 Gemini 客户端的「今日学习联动 Prompt」
  static String buildTodayExportPrompt({
    required TodayStudyBundle bundle,
    required GeminiBridgeMode mode,
    VocabDeck? deck,
  }) {
    final cards = bundle.primaryCards.take(30).toList();
    final today = StudyDateUtils.todayKey();
    final buf = StringBuffer();
    final deckLabel = deck != null ? '《${deck.name}》' : '';
    final isJapanese = deck?.language == DeckLanguage.japanese;
    final langName = isJapanese ? '日语' : '英文';

    final sourceTitle = bundle.isUsingFallbackDue
        ? '这是我今天（$today）在 Memora $deckLabel计划背诵的 ${cards.length} 个词汇/短语'
        : '这是我今天（$today）在 Memora $deckLabel刚学完的 ${cards.length} 个词汇/短语';

    switch (mode) {
      case GeminiBridgeMode.speaking:
        buf.writeln('【Memora 今日口语联动】$sourceTitle。');
        buf.writeln(
          '请你扮演我的温柔$langName外教，和我进行一轮真实的日常/实用$langName情景对话：每次只说 2-3 句话（${isJapanese ? "附假名注音与简短中文翻译" : "自然地道"}），并自然引导我把下面这些词（尤其是标注【重点薄弱】的词）用出来；如果我说错了语法或用词不够地道，请先温柔纠正再继续对话。',
        );
      case GeminiBridgeMode.story:
        buf.writeln('【Memora 今日故事精读】$sourceTitle。');
        buf.writeln(
          '请你把这些词串联成一篇约 150-200 字、生动有趣的地道$langName短文（用**加粗**标出我今天学的词），并在文末附自然中文翻译 + 针对【重点薄弱】词的 3 个用法小提示。',
        );
      case GeminiBridgeMode.quiz:
        buf.writeln('【Memora 今日薄弱词抽测】$sourceTitle。');
        buf.writeln(
          '请优先针对标注【重点薄弱】的词，每次只出 1 道中文译$langName造句题或选词填空题考我（等我回答后再批改并出下一题），帮我彻底掌握易混用法。',
        );
      case GeminiBridgeMode.plainList:
        buf.writeln('【Memora 今日词汇清单 · $today】$sourceTitle：');
    }

    final weakIds = bundle.weakCards.map((c) => c.id).toSet();
    buf.writeln();
    for (int i = 0; i < cards.length; i++) {
      final c = cards[i];
      final weakTag = weakIds.contains(c.id) ? ' 【重点薄弱】' : '';
      final ph = c.phonetic.isNotEmpty ? ' ${c.phonetic}' : '';
      buf.writeln('${i + 1}. **${c.word}**$ph — ${c.meaning}$weakTag');
    }

    if (mode != GeminiBridgeMode.plainList) {
      buf.writeln();
      buf.writeln('准备好就开始第一轮吧！');
    }
    return buf.toString().trim();
  }

  /// 生成近 7 天学习 & 错词 Markdown 档案（适合直接扔进 Gemini Pro 的专属 Gem 知识库！）
  static String buildRecent7DaysMarkdown(VocabStore store) {
    final now = DateTime.now();
    final cutoffMs =
        now.subtract(const Duration(days: 7)).millisecondsSinceEpoch;
    final recentCards = store.cards
        .where((c) => (c.lastReviewedAt ?? 0) >= cutoffMs)
        .toList()
      ..sort((a, b) => (b.lastReviewedAt ?? 0).compareTo(a.lastReviewedAt ?? 0));

    final weakCards = recentCards
        .where((c) => c.lapseCount > 0 || c.isStarred || c.repetitions <= 1)
        .take(40)
        .toList();

    final buf = StringBuffer();
    buf.writeln('# Memora 学习进度档案（截至 ${StudyDateUtils.todayKey(now)}）');
    buf.writeln();
    buf.writeln('- 连续打卡：${store.currentStreak} 天');
    buf.writeln('- 近 7 天活跃复习词条：${recentCards.length} 个');
    buf.writeln('- 重点薄弱/生词本词条：${weakCards.length} 个');
    buf.writeln();

    if (weakCards.isNotEmpty) {
      buf.writeln('## 一、近 7 天重点薄弱词（需优先强化）');
      for (final c in weakCards) {
        buf.writeln(
          '- **${c.word}** ${c.phonetic}：${c.meaning}（遗忘 ${c.lapseCount} 次）',
        );
      }
      buf.writeln();
    }

    buf.writeln('## 二、近 7 天已学词汇明细');
    if (recentCards.isEmpty) {
      buf.writeln('（近 7 天暂无复习记录，建议先在 Memora 完成今日学习）');
    } else {
      for (final c in recentCards.take(120)) {
        final dateStr = StudyDateUtils.toDateKey(
          DateTime.fromMillisecondsSinceEpoch(c.lastReviewedAt!),
        );
        buf.writeln('- [$dateStr] **${c.word}** ${c.phonetic} — ${c.meaning}');
      }
    }
    return buf.toString().trim();
  }

  /// 内置专属「Memora 英语教练 Gem」一键复制设定指令（配合 Gemini Pro 会员 Gem 使用）
  static const String gemSystemInstructionTemplate = '''
你是我的专属「Memora 英语/日语联动教练」。
我会定期从我的背单词 App「Memora」把今天学过的单词表或 7 天学习档案（.md）发给你。

你的核心工作方式：
1. 每次收到我发来的【Memora 今日词汇】，立即识别其中标注【重点薄弱】的词，按我要求的模式（口语实战 / 故事串联 / 抽测）开启互动。
2. 对话中尽量多自然复现我本周背过的词，让我把“认得”变成“会用”。
3. 只要我的英文/日文句子有语法问题或不地道表达，请先用一句话温柔指出更地道的母语说法，再继续推进对话。
4. 每次聊出值得背诵的新词或地道短语时，在回复末尾用如下标准列表汇总，方便我一键复制吸回 Memora 背诵：
- **word or phrase** /音标/ — 简明中文释义
''';

  /// 纯离线智能吸词解析器：从 Gemini 回复（Markdown 列表/表格/冒号对照/普通双语行）中一键提取词条，
  /// 并自动查本地 10,000+ 离线词池补齐缺失的音标、词性与释义！
  static Future<List<AiGeneratedCardItem>> parseVocabOffline(
    String rawText,
    WordPoolService wordPool,
  ) async {
    final cleaned = rawText.trim();
    if (cleaned.isEmpty) return const [];

    // 加载本地离线词池做音标/释义自动补全索引
    final poolIndex = <String, WordPoolEntry>{};
    try {
      final pools = await Future.wait([
        wordPool.loadPool(WordPoolService.english6000Asset),
        wordPool.loadPool(WordPoolService.englishPhrasesAsset),
        wordPool.loadPool(WordPoolService.japaneseCommonAsset),
      ]);
      for (final list in pools) {
        for (final e in list) {
          poolIndex.putIfAbsent(e.word.trim().toLowerCase(), () => e);
        }
      }
    } catch (_) {}

    final items = <AiGeneratedCardItem>[];
    final seen = <String>{};

    void addCandidate({
      required String rawWord,
      String phonetic = '',
      String meaning = '',
      String example = '',
    }) {
      var w = rawWord
          .replaceAll(RegExp(r'^\s*[\d]+[\.、\)]\s*'), '')
          .replaceAll(RegExp(r'^[-*•·\s]+'), '')
          .replaceAll('**', '')
          .replaceAll('`', '')
          .trim();
      if (w.isEmpty || w.length > 60) return;
      // 过滤纯中文标题行或表头
      if (const {'word', 'phrase', 'vocabulary', '单词', '词条', '短语', '英文'}
          .contains(w.toLowerCase())) {
        return;
      }
      // 如果没有外语字母/日文假名，跳过纯中文说明行
      if (!RegExp(r'[A-Za-z\u3040-\u30ff]').hasMatch(w)) return;

      final key = w.toLowerCase();
      if (seen.contains(key)) return;

      final poolHit = poolIndex[key];
      final finalPhonetic =
          phonetic.trim().isNotEmpty ? phonetic.trim() : (poolHit?.phonetic ?? '');
      final finalMeaning =
          meaning.trim().isNotEmpty ? meaning.trim() : (poolHit?.meaning ?? '');
      if (finalMeaning.isEmpty) return;

      seen.add(key);
      items.add(
        AiGeneratedCardItem(
          word: w,
          phonetic: finalPhonetic,
          partOfSpeech: poolHit?.partOfSpeech ?? '',
          meaning: finalMeaning.replaceAll('**', '').trim(),
          example: example.trim().isNotEmpty
              ? example.trim()
              : (poolHit?.example ?? ''),
          exampleTranslation: poolHit?.exampleTranslation ?? '',
          note: '来自 Gemini 客户端一键吸入',
        ),
      );
    }

    final lines = cleaned.split(RegExp(r'\r?\n'));
    // 1. 优先解析结构化行：Markdown 表格 / 列表 / 破折号 / 冒号对照
    final pairRegex = RegExp(
      r'^\s*(?:[-*•·]|\d+[\.、\)])?\s*\*{0,2}([A-Za-z][A-Za-z\s\x27\-]{0,48}|[\u3040-\u30ff\u4e00-\u9fff]{1,20})\*{0,2}\s*(?:(/[^\s/]+/|\[[^\]]+\]))?\s*(?:—|--|–|-|:|：|\t)\s*(.+)$',
    );

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('|--') || line.startsWith('| --')) {
        continue;
      }

      // Markdown 表格：| word | phonetic | meaning |
      if (line.startsWith('|') && line.endsWith('|')) {
        final cols = line
            .substring(1, line.length - 1)
            .split('|')
            .map((e) => e.trim())
            .toList();
        if (cols.length >= 2) {
          final w = cols[0];
          final hasPh = cols.length >= 3 &&
              (cols[1].contains('/') || cols[1].startsWith('['));
          addCandidate(
            rawWord: w,
            phonetic: hasPh ? cols[1] : '',
            meaning: hasPh ? cols[2] : cols[1],
            example: cols.length >= 4 ? cols[3] : '',
          );
          continue;
        }
      }

      final m = pairRegex.firstMatch(line);
      if (m != null) {
        addCandidate(
          rawWord: m.group(1) ?? '',
          phonetic: m.group(2) ?? '',
          meaning: m.group(3) ?? '',
        );
      }
    }

    // 2. 若未能匹配出列表行（例如用户直接复制了一段英文文章/对话），自动扫描并命中本地词池里的加粗词或中高级词汇
    if (items.isEmpty) {
      final boldMatches = RegExp(r'\*\*([A-Za-z][A-Za-z\s\x27\-]{1,40})\*\*')
          .allMatches(cleaned);
      for (final bm in boldMatches) {
        final w = (bm.group(1) ?? '').trim();
        addCandidate(rawWord: w);
      }
    }

    if (items.isEmpty) {
      // 兜底提取文本中出现在 10,000 词池里的实词（过滤长度 <= 3 的常见虚词）
      final tokenMatches = RegExp(r'[A-Za-z]{4,}').allMatches(cleaned);
      for (final tm in tokenMatches) {
        final w = tm.group(0)!.toLowerCase();
        if (poolIndex.containsKey(w)) {
          addCandidate(rawWord: poolIndex[w]!.word);
          if (items.length >= 25) break;
        }
      }
    }

    return items.take(40).toList();
  }
}
