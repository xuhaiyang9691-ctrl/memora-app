import 'dart:async';

import 'package:flutter/material.dart';

import '../models/study_stats.dart';
import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../services/dictionary_search_service.dart';
import '../services/translation_service.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_word_insight_sheet.dart';
import '../widgets/app_refresh_wrapper.dart';
import '../widgets/syllable_breakdown_view.dart';

/// 全库中英日双向查词页面（接通 6000 英语 + 1000 词组 + 3000 日语 + 全部用户词库）
class DictionaryScreen extends StatefulWidget {
  const DictionaryScreen({super.key});

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final _searchCtrl = TextEditingController();
  DictionarySearchService? _searchService;
  TranslationService? _translationService;
  Timer? _debounce;

  String _scope = 'all';
  bool _isSearching = false;
  bool _isOnlineSearching = false;
  int _totalIndexCount = 10000;
  int _allScopeHintCount = 0;
  List<DictionaryEntry> _results = [];
  TranslationResult? _onlineFallback;
  final List<String> _history = [];

  static const _quickSamples = [
    '你好',
    'resilient',
    'come up with',
    '坚持',
    '谢谢',
    '習慣',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_searchService == null) {
      final store = AppScope.read(context);
      _searchService = DictionarySearchService(wordPool: store.wordPool);
      _translationService = TranslationService(wordPool: store.wordPool);
      _loadIndexCount();
    }
  }

  Future<void> _loadIndexCount() async {
    final store = AppScope.read(context);
    final count = await _searchService!.getTotalIndexCount(store);
    if (mounted) {
      setState(() => _totalIndexCount = count);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _results = [];
        _allScopeHintCount = 0;
        _onlineFallback = null;
        _isSearching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 160), () {
      _runSearch(value);
    });
  }

  Future<void> _runSearch(String raw, {bool recordHistory = false}) async {
    final q = raw.trim();
    if (q.isEmpty || _searchService == null) return;
    setState(() {
      _isSearching = true;
      _onlineFallback = null;
      _allScopeHintCount = 0;
    });

    final store = AppScope.read(context);
    final list = await _searchService!.search(q, store, scope: _scope, limit: 60);

    // 若在子分类（如「我的词库」）下未命中，自动检测「全部」词库是否有结果，方便用户一键切换
    int allHint = 0;
    if (list.isEmpty && _scope != 'all') {
      final allList = await _searchService!.search(
        q,
        store,
        scope: 'all',
        limit: 30,
      );
      allHint = allList.length;
    }
    if (!mounted) return;

    setState(() {
      _results = list;
      _allScopeHintCount = allHint;
      _isSearching = false;
      if (recordHistory) {
        _history.remove(q);
        _history.insert(0, q);
        if (_history.length > 12) _history.removeLast();
      }
    });
  }

  /// 在线联网查词兜底（当本地 10,000+ 离线词库也未收录时使用）
  Future<void> _runOnlineFallback() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty || _translationService == null) return;
    setState(() => _isOnlineSearching = true);
    try {
      final res = await _translationService!.translate(
        text: q,
        from: TranslateLang.auto,
        to: TranslateLang.auto,
        mode: TranslateEngineMode.auto,
      );
      if (mounted) {
        setState(() {
          _onlineFallback = res;
          _isOnlineSearching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isOnlineSearching = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('在线查词失败：$e')),
        );
      }
    }
  }

  void _fillAndSearch(String keyword) {
    _searchCtrl.text = keyword;
    _searchCtrl.selection = TextSelection.collapsed(offset: keyword.length);
    _runSearch(keyword, recordHistory: true);
  }

  Future<void> _addEntryToDeck(DictionaryEntry entry, {bool star = false}) async {
    final store = AppScope.read(context);
    if (entry.isInUserDeck) {
      if (star) {
        final existing = store.cards.firstWhere(
          (c) => c.id == entry.existingCardId,
        );
        if (!existing.isStarred) {
          await store.toggleStar(existing.id);
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              star ? '已将“${entry.word}”收藏到生词本' : '“${entry.word}”已在你的词库中',
            ),
          ),
        );
      }
      return;
    }

    // 选择目标词库（若只有一个词库直接加入，否则弹出快速选择）
    String? targetDeckId;
    if (store.decks.isEmpty) {
      final created = await store.addDeck(
        name: '查词收藏本',
        description: '从查词页面加入的单词与词组',
        language: entry.language,
        category: DeckCategory.custom,
        colorValue: 0xFF4F46E5,
      );
      targetDeckId = created.id;
    } else if (store.decks.length == 1) {
      targetDeckId = store.decks.first.id;
    } else {
      targetDeckId = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              Text(
                '将“${entry.word}”添加到哪个词库？',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              ...store.decks.map(
                (d) => ListTile(
                  leading: CircleAvatar(
                    backgroundColor: Color(d.colorValue).withAlpha(32),
                    child: Icon(
                      AppTheme.deckIcon(d.iconKey),
                      color: Color(d.colorValue),
                      size: 20,
                    ),
                  ),
                  title: Text(d.name),
                  subtitle: Text(d.language.label),
                  onTap: () => Navigator.of(ctx).pop(d.id),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (targetDeckId == null || !mounted) return;
    final added = await store.addCard(
      deckId: targetDeckId,
      word: entry.word,
      phonetic: entry.phonetic,
      partOfSpeech: entry.partOfSpeech,
      meaning: entry.meaning,
      example: entry.example,
      exampleTranslation: entry.exampleTranslation,
      note: entry.note,
      tags: entry.tags,
    );
    if (star) {
      await store.toggleStar(added.id);
    }
    if (mounted) {
      final deckName = store.deckById(targetDeckId)?.name ?? '词库';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            star
                ? '已加入《$deckName》并收藏到生词本'
                : '已将“${entry.word}”加入《$deckName》',
          ),
        ),
      );
      await _runSearch(_searchCtrl.text);
    }
  }

  void _openEntryDetail(DictionaryEntry entry) {
    final q = _searchCtrl.text.trim();
    if (q.isNotEmpty) {
      setState(() {
        _history.remove(q);
        _history.insert(0, q);
        if (_history.length > 12) _history.removeLast();
      });
    }

    final store = AppScope.read(context);
    final previewCard = entry.toPreviewCard();
    final isEn = entry.language == DeckLanguage.english;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return DraggableScrollableSheet(
          initialChildSize: 0.78,
          minChildSize: 0.5,
          maxChildSize: 0.94,
          expand: false,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            children: [
              // 顶部完整词条 + 来源标签
              Center(
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        entry.sourceLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    GestureDetector(
                      onTap: () => store.speakText(
                        entry.word,
                        locale: entry.language.defaultTtsLocale,
                      ),
                      child: Text(
                        entry.word,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(ctx).brightness == Brightness.dark
                              ? const Color(0xFFF87171)
                              : const Color(0xFFEF4444),
                        ),
                      ),
                    ),
                    if (entry.partOfSpeech.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          entry.partOfSpeech,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: cs.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    // 复用 V2.1 彩色音节积木与逐音标真人点读
                    SyllableBreakdownView(
                      card: previewCard,
                      isEnglish: isEn,
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      children: isEn
                          ? [
                              FilledButton.tonalIcon(
                                onPressed: () => store.speakText(
                                  entry.word,
                                  locale: EnglishAccent.us.locale,
                                ),
                                icon: const Icon(
                                  Icons.volume_up_rounded,
                                  size: 18,
                                ),
                                label: const Text('美音'),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: () => store.speakText(
                                  entry.word,
                                  locale: EnglishAccent.uk.locale,
                                ),
                                icon: const Icon(
                                  Icons.volume_up_rounded,
                                  size: 18,
                                ),
                                label: const Text('英音'),
                              ),
                            ]
                          : [
                              FilledButton.tonalIcon(
                                onPressed: () => store.speakText(
                                  entry.word,
                                  locale: entry.language.defaultTtsLocale,
                                ),
                                icon: const Icon(
                                  Icons.volume_up_rounded,
                                  size: 18,
                                ),
                                label: const Text('朗读发音'),
                              ),
                            ],
                    ),
                  ],
                ),
              ),

              const Divider(height: 28),

              Text(
                '中文释义',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: cs.primary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                entry.meaning,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  height: 1.45,
                ),
              ),

              if (entry.example.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withAlpha(110),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '例句与用法',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.record_voice_over_rounded,
                              size: 18,
                            ),
                            onPressed: () => store.speakText(
                              entry.example,
                              locale: entry.language.defaultTtsLocale,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        entry.example,
                        style: const TextStyle(fontSize: 14, height: 1.5),
                      ),
                      if (entry.exampleTranslation.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          entry.exampleTranslation,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              if (entry.note.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  '助记：${entry.note}',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ],

              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    showAiWordInsightSheet(
                      ctx,
                      word: entry.word,
                      meaning: entry.meaning,
                      language: entry.language,
                      existingCardId: entry.existingCardId,
                    );
                  },
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: const Text('✨ 问 Gemini 深度助记、例句与近义辨析'),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _addEntryToDeck(entry, star: true);
                      },
                      icon: const Icon(Icons.star_border_rounded),
                      label: const Text('收藏生词本'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _addEntryToDeck(entry);
                      },
                      icon: Icon(
                        entry.isInUserDeck
                            ? Icons.check_rounded
                            : Icons.add_rounded,
                      ),
                      label: Text(entry.isInUserDeck ? '已在词库中' : '加入词库背诵'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final hasQuery = _searchCtrl.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('全库查词'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '已接通 $_totalIndexCount+ 词条',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: cs.onPrimaryContainer,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  onChanged: _onQueryChanged,
                  onSubmitted: (v) => _runSearch(v, recordHistory: true),
                  decoration: InputDecoration(
                    hintText: '输入英文、中文释义、短语或日语假名查询...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: hasQuery
                        ? IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              _onQueryChanged('');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _scopeChip('all', '全部'),
                      _scopeChip('english', '英语单词'),
                      _scopeChip('phrases', '常见词组'),
                      _scopeChip('japanese', '日语词汇'),
                      _scopeChip('mine', '我的词库'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => triggerAppPullRefresh(
                context,
                onAfterRefresh: () async {
                  if (_searchService != null) {
                    final total = await _searchService!.getTotalIndexCount(
                      AppScope.read(context),
                    );
                    if (mounted) {
                      setState(() => _totalIndexCount = total);
                    }
                  }
                  if (_searchCtrl.text.trim().isNotEmpty) {
                    await _runSearch(_searchCtrl.text);
                  }
                },
              ),
              child: _isSearching
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 160),
                        Center(child: CircularProgressIndicator()),
                      ],
                    )
                  : !hasQuery
                      ? _buildIdleView(cs)
                      : _results.isEmpty
                          ? SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(24),
                              child: SizedBox(
                                width: double.infinity,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const SizedBox(height: 40),
                                    Icon(
                                      Icons.search_off_rounded,
                                      size: 52,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  const SizedBox(height: 10),
                                  Text(
                                    '当前范围未找到与“${_searchCtrl.text.trim()}”匹配的词条',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  if (_scope != 'all' && _allScopeHintCount > 0) ...[
                                    FilledButton.icon(
                                      onPressed: () {
                                        setState(() => _scope = 'all');
                                        _runSearch(_searchCtrl.text);
                                      },
                                      icon: const Icon(
                                        Icons.travel_explore_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        '在「全部」词库中找到 $_allScopeHintCount 条结果，点此查看',
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                  ],
                                  if (_onlineFallback != null) ...[
                                    ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 480),
                                      child: Card(
                                        color: cs.primaryContainer
                                            .withAlpha(110),
                                        child: Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Icon(
                                                    Icons.public_rounded,
                                                    size: 16,
                                                    color: cs.primary,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    _onlineFallback!.engineUsed,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: cs.primary,
                                                    ),
                                                  ),
                                                  const Spacer(),
                                                  IconButton(
                                                    tooltip: '朗读译文',
                                                    icon: const Icon(
                                                      Icons.volume_up_rounded,
                                                      size: 20,
                                                    ),
                                                    onPressed: () =>
                                                        store.speakText(
                                                      _onlineFallback!
                                                          .translatedText,
                                                      locale: _onlineFallback!
                                                          .targetLang.ttsLocale,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              SelectableText(
                                                _onlineFallback!.translatedText,
                                                style: const TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              const SizedBox(height: 10),
                                              FilledButton.tonalIcon(
                                                onPressed: () {
                                                  final isZh =
                                                      _onlineFallback!
                                                              .sourceLang ==
                                                          TranslateLang.zh;
                                                  final entry = DictionaryEntry(
                                                    word: isZh
                                                        ? _onlineFallback!
                                                            .translatedText
                                                        : _onlineFallback!
                                                            .sourceText,
                                                    meaning: isZh
                                                        ? _onlineFallback!
                                                            .sourceText
                                                        : _onlineFallback!
                                                            .translatedText,
                                                    language:
                                                        DeckLanguage.english,
                                                    sourceLabel: '在线词典收录',
                                                  );
                                                  _addEntryToDeck(entry);
                                                },
                                                icon: const Icon(
                                                  Icons.bookmark_add_rounded,
                                                  size: 18,
                                                ),
                                                label: const Text('加入我的词库'),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ] else ...[
                                    OutlinedButton.icon(
                                      onPressed: _isOnlineSearching
                                          ? null
                                          : _runOnlineFallback,
                                      icon: _isOnlineSearching
                                          ? const SizedBox(
                                              width: 15,
                                              height: 15,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.public_rounded,
                                              size: 18,
                                            ),
                                      label: Text(
                                        _isOnlineSearching
                                            ? '正在联网查词...'
                                            : '联网查词 / 翻译 “${_searchCtrl.text.trim()}”',
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          )
                          : ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              itemCount: _results.length,
                            itemBuilder: (_, idx) {
                              final entry = _results[idx];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  onTap: () => _openEntryDetail(entry),
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    14,
                                    8,
                                    8,
                                    8,
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          entry.word,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      if (entry.phonetic.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            entry.phonetic,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const SizedBox(height: 4),
                                      Text(
                                        entry.partOfSpeech.isNotEmpty
                                            ? '${entry.partOfSpeech} ${entry.meaning}'
                                            : entry.meaning,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: (entry.isInUserDeck
                                                      ? AppTheme.successColor
                                                      : cs.primary)
                                                  .withAlpha(22),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              entry.sourceLabel,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: entry.isInUserDeck
                                                    ? AppTheme.successColor
                                                    : cs.primary,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: '朗读发音',
                                        icon: const Icon(
                                          Icons.volume_up_rounded,
                                        ),
                                        onPressed: () => store.speakText(
                                          entry.word,
                                          locale:
                                              entry.language.defaultTtsLocale,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: entry.isInUserDeck
                                            ? '已在词库中'
                                            : '加入词库',
                                        icon: Icon(
                                          entry.isInUserDeck
                                              ? Icons.check_circle_rounded
                                              : Icons.add_circle_outline_rounded,
                                          color: entry.isInUserDeck
                                              ? AppTheme.successColor
                                              : cs.primary,
                                        ),
                                        onPressed: () =>
                                            _addEntryToDeck(entry),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
            ),
          ),
        ],
      ),
    );
  }

  /// 使用自适应圆角胶囊按钮，避免 Flutter Web 下 ChoiceChip 中文字宽计算异常导致截断
  Widget _scopeChip(String key, String label) {
    final cs = Theme.of(context).colorScheme;
    final selected = _scope == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () {
            setState(() => _scope = key);
            if (_searchCtrl.text.trim().isNotEmpty) {
              _runSearch(_searchCtrl.text);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? cs.primary : cs.outlineVariant,
                width: selected ? 1.3 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(Icons.check_rounded, size: 15, color: cs.primary),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? cs.onPrimaryContainer : cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _quickPill({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: cs.primary),
              const SizedBox(width: 6),
              Text(
                label,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIdleView(ColorScheme cs) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        if (_history.isNotEmpty) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '最近查询',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: cs.onSurfaceVariant,
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _history.clear()),
                child: const Text('清空'),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _history
                .map(
                  (h) => _quickPill(
                    icon: Icons.history_rounded,
                    label: h,
                    onTap: () => _fillAndSearch(h),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 20),
        ],
        Text(
          '试试中英日一键速查',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: cs.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _quickSamples
              .map(
                (word) => _quickPill(
                  icon: Icons.auto_awesome_rounded,
                  label: word,
                  onTap: () => _fillAndSearch(word),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 22),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.tips_and_updates_rounded,
                        size: 18, color: AppTheme.warningColor),
                    SizedBox(width: 6),
                    Text(
                      '全库查词特性',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '• 支持英文单词、英语词组、中文意思与日语假名/汉字全离线秒查。\n'
                  '• 已自动打通 6,000 英语核心词、1,000 常见英语词组、3,000 日语词与你自建的所有词库。\n'
                  '• 点击任意词条即可查看彩色音节拆分、点读每个国际音标并一键加入词库背诵！',
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
