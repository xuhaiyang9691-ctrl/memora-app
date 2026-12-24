import 'dart:math';

import 'package:flutter/material.dart';

import '../models/phonics_segment.dart';
import '../models/vocab_card.dart';
import '../services/ipa_audio_service.dart';
import '../services/phonics_splitter.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 拼写与听写练习页面（V2.1 新增「按音标分段拼写」模式：看每段音标点击听真人单音并实时逐段填槽）
class SpellingQuizScreen extends StatefulWidget {
  final String? deckId;
  final bool notebookOnly;
  final String title;

  const SpellingQuizScreen({
    super.key,
    this.deckId,
    this.notebookOnly = false,
    required this.title,
  });

  @override
  State<SpellingQuizScreen> createState() => _SpellingQuizScreenState();
}

class _SpellingQuizScreenState extends State<SpellingQuizScreen> {
  static const List<Color> _segColors = [
    Color(0xFF4F46E5),
    Color(0xFF059669),
    Color(0xFFD97706),
    Color(0xFFDB2777),
    Color(0xFF0284C7),
  ];

  final _inputController = TextEditingController();
  final _focusNode = FocusNode();

  List<VocabCard> _questions = [];
  int _index = 0;
  int _correctCount = 0;
  int _hintChars = 0;
  bool _submitted = false;
  bool _isCorrect = false;
  bool _segmentedSpellingMode = true;
  int _playingSegIdx = -1;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _segmentedSpellingMode =
          AppScope.read(context).settings.showPhonicsBreakdown;
      _startSession();
    }
  }

  @override
  void dispose() {
    _inputController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startSession() {
    final store = AppScope.read(context);
    final limit = store.settings.dailyGoal.clamp(5, 50);
    // V5.0 严格与每日计划联动：只从「已学过」的单词中出听写拼写题，绝不考未学过的新词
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
      _hintChars = 0;
      _submitted = false;
      _isCorrect = false;
      _playingSegIdx = -1;
    });
    _inputController.clear();
    _speakCurrentIfNeeded();
  }

  void _speakCurrentIfNeeded() {
    if (_questions.isEmpty || _index >= _questions.length) return;
    final store = AppScope.read(context);
    if (store.settings.autoPlayAudio) {
      Future.delayed(const Duration(milliseconds: 240), () {
        if (mounted && _index < _questions.length) {
          AppScope.read(context).speakCardWord(_questions[_index]);
        }
      });
    }
  }

  bool _checkAnswer(VocabCard card, String rawInput) {
    final normalizedInput = _normalize(rawInput);
    if (normalizedInput.isEmpty) return false;
    if (normalizedInput == _normalize(card.word)) return true;

    if (card.phonetic.contains('·')) {
      final parts = card.phonetic.split('·').map(_normalize);
      if (parts.contains(normalizedInput)) return true;
    }
    return false;
  }

  String _normalize(String text) {
    return text
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r"[’'`]"), "'")
        .replaceAll(RegExp(r'[¡!¿?]'), '')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  Future<void> _submit({bool skipped = false}) async {
    if (_submitted || _index >= _questions.length) return;
    final current = _questions[_index];
    final ok = !skipped && _checkAnswer(current, _inputController.text);

    setState(() {
      _submitted = true;
      _isCorrect = ok;
      if (ok) _correctCount += 1;
    });

    await AppScope.read(context).recordQuizOutcome(current.id, ok);
  }

  void _nextQuestion() {
    AppScope.read(context).ipaAudio.stop();
    if (_index + 1 >= _questions.length) {
      setState(() => _index = _questions.length);
      return;
    }
    setState(() {
      _index += 1;
      _hintChars = 0;
      _submitted = false;
      _isCorrect = false;
      _playingSegIdx = -1;
    });
    _inputController.clear();
    _focusNode.requestFocus();
    _speakCurrentIfNeeded();
  }

  /// 点击拼写页中的某段音标胶囊：先快速拼单音，再清晰合读本段音节，辅助听音写词
  Future<void> _playSegmentIpa(int segIdx, PhonicsSegment seg) async {
    final store = AppScope.read(context);
    final tokens = IpaAudioService.parseTokens(seg.ipa);
    setState(() => _playingSegIdx = segIdx);
    if (tokens.any((t) => t.isPlayable)) {
      await store.ipaAudio.playTokenSequence(
        tokens,
        gap: const Duration(milliseconds: 35),
      );
      await Future<void>.delayed(const Duration(milliseconds: 70));
    }
    if (mounted && _index < _questions.length) {
      await store.speakSyllable(seg.letters, _questions[_index]);
    }
    if (mounted) {
      setState(() => _playingSegIdx = -1);
    }
  }

  /// 构建「按音标分段拼写」的实时联动槽位面板
  Widget _buildSegmentedSpellingGuide(
    VocabCard card,
    List<PhonicsSegment> segments,
  ) {
    final typed = _inputController.text;
    final cs = Theme.of(context).colorScheme;
    final isPhrase = card.word.contains(' ');

    int cursorOffset = 0;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 10,
      children: List.generate(segments.length, (segIdx) {
        final seg = segments[segIdx];
        final segLen = seg.letters.length;
        final segStart = cursorOffset;
        final segEnd = segStart + segLen;
        cursorOffset = segEnd + (isPhrase ? 1 : 0);

        final isFocusedSeg =
            !_submitted && typed.length >= segStart && typed.length <= segEnd;
        final color = _segColors[segIdx % _segColors.length];
        final isPlaying = _playingSegIdx == segIdx;

        // 提取用户在这一个音节槽位里已经输入的字符
        final slotChars = <String>[];
        bool segAllRight = true;
        for (int i = 0; i < segLen; i++) {
          final globalIdx = segStart + i;
          if (globalIdx < typed.length) {
            final ch = typed[globalIdx];
            slotChars.add(ch);
            if (ch.toLowerCase() != seg.letters[i].toLowerCase()) {
              segAllRight = false;
            }
          } else if (!_submitted && globalIdx < _hintChars) {
            slotChars.add(seg.letters[i]);
            segAllRight = false;
          } else {
            slotChars.add('_');
            segAllRight = false;
          }
        }

        final borderColor = _submitted
            ? (segAllRight ? AppTheme.successColor : AppTheme.dangerColor)
            : (isFocusedSeg || isPlaying ? color : color.withAlpha(80));

        return InkWell(
          onTap: () => _playSegmentIpa(segIdx, seg),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isPlaying
                  ? color.withAlpha(45)
                  : (isFocusedSeg
                      ? color.withAlpha(24)
                      : cs.surfaceContainerHighest.withAlpha(80)),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: borderColor,
                width: isFocusedSeg || isPlaying || _submitted ? 1.8 : 1.0,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (seg.ipa.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.volume_up_rounded,
                        size: 12,
                        color: color,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '/${seg.ipa}/',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 5),
                Text(
                  slotChars.join(' '),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: _submitted
                        ? (segAllRight
                            ? AppTheme.successColor
                            : AppTheme.dangerColor)
                        : cs.onSurface,
                  ),
                ),
                if (_submitted && !segAllRight) ...[
                  const SizedBox(height: 3),
                  Text(
                    seg.letters,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildCharDiff(String input, String target) {
    final spans = <TextSpan>[];
    final maxLen = max(input.length, target.length);
    for (int i = 0; i < maxLen; i++) {
      final inChar = i < input.length ? input[i] : '';
      final targetChar = i < target.length ? target[i] : '';
      final match = inChar.toLowerCase() == targetChar.toLowerCase();

      if (inChar.isNotEmpty) {
        spans.add(
          TextSpan(
            text: inChar,
            style: TextStyle(
              color: match ? AppTheme.successColor : AppTheme.dangerColor,
              fontWeight: FontWeight.w800,
              fontSize: 18,
              decoration: match ? null : TextDecoration.lineThrough,
            ),
          ),
        );
      }
    }
    return RichText(text: TextSpan(children: spans));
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
                  Icons.keyboard_alt_outlined,
                  size: 56,
                  color: cs.onSurfaceVariant,
                ),
                const SizedBox(height: 14),
                const Text(
                  '暂无已学过的单词可听写',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  '拼写听写已与每日更新计划严格联动，只从你已经学过的词中抽题，绝不考没学过的词。\n请先返回「学习」页背一组单词后再来听写巩固！',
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
                    const Icon(
                      Icons.keyboard_alt_rounded,
                      size: 62,
                      color: AppTheme.successColor,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '拼写听写完成！',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '拼对 $_correctCount / ${_questions.length} 词（准确率 $accuracy%）',
                      style: TextStyle(color: cs.onSurfaceVariant),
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
                            onPressed: _startSession,
                            child: const Text('再练一轮'),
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
    final isEn = store.isEnglishCard(current);
    final segments = isEn
        ? PhonicsSplitter.resolveForCard(current, isEnglish: true)
        : const <PhonicsSegment>[];
    final wordLen = current.word.length;
    final revealedPrefix = _hintChars > 0
        ? current.word.substring(0, min(_hintChars, wordLen))
        : '';

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (isEn)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilterChip(
                label: Text(_segmentedSpellingMode ? '分段拼写' : '纯盲拼'),
                selected: _segmentedSpellingMode,
                avatar: Icon(
                  _segmentedSpellingMode
                      ? Icons.view_week_rounded
                      : Icons.visibility_off_outlined,
                  size: 15,
                ),
                onSelected: (v) => setState(() => _segmentedSpellingMode = v),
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
            const SizedBox(height: 16),

            // 释义 + 音标分段听写引导卡
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    if (current.partOfSpeech.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          current.partOfSpeech,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSecondaryContainer,
                          ),
                        ),
                      ),
                    Text(
                      current.meaning,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        height: 1.4,
                      ),
                    ),
                    if (_segmentedSpellingMode && isEn && segments.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _buildSegmentedSpellingGuide(current, segments),
                      const SizedBox(height: 8),
                      Text(
                        '点击任意音标段可听该段真人发音',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ] else if (current.phonetic.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        current.phonetic,
                        style: TextStyle(
                          fontSize: 14,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      alignment: WrapAlignment.center,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => store.speakCardWord(current),
                          icon: const Icon(Icons.volume_up_rounded, size: 18),
                          label: const Text('听整词发音'),
                        ),
                        if (!_submitted)
                          OutlinedButton.icon(
                            onPressed: _hintChars >= wordLen
                                ? null
                                : () => setState(() => _hintChars += 1),
                            icon: const Icon(
                              Icons.lightbulb_outline_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _hintChars == 0 ? '字母提示' : '再提示一字',
                            ),
                          ),
                      ],
                    ),
                    if (!_segmentedSpellingMode &&
                        revealedPrefix.isNotEmpty &&
                        !_submitted) ...[
                      const SizedBox(height: 12),
                      Text(
                        '提示：$revealedPrefix${' _' * max(0, wordLen - _hintChars)}',
                        style: TextStyle(
                          color: cs.primary,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            TextField(
              controller: _inputController,
              focusNode: _focusNode,
              enabled: !_submitted,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
              decoration: const InputDecoration(
                labelText: '输入对应外语拼写',
                hintText: '看着上方音标按段输入，按回车核对',
                prefixIcon: Icon(Icons.edit_rounded),
              ),
            ),

            const SizedBox(height: 14),

            if (!_submitted)
              Row(
                children: [
                  OutlinedButton(
                    onPressed: () => _submit(skipped: true),
                    child: const Text('不会，看答案'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _submit(),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text(
                        '核对拼写',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: (_isCorrect
                          ? AppTheme.successColor
                          : AppTheme.dangerColor)
                      .withAlpha(26),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _isCorrect
                        ? AppTheme.successColor
                        : AppTheme.dangerColor,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _isCorrect
                              ? Icons.check_circle_rounded
                              : Icons.error_rounded,
                          color: _isCorrect
                              ? AppTheme.successColor
                              : AppTheme.dangerColor,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isCorrect ? '拼写完全正确！' : '拼写有误，已加入生词本',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: _isCorrect
                                ? AppTheme.successColor
                                : AppTheme.dangerColor,
                          ),
                        ),
                      ],
                    ),
                    if (!_isCorrect &&
                        _inputController.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      const Text('你的拼写：', style: TextStyle(fontSize: 12)),
                      const SizedBox(height: 4),
                      _buildCharDiff(
                        _inputController.text.trim(),
                        current.word,
                      ),
                    ],
                    const SizedBox(height: 10),
                    Text(
                      '正确拼写：${current.word}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (current.example.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        current.example,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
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
                    _index + 1 >= _questions.length ? '查看练习总结' : '下一词',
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
