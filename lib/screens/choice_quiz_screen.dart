import 'dart:math';

import 'package:flutter/material.dart';

import '../models/vocab_card.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 四选一快测页面（支持“看词选义”与“听音选义”双模式）
class ChoiceQuizScreen extends StatefulWidget {
  final String? deckId;
  final bool notebookOnly;
  final String title;

  const ChoiceQuizScreen({
    super.key,
    this.deckId,
    this.notebookOnly = false,
    required this.title,
  });

  @override
  State<ChoiceQuizScreen> createState() => _ChoiceQuizScreenState();
}

class _ChoiceQuizScreenState extends State<ChoiceQuizScreen> {
  final Random _random = Random();

  List<VocabCard> _questions = [];
  List<VocabCard> _options = [];
  int _index = 0;
  int _correctCount = 0;
  String? _selectedId;
  bool _audioOnlyMode = false;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _startQuiz();
    }
  }

  void _startQuiz() {
    final store = AppScope.read(context);
    final limit = store.settings.dailyGoal.clamp(5, 50);
    // V5.0 严格与每日计划联动：只从「已学过」的单词中抽题，绝不考未学过的生词
    final items = store.buildQuizCards(
      deckId: widget.deckId,
      notebookOnly: widget.notebookOnly,
      learnedOnly: true,
      limit: limit,
    );
    setState(() {
      _questions = items;
      _index = 0;
      _correctCount = 0;
      _selectedId = null;
    });
    if (_questions.isNotEmpty) {
      _prepareOptions();
    }
  }

  void _prepareOptions() {
    final store = AppScope.read(context);
    final current = _questions[_index];
    final distractors = store.pickDistractors(current, count: 3);
    final list = <VocabCard>[current, ...distractors]..shuffle(_random);
    setState(() {
      _options = list;
      _selectedId = null;
    });
    if (_audioOnlyMode || store.settings.autoPlayAudio) {
      Future.delayed(const Duration(milliseconds: 220), () {
        if (mounted && _index < _questions.length) {
          AppScope.read(context).speakCardWord(_questions[_index]);
        }
      });
    }
  }

  Future<void> _selectOption(VocabCard chosen) async {
    if (_selectedId != null) return;
    final current = _questions[_index];
    final isCorrect = chosen.id == current.id;

    setState(() {
      _selectedId = chosen.id;
      if (isCorrect) _correctCount += 1;
    });

    await AppScope.read(context).recordQuizOutcome(current.id, isCorrect);
  }

  void _nextQuestion() {
    if (_index + 1 >= _questions.length) {
      setState(() => _index = _questions.length);
      return;
    }
    setState(() => _index += 1);
    _prepareOptions();
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.read(context);
    final cs = Theme.of(context).colorScheme;

    if (_questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.school_outlined,
                  size: 56,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(height: 14),
                const Text(
                  '暂无已学过的单词可抽考',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  '选词快测已与每日更新计划严格联动，只抽考你已经背过的词，绝不出现生词。\n请先返回「学习」页完成一组翻卡学习再来挑战吧！',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: cs.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('返回学习页背单词'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_index >= _questions.length) {
      final accuracy = (_correctCount * 100 / _questions.length).round();
      return Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      accuracy >= 80
                          ? Icons.verified_rounded
                          : Icons.school_rounded,
                      size: 62,
                      color: accuracy >= 80
                          ? AppTheme.successColor
                          : AppTheme.warningColor,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '选词测验完成！',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '答对 $_correctCount / ${_questions.length} 题（正确率 $accuracy%）',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '答错的单词已自动收入生词本，便于后续集中巩固。',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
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
                            onPressed: _startQuiz,
                            child: const Text('再测一轮'),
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

    final current = _questions[_index];
    final answered = _selectedId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilterChip(
              label: Text(_audioOnlyMode ? '听音模式' : '看词模式'),
              selected: _audioOnlyMode,
              avatar: Icon(
                _audioOnlyMode ? Icons.hearing_rounded : Icons.visibility_rounded,
                size: 16,
              ),
              onSelected: (v) {
                setState(() => _audioOnlyMode = v);
                if (v) store.speakCardWord(current);
              },
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
          children: [
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (_index + 1) / _questions.length,
                      minHeight: 7,
                      backgroundColor: cs.surfaceContainerHighest,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${_index + 1} / ${_questions.length}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // 题干卡片
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 28,
                ),
                child: Column(
                  children: [
                    if (!_audioOnlyMode || answered) ...[
                      Text(
                        current.word,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (current.phonetic.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          current.phonetic,
                          style: TextStyle(
                            fontSize: 15,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ] else ...[
                      const Icon(
                        Icons.graphic_eq_rounded,
                        size: 52,
                        color: AppTheme.seedColor,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        '听语音选择正确释义',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton.tonalIcon(
                      onPressed: () => store.speakCardWord(current),
                      icon: const Icon(Icons.volume_up_rounded),
                      label: const Text('播放单词发音'),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 四个选项按钮
            ..._options.map((option) {
              final isTarget = option.id == current.id;
              final isSelected = option.id == _selectedId;

              Color? bgColor;
              Color? borderColor;
              IconData? trailingIcon;

              if (answered) {
                if (isTarget) {
                  bgColor = AppTheme.successColor.withAlpha(30);
                  borderColor = AppTheme.successColor;
                  trailingIcon = Icons.check_circle_rounded;
                } else if (isSelected) {
                  bgColor = AppTheme.dangerColor.withAlpha(30);
                  borderColor = AppTheme.dangerColor;
                  trailingIcon = Icons.cancel_rounded;
                }
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: bgColor ?? Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: answered ? null : () => _selectOption(option),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 16,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: borderColor ?? cs.outlineVariant.withAlpha(110),
                          width: borderColor != null ? 1.8 : 1.0,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              option.partOfSpeech.isNotEmpty
                                  ? '${option.partOfSpeech}  ${option.meaning}'
                                  : option.meaning,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (trailingIcon != null)
                            Icon(trailingIcon, color: borderColor),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),

            // 答题后例句解析与下一题按钮
            if (answered) ...[
              if (current.example.isNotEmpty)
                Card(
                  color: cs.surfaceContainerHighest.withAlpha(100),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '例句巩固',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: cs.primary,
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.volume_up_rounded, size: 18),
                              onPressed: () => store.speakCardExample(current),
                            ),
                          ],
                        ),
                        Text(current.example),
                        if (current.exampleTranslation.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              current.exampleTranslation,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _nextQuestion,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                  child: Text(
                    _index + 1 >= _questions.length ? '查看测验结果' : '下一题',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
