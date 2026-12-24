import 'dart:math';

import 'package:flutter/material.dart';

import '../models/study_stats.dart';
import '../models/vocab_card.dart';
import '../services/sm2_service.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_word_insight_sheet.dart';
import '../widgets/gemini_bridge_sheet.dart';
import '../widgets/syllable_breakdown_view.dart';

/// 3D 翻转卡片学习页面（集成 SM-2 智能调度、双口音发音、例句朗读与忘词重排）
class FlashcardStudyScreen extends StatefulWidget {
  final String? deckId;
  final bool notebookOnly;
  final bool activeMistakeOnly;
  final bool weeklyMistakeOnly;
  final String title;

  const FlashcardStudyScreen({
    super.key,
    this.deckId,
    this.notebookOnly = false,
    this.activeMistakeOnly = false,
    this.weeklyMistakeOnly = false,
    required this.title,
  });

  @override
  State<FlashcardStudyScreen> createState() => _FlashcardStudyScreenState();
}

class _FlashcardStudyScreenState extends State<FlashcardStudyScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flipController;
  late final Animation<double> _flipAnim;

  List<VocabCard> _queue = [];
  int _initialCount = 0;
  int _completedCount = 0;
  int _rememberedCount = 0;
  int _againCount = 0;
  final List<VocabCard> _sessionCards = [];
  final List<VocabCard> _sessionWeakCards = [];
  final List<({VocabCard previousCard, ReviewQuality quality, bool wasNew})>
      _undoStack = [];

  bool _isFront = true;
  bool _showHint = false;
  bool _showPhonics = true;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _flipAnim = Tween<double>(begin: 0, end: pi).animate(
      CurvedAnimation(parent: _flipController, curve: Curves.easeInOutCubic),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _showPhonics = AppScope.read(context).settings.showPhonicsBreakdown;
      _loadSession();
    }
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  void _loadSession() {
    final store = AppScope.read(context);
    final deck = widget.deckId != null ? store.deckById(widget.deckId!) : null;
    // 对每日自动更新词库，严格遵循该词库的 dailyBatchSize（例如用户调成 10 词，点进去就正好学 10 词）
    final int sessionLimit;
    if (deck != null && deck.hasWordPool && deck.dailyAutoUpdate) {
      sessionLimit = deck.dailyBatchSize.clamp(1, 500);
    } else {
      sessionLimit = store.settings.dailyGoal.clamp(1, 500);
    }
    final queue = store.buildStudyQueue(
      deckId: widget.deckId,
      notebookOnly: widget.notebookOnly,
      activeMistakeOnly: widget.activeMistakeOnly,
      weeklyMistakeOnly: widget.weeklyMistakeOnly,
      includeNonDueFallback: true,
      limit: widget.weeklyMistakeOnly || widget.activeMistakeOnly
          ? 200
          : sessionLimit,
    );
    setState(() {
      _queue = List<VocabCard>.from(queue);
      _initialCount = queue.length;
      _completedCount = 0;
      _rememberedCount = 0;
      _againCount = 0;
      _sessionCards
        ..clear()
        ..addAll(queue);
      _sessionWeakCards.clear();
      _undoStack.clear();
      _isFront = true;
      _showHint = false;
    });
    _flipController.reset();

    if (_queue.isNotEmpty && store.settings.autoPlayAudio) {
      Future.delayed(const Duration(milliseconds: 220), () {
        if (mounted && _queue.isNotEmpty) {
          AppScope.read(context).speakCardWord(_queue.first);
        }
      });
    }
  }

  void _toggleFlip() {
    if (_flipController.isAnimating) return;
    if (_isFront) {
      _flipController.forward();
      setState(() => _isFront = false);
    } else {
      _flipController.reverse();
      setState(() => _isFront = true);
    }
  }

  Future<void> _rateCurrent(ReviewQuality quality) async {
    if (_queue.isEmpty) return;
    final store = AppScope.read(context);
    await store.ipaAudio.stop();
    final current = store.cards.firstWhere(
      (c) => c.id == _queue.first.id,
      orElse: () => _queue.first,
    );
    final wasNew = current.lastReviewedAt == null;

    final updated = await store.submitSm2Review(current.id, quality);
    if (!mounted) return;

    setState(() {
      _undoStack.add((
        previousCard: current,
        quality: quality,
        wasNew: wasNew,
      ));
      _queue.removeAt(0);
      final latestCard = updated ?? current;
      if (quality == ReviewQuality.again || quality == ReviewQuality.hard) {
        if (!_sessionWeakCards.any((c) => c.id == latestCard.id)) {
          _sessionWeakCards.add(latestCard);
        }
      }
      if (quality == ReviewQuality.again) {
        _againCount += 1;
        // 忘记的卡片在本轮队列靠后位置重新出现一次，强化记忆
        final insertIdx = min(3, _queue.length);
        _queue.insert(insertIdx, latestCard);
      } else {
        _completedCount += 1;
        _rememberedCount += 1;
      }
      _isFront = true;
      _showHint = false;
    });
    _flipController.reset();

    if (_queue.isNotEmpty && store.settings.autoPlayAudio) {
      Future.delayed(const Duration(milliseconds: 240), () {
        if (mounted && _queue.isNotEmpty) {
          AppScope.read(context).speakCardWord(_queue.first);
        }
      });
    }
  }

  /// 一键撤回刚刚手滑误触的上一张卡片，原样恢复为未学/评分前状态并退回队列首位
  Future<void> _undoLastRating() async {
    if (_undoStack.isEmpty) return;
    final store = AppScope.read(context);
    await store.stopSpeaking();
    final entry = _undoStack.removeLast();

    await store.undoSm2Review(
      previousCard: entry.previousCard,
      wasNew: entry.wasNew,
      wasCorrect: entry.quality != ReviewQuality.again,
    );
    if (!mounted) return;

    setState(() {
      if (entry.quality == ReviewQuality.again) {
        _againCount = max(0, _againCount - 1);
        final reQueuedIdx =
            _queue.indexWhere((c) => c.id == entry.previousCard.id);
        if (reQueuedIdx != -1) {
          _queue.removeAt(reQueuedIdx);
        }
      } else {
        _completedCount = max(0, _completedCount - 1);
        _rememberedCount = max(0, _rememberedCount - 1);
      }
      _queue.insert(0, entry.previousCard);
      _isFront = true;
      _showHint = false;
    });
    _flipController.reset();

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已撤回“${entry.previousCard.word}”，恢复为之前状态'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  String _maskedExample(VocabCard card) {
    if (card.example.isEmpty) return '';
    final escaped = RegExp.escape(card.word);
    return card.example.replaceAll(
      RegExp(escaped, caseSensitive: false),
      '_____',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;

    if (_initialCount == 0) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.inbox_outlined, size: 54, color: cs.onSurfaceVariant),
                const SizedBox(height: 12),
                const Text(
                  '暂无可学习的单词卡片',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  '请先往词库添加卡片，或前往首页选择其他词库开始学习。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_queue.isEmpty) {
      final totalOps = _rememberedCount + _againCount;
      final accuracy = totalOps == 0 ? 100 : (_rememberedCount * 100 / totalOps).round();
      return Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            if (_undoStack.isNotEmpty)
              TextButton.icon(
                onPressed: _undoLastRating,
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: const Text('撤回上一词'),
              ),
          ],
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.emoji_events_rounded,
                      size: 64,
                      color: AppTheme.warningColor,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      '本轮学习完成！',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '已完成 $_completedCount 张卡片 · 一次记住率 $accuracy%',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        onPressed: () => quickExportTodayToGemini(
                          context,
                          sessionCards: _sessionCards.isEmpty
                              ? null
                              : List<VocabCard>.from(_sessionCards),
                          sessionWeakCards: List<VocabCard>.from(
                            _sessionWeakCards,
                          ),
                        ),
                        icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                        label: const Text(
                          '🚀 一键把本轮词汇发给 Gemini 实战练一练',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('返回'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: _loadSession,
                            child: const Text('再来一轮'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // 读取最新卡片状态（如星标切换）
    final current = store.cards.firstWhere(
      (c) => c.id == _queue.first.id,
      orElse: () => _queue.first,
    );
    final isEn = store.isEnglishCard(current);
    final progress =
        _initialCount == 0 ? 0.0 : (_completedCount / _initialCount).clamp(0.0, 1.0);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (_undoStack.isNotEmpty)
            TextButton.icon(
              onPressed: _undoLastRating,
              icon: const Icon(Icons.undo_rounded, size: 18),
              label: const Text('撤回'),
            ),
          IconButton(
            tooltip: current.isStarred ? '取消星标' : '收藏到生词本',
            icon: Icon(
              current.isStarred ? Icons.star_rounded : Icons.star_border_rounded,
              color: current.isStarred ? AppTheme.warningColor : null,
            ),
            onPressed: () => store.toggleStar(current.id),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            children: [
              // 顶部进度条
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                        backgroundColor: cs.surfaceContainerHighest,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '$_completedCount / $_initialCount',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 3D 立体翻转主卡片
              Expanded(
                child: GestureDetector(
                  onTap: _toggleFlip,
                  child: AnimatedBuilder(
                    animation: _flipAnim,
                    builder: (context, child) {
                      final angle = _flipAnim.value;
                      final showingFront = angle < (pi / 2);
                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0012)
                          ..rotateY(angle),
                        child: showingFront
                            ? _buildFrontCard(context, current, isEn)
                            : Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()..rotateY(pi),
                                child: _buildBackCard(context, current, isEn),
                              ),
                      );
                    },
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 底部操作区：正面为“查看答案”，背面为 SM-2 四档评分
              if (_isFront)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _toggleFlip,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.flip_rounded),
                    label: const Text(
                      '点击翻转查看释义',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    _Sm2ActionButton(
                      quality: ReviewQuality.again,
                      intervalText: Sm2Service.previewNextIntervalLabel(
                        current,
                        ReviewQuality.again,
                      ),
                      color: AppTheme.dangerColor,
                      onTap: () => _rateCurrent(ReviewQuality.again),
                    ),
                    const SizedBox(width: 8),
                    _Sm2ActionButton(
                      quality: ReviewQuality.hard,
                      intervalText: Sm2Service.previewNextIntervalLabel(
                        current,
                        ReviewQuality.hard,
                      ),
                      color: AppTheme.warningColor,
                      onTap: () => _rateCurrent(ReviewQuality.hard),
                    ),
                    const SizedBox(width: 8),
                    _Sm2ActionButton(
                      quality: ReviewQuality.good,
                      intervalText: Sm2Service.previewNextIntervalLabel(
                        current,
                        ReviewQuality.good,
                      ),
                      color: AppTheme.successColor,
                      onTap: () => _rateCurrent(ReviewQuality.good),
                    ),
                    const SizedBox(width: 8),
                    _Sm2ActionButton(
                      quality: ReviewQuality.easy,
                      intervalText: Sm2Service.previewNextIntervalLabel(
                        current,
                        ReviewQuality.easy,
                      ),
                      color: AppTheme.infoColor,
                      onTap: () => _rateCurrent(ReviewQuality.easy),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFrontCard(BuildContext context, VocabCard card, bool isEn) {
    final store = AppScope.read(context);
    final cs = Theme.of(context).colorScheme;
    final deck = store.deckById(card.deckId);

    return Card(
      elevation: 2,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    deck?.name ?? '词卡',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
                Text(
                  card.status.label,
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // 拆分模式 / 原词模式一键切换胶囊
            Align(
              alignment: Alignment.centerRight,
              child: FilterChip(
                label: Text(
                  _showPhonics ? '音节拆分 ON' : '显示原词',
                  style: const TextStyle(fontSize: 11),
                ),
                selected: _showPhonics,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: Icon(
                  _showPhonics
                      ? Icons.view_week_rounded
                      : Icons.text_fields_rounded,
                  size: 14,
                ),
                onSelected: (v) {
                  store.ipaAudio.stop();
                  setState(() => _showPhonics = v);
                },
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_showPhonics) ...[
                        GestureDetector(
                          onTap: () => store.speakCardWord(card),
                          child: Text(
                            card.word,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? const Color(0xFFF87171)
                                  : const Color(0xFFEF4444),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (card.partOfSpeech.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: cs.secondaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            card.partOfSpeech,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: cs.onSecondaryContainer,
                            ),
                          ),
                        ),
                      if (_showPhonics) ...[
                        SyllableBreakdownView(
                          card: card,
                          isEnglish: isEn,
                        ),
                        if (!isEn && card.phonetic.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            card.phonetic,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ] else ...[
                        Text(
                          card.word,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        if (card.phonetic.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            card.phonetic,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 16,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                      const SizedBox(height: 18),

                      // 语音发音按钮区（英语支持美/英双口音切换）
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: isEn
                            ? [
                                FilledButton.tonalIcon(
                                  onPressed: () => store.speakCardWord(
                                    card,
                                    accentOverride: EnglishAccent.us,
                                  ),
                                  icon: const Icon(
                                    Icons.volume_up_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('美音'),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: () => store.speakCardWord(
                                    card,
                                    accentOverride: EnglishAccent.uk,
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
                                  onPressed: () => store.speakCardWord(card),
                                  icon: const Icon(
                                    Icons.volume_up_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('朗读发音'),
                                ),
                              ],
                      ),

                      if (card.example.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        if (!_showHint)
                          TextButton.icon(
                            onPressed: () => setState(() => _showHint = true),
                            icon: const Icon(
                              Icons.lightbulb_outline_rounded,
                              size: 18,
                            ),
                            label: const Text('查看语境提示'),
                          )
                        else
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withAlpha(110),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              _maskedExample(card),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                color: cs.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '轻触卡片任意位置翻面',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackCard(BuildContext context, VocabCard card, bool isEn) {
    final store = AppScope.read(context);
    final cs = Theme.of(context).colorScheme;

    return Card(
      elevation: 2,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.word,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (card.phonetic.isNotEmpty)
                        Text(
                          card.phonetic,
                          style: TextStyle(
                            fontSize: 14,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: '朗读单词',
                  onPressed: () => store.speakCardWord(card),
                  icon: const Icon(Icons.volume_up_rounded),
                ),
              ],
            ),
            const Divider(height: 26),

            // 核心释义
            Text(
              '核心释义',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              card.partOfSpeech.isNotEmpty
                  ? '${card.partOfSpeech}  ${card.meaning}'
                  : card.meaning,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),

            // 例句区
            if (card.example.isNotEmpty) ...[
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withAlpha(110),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '地道例句',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: cs.primary,
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: () => store.speakCardExample(card),
                          icon: const Icon(
                            Icons.record_voice_over_rounded,
                            size: 16,
                          ),
                          label: Text(isEn ? '朗读例句' : '例句发音'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      card.example,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (card.exampleTranslation.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        card.exampleTranslation,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // 助记笔记
            if (card.note.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withAlpha(24),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.tips_and_updates_rounded,
                      color: AppTheme.warningColor,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        card.note,
                        style: const TextStyle(fontSize: 13, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (card.tags.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: card.tags
                    .map(
                      (t) => Chip(
                        label: Text('#$t', style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    )
                    .toList(),
              ),
            ],

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  final deck = store.deckById(card.deckId);
                  showAiWordInsightSheet(
                    context,
                    word: card.word,
                    meaning: card.meaning,
                    language: deck?.language ?? DeckLanguage.english,
                    existingCardId: card.id,
                  );
                },
                icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                label: const Text('✨ 问 Gemini 联想助记 & 辨析'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Sm2ActionButton extends StatelessWidget {
  final ReviewQuality quality;
  final String intervalText;
  final Color color;
  final VoidCallback onTap;

  const _Sm2ActionButton({
    required this.quality,
    required this.intervalText,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: color.withAlpha(28),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  quality.label,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  intervalText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color.withAlpha(210),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
