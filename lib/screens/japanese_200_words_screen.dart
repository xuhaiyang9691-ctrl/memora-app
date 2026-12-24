import 'dart:math';

import 'package:flutter/material.dart';

import '../models/japanese_course.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import 'japanese_ai_tutor_screen.dart';

/// 📘 日语零基础 200 必背核心词总表（Day 1–Day 10 专题筛选、三态打卡、易错笔记、专属翻卡与测验入口）
class Japanese200WordsScreen extends StatefulWidget {
  final String? initialDayFilter;
  final JaMasteryStatus? initialStatusFilter;

  const Japanese200WordsScreen({
    super.key,
    this.initialDayFilter,
    this.initialStatusFilter,
  });

  @override
  State<Japanese200WordsScreen> createState() => _Japanese200WordsScreenState();
}

class _Japanese200WordsScreenState extends State<Japanese200WordsScreen> {
  static const Color _navyPrimary = Color(0xFF2B4162);
  static const Color _navySoft = Color(0xFFEEF3F8);

  Ja200CoreData? _data;
  String _selectedDay = '全部';
  JaMasteryStatus? _selectedStatus;
  String _search = '';

  @override
  void initState() {
    super.initState();
    if (widget.initialDayFilter != null &&
        widget.initialDayFilter!.isNotEmpty) {
      _selectedDay = widget.initialDayFilter!;
    }
    _selectedStatus = widget.initialStatusFilter;
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  Future<void> _loadData() async {
    final loaded = await AppScope.read(context).jaCourse.load200Core();
    if (!mounted) return;
    setState(() => _data = loaded);
  }

  Color _statusColor(JaMasteryStatus s) {
    switch (s) {
      case JaMasteryStatus.mastered:
        return AppTheme.successColor;
      case JaMasteryStatus.learning:
        return AppTheme.warningColor;
      case JaMasteryStatus.unlearned:
        return Colors.blueGrey;
    }
  }

  Future<void> _editPersonalNote(JaCoreWord word) async {
    final store = AppScope.read(context);
    final ctrl = TextEditingController(
      text: store.jaProgress.noteOfWord(word.id),
    );
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('易错笔记 · ${word.kana}'),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: '写下自己的易错提醒、声调或联想记忆...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved != null && mounted) {
      await store.setJaWordNote(word.id, saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final prog = store.jaProgress;
    final data = _data;

    if (data == null) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: _navyPrimary,
          foregroundColor: Colors.white,
          title: const Text('200 零基础必背核心词'),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final filtered = data.words.where((w) {
      if (_selectedDay != '全部' && w.day != _selectedDay) return false;
      if (_selectedStatus != null &&
          prog.statusOfWord(w.id) != _selectedStatus) {
        return false;
      }
      final q = _search.trim().toLowerCase();
      if (q.isNotEmpty) {
        return w.kana.contains(q) ||
            w.kanji.contains(q) ||
            w.romaji.toLowerCase().contains(q) ||
            w.meaning.toLowerCase().contains(q) ||
            w.note.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    final currentTopic = _selectedDay == '全部'
        ? '10 天核心词汇全覆盖'
        : data.dayTopics
            .firstWhere(
              (d) => d.day == _selectedDay,
              orElse: () => data.dayTopics.first,
            )
            .topic;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _navyPrimary,
        foregroundColor: Colors.white,
        title: Text(
          _selectedDay == '全部'
              ? '200 零基础必背词总表'
              : '$_selectedDay · $currentTopic',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ),
      body: Column(
        children: [
          // 顶部搜索与训练入口栏
          Container(
            color: _navySoft,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    hintText: '搜假名、汉字、罗马音或中文意思...',
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: const Text('全部 200'),
                          selected: _selectedDay == '全部',
                          onSelected: (_) =>
                              setState(() => _selectedDay = '全部'),
                        ),
                      ),
                      ...data.dayTopics.map((d) {
                        final masteredInDay = data.words
                            .where((w) =>
                                w.day == d.day &&
                                prog.statusOfWord(w.id) ==
                                    JaMasteryStatus.mastered)
                            .length;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text('${d.day} ($masteredInDay/${d.count})'),
                            selected: _selectedDay == d.day,
                            onSelected: (_) =>
                                setState(() => _selectedDay = d.day),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _StatusFilterPill(
                              label: '全部 (${filtered.length})',
                              selected: _selectedStatus == null,
                              color: _navyPrimary,
                              onTap: () =>
                                  setState(() => _selectedStatus = null),
                            ),
                            ...JaMasteryStatus.values.map(
                              (st) => _StatusFilterPill(
                                label: st.label,
                                selected: _selectedStatus == st,
                                color: _statusColor(st),
                                onTap: () =>
                                    setState(() => _selectedStatus = st),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _navyPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: filtered.isEmpty
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => JapaneseWordFlashcardScreen(
                                      title: _selectedDay == '全部'
                                          ? '200 必背词翻卡'
                                          : '$_selectedDay 翻卡',
                                      words: filtered,
                                    ),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.style_rounded, size: 17),
                        label: const Text('翻卡背这组'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: filtered.length < 4
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => JapaneseWordQuizScreen(
                                      title: _selectedDay == '全部'
                                          ? '200 词选词快测'
                                          : '$_selectedDay 选词快测',
                                      words: filtered,
                                      allPool: data.words,
                                      mode: JaQuizMode.choice,
                                    ),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.quiz_rounded, size: 17),
                        label: const Text('选词快测'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: filtered.isEmpty
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => JapaneseWordQuizScreen(
                                      title: _selectedDay == '全部'
                                          ? '200 词听写'
                                          : '$_selectedDay 听写',
                                      words: filtered,
                                      allPool: data.words,
                                      mode: JaQuizMode.dictation,
                                    ),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.keyboard_rounded, size: 17),
                        label: const Text('罗马音听写'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 词条列表
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Text(
                      '当前筛选条件下暂无词条',
                      style: TextStyle(color: Colors.black45),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                    itemCount: filtered.length,
                    itemBuilder: (ctx, i) {
                      final w = filtered[i];
                      final st = prog.statusOfWord(w.id);
                      final stColor = _statusColor(st);
                      final rev = prog.reviewCountOfWord(w.id);
                      final userNote = prog.noteOfWord(w.id);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // 左侧序号 + 发声
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => store.speakText(
                                      w.speakText,
                                      locale: 'ja-JP',
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _navySoft,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Column(
                                        children: [
                                          Text(
                                            '#${w.id}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: _navyPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          const Icon(
                                            Icons.volume_up_rounded,
                                            size: 18,
                                            color: _navyPrimary,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),

                                  // 中间：假名 + 汉字 + 罗马音 + 释义
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            Text(
                                              w.kana,
                                              style: const TextStyle(
                                                fontSize: 19,
                                                fontWeight: FontWeight.w900,
                                                color: Color(0xFFE11D48),
                                              ),
                                            ),
                                            if (w.kanji.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 7,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: _navyPrimary
                                                      .withAlpha(20),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  w.kanji,
                                                  style: const TextStyle(
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w800,
                                                    color: _navyPrimary,
                                                  ),
                                                ),
                                              ),
                                            Text(
                                              '[${w.romaji}]',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: Colors.black54,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          w.meaning,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          children: [
                                            _MiniTag(
                                              '${w.day} · ${w.topic}',
                                              _navyPrimary,
                                            ),
                                            if (w.note.isNotEmpty)
                                              _MiniTag(
                                                w.note,
                                                const Color(0xFF0F766E),
                                              ),
                                            if (rev > 0)
                                              _MiniTag(
                                                '复习 $rev 次',
                                                Colors.deepPurple,
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),

                                  // 右侧：三态打卡切换 + 易错笔记
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () => store.setJaWordStatus(
                                          w.id,
                                          st.next,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: stColor.withAlpha(26),
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            border: Border.all(
                                              color: stColor.withAlpha(110),
                                            ),
                                          ),
                                          child: Text(
                                            st.label,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: stColor,
                                            ),
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: '易错笔记',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () => _editPersonalNote(w),
                                        icon: Icon(
                                          userNote.isNotEmpty
                                              ? Icons.sticky_note_2_rounded
                                              : Icons.edit_note_rounded,
                                          size: 20,
                                          color: userNote.isNotEmpty
                                              ? AppTheme.warningColor
                                              : Colors.black38,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              if (userNote.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFBEB),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '📝 易错笔记：$userNote',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF92400E),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 12,
                                    ),
                                  ),
                                  onPressed: () =>
                                      showJapaneseWordAiInsightSheet(context, w),
                                  icon: const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 16,
                                  ),
                                  label: const Text(
                                    '问 AI 联想助记 & 辨析',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _StatusFilterPill({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? color : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withAlpha(110)),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : color,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final String text;
  final Color color;

  const _MiniTag(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(18),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// =========================================================================
// 专属日语翻卡学习页（大字假名 + 汉字徽章 + 可一键隐藏罗马音 + 撤回防误触）
// =========================================================================

class _JaUndoRecord {
  final int index;
  final int wordId;
  final JaMasteryStatus previousStatus;
  final int previousReviewCount;
  final bool wasUnlearned;
  final bool wasCorrect;

  const _JaUndoRecord({
    required this.index,
    required this.wordId,
    required this.previousStatus,
    required this.previousReviewCount,
    required this.wasUnlearned,
    required this.wasCorrect,
  });
}

class JapaneseWordFlashcardScreen extends StatefulWidget {
  final String title;
  final List<JaCoreWord> words;

  const JapaneseWordFlashcardScreen({
    super.key,
    required this.title,
    required this.words,
  });

  @override
  State<JapaneseWordFlashcardScreen> createState() =>
      _JapaneseWordFlashcardScreenState();
}

class _JapaneseWordFlashcardScreenState
    extends State<JapaneseWordFlashcardScreen> {
  static const Color _navyPrimary = Color(0xFF2B4162);

  int _index = 0;
  bool _showBack = false;
  int _masteredInSession = 0;
  final List<_JaUndoRecord> _undoStack = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.words.isNotEmpty) {
        AppScope.read(context)
            .speakText(widget.words.first.speakText, locale: 'ja-JP');
      }
    });
  }

  Future<void> _rate(JaMasteryStatus targetStatus) async {
    final store = AppScope.read(context);
    final word = widget.words[_index];
    final prevStatus = store.jaProgress.statusOfWord(word.id);
    final prevCount = store.jaProgress.reviewCountOfWord(word.id);
    final isCorrect = targetStatus == JaMasteryStatus.mastered;

    _undoStack.add(
      _JaUndoRecord(
        index: _index,
        wordId: word.id,
        previousStatus: prevStatus,
        previousReviewCount: prevCount,
        wasUnlearned: prevStatus == JaMasteryStatus.unlearned,
        wasCorrect: isCorrect,
      ),
    );

    await store.recordJaWordReview(
      wordId: word.id,
      status: targetStatus,
      isCorrect: isCorrect,
    );

    if (!mounted) return;
    setState(() {
      if (isCorrect) _masteredInSession += 1;
      _index += 1;
      _showBack = false;
    });

    if (_index < widget.words.length) {
      store.speakText(widget.words[_index].speakText, locale: 'ja-JP');
    }
  }

  Future<void> _undoLast() async {
    if (_undoStack.isEmpty) return;
    final last = _undoStack.removeLast();
    final store = AppScope.read(context);
    await store.undoJaWordReview(
      wordId: last.wordId,
      previousStatus: last.previousStatus,
      previousReviewCount: last.previousReviewCount,
      wasUnlearned: last.wasUnlearned,
      wasCorrect: last.wasCorrect,
    );
    if (!mounted) return;
    setState(() {
      if (last.wasCorrect && _masteredInSession > 0) _masteredInSession -= 1;
      _index = last.index;
      _showBack = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final hideRomaji = store.jaProgress.hideRomaji;

    if (_index >= widget.words.length) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: _navyPrimary,
          foregroundColor: Colors.white,
          title: Text(widget.title),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.celebration_rounded,
                  size: 64,
                  color: AppTheme.successColor,
                ),
                const SizedBox(height: 12),
                const Text(
                  '本轮日语翻卡完成！',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 8),
                Text(
                  '共复习 ${widget.words.length} 词 · 直接掌握 $_masteredInSession 词',
                  style: const TextStyle(fontSize: 14.5, color: Colors.black54),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navyPrimary),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('返回日语学习页'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final word = widget.words[_index];
    final userNote = store.jaProgress.noteOfWord(word.id);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _navyPrimary,
        foregroundColor: Colors.white,
        title: Text('${widget.title}  ${_index + 1}/${widget.words.length}'),
        actions: [
          if (_undoStack.isNotEmpty)
            IconButton(
              tooltip: '撤回上一次误触',
              onPressed: _undoLast,
              icon: const Icon(Icons.undo_rounded),
            ),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => store.setJaHideRomaji(!hideRomaji),
            icon: Icon(
              hideRomaji
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
              size: 16,
            ),
            label: Text(
              hideRomaji ? '显示罗马音' : '藏罗马音',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_index + 1) / widget.words.length,
            minHeight: 4,
            valueColor: const AlwaysStoppedAnimation<Color>(_navyPrimary),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: GestureDetector(
                onTap: () => setState(() => _showBack = !_showBack),
                child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 360),
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: _navyPrimary.withAlpha(35)),
                    boxShadow: [
                      BoxShadow(
                        color: _navyPrimary.withAlpha(24),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Wrap(
                        spacing: 8,
                        children: [
                          _MiniTag('#${word.id} · ${word.day}', _navyPrimary),
                          _MiniTag(word.topic, const Color(0xFF0F766E)),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // 核心大字假名
                      Text(
                        word.kana,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 42,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFE11D48),
                          letterSpacing: 1.2,
                        ),
                      ),
                      if (word.kanji.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF3F8),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            word.kanji,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: _navyPrimary,
                            ),
                          ),
                        ),
                      ],
                      if (!hideRomaji || _showBack) ...[
                        const SizedBox(height: 10),
                        Text(
                          '[ ${word.romaji} ]',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),

                      // 日语常速 / 慢速朗读按钮
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: () => store.speakText(
                              word.speakText,
                              locale: 'ja-JP',
                            ),
                            icon: const Icon(Icons.volume_up_rounded),
                            label: const Text('标准朗读'),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            onPressed: () => store.speakText(
                              word.speakText,
                              locale: 'ja-JP',
                              rate: 0.34,
                            ),
                            icon: const Icon(Icons.slow_motion_video_rounded),
                            label: const Text('慢速跟读'),
                          ),
                        ],
                      ),

                      if (!_showBack) ...[
                        const SizedBox(height: 28),
                        const Text(
                          '轻点卡片翻转查看中文意思与助记备注',
                          style: TextStyle(fontSize: 12.5, color: Colors.black45),
                        ),
                      ] else ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Divider(),
                        ),
                        Text(
                          word.meaning,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: _navyPrimary,
                          ),
                        ),
                        if (word.note.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEDF4F0),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '💡 词性 / 助记：${word.note}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF2D4F43),
                              ),
                            ),
                          ),
                        ],
                        if (userNote.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            '📝 个人易错笔记：$userNote',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                showJapaneseWordAiInsightSheet(context, word),
                            icon: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 17,
                            ),
                            label: const Text('问 AI 联想助记 & 辨析'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // 底部操作栏
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: !_showBack
                  ? SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _navyPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                        onPressed: () => setState(() => _showBack = true),
                        child: const Text(
                          '显示中文意思',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.dangerColor,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () => _rate(JaMasteryStatus.unlearned),
                            child: const Text(
                              '不认识',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.warningColor,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () => _rate(JaMasteryStatus.learning),
                            child: const Text(
                              '记忆中',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.successColor,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                            ),
                            onPressed: () => _rate(JaMasteryStatus.mastered),
                            child: const Text(
                              '已掌握',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================================
// 专属日语测验页（① 选词快测 / ② 罗马音·假名双输入听写）
// =========================================================================

enum JaQuizMode { choice, dictation }

class JapaneseWordQuizScreen extends StatefulWidget {
  final String title;
  final List<JaCoreWord> words;
  final List<JaCoreWord> allPool;
  final JaQuizMode mode;

  const JapaneseWordQuizScreen({
    super.key,
    required this.title,
    required this.words,
    required this.allPool,
    required this.mode,
  });

  @override
  State<JapaneseWordQuizScreen> createState() => _JapaneseWordQuizScreenState();
}

class _JapaneseWordQuizScreenState extends State<JapaneseWordQuizScreen> {
  static const Color _navyPrimary = Color(0xFF2B4162);

  final Random _rng = Random();
  late List<JaCoreWord> _questions;
  int _index = 0;
  int _correct = 0;
  bool _answered = false;
  bool _isRight = false;
  List<JaCoreWord> _options = [];
  int? _pickedOptionIndex;
  final TextEditingController _inputCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _questions = List<JaCoreWord>.from(widget.words)..shuffle(_rng);
    if (_questions.length > 20) {
      _questions = _questions.sublist(0, 20);
    }
    _prepareQuestion();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_questions.isNotEmpty) {
        AppScope.read(context)
            .speakText(_questions.first.speakText, locale: 'ja-JP');
      }
    });
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  void _prepareQuestion() {
    _answered = false;
    _isRight = false;
    _pickedOptionIndex = null;
    _inputCtrl.clear();
    if (_index >= _questions.length) return;
    if (widget.mode == JaQuizMode.choice) {
      final target = _questions[_index];
      final distractors = widget.allPool
          .where((w) => w.id != target.id && w.meaning != target.meaning)
          .toList()
        ..shuffle(_rng);
      _options = [target, ...distractors.take(3)]..shuffle(_rng);
    }
  }

  Future<void> _submitChoice(int optIdx) async {
    if (_answered) return;
    final target = _questions[_index];
    final right = _options[optIdx].id == target.id;
    await _recordResult(target, right);
    setState(() {
      _answered = true;
      _isRight = right;
      _pickedOptionIndex = optIdx;
      if (right) _correct += 1;
    });
  }

  Future<void> _submitDictation() async {
    if (_answered) return;
    final target = _questions[_index];
    final right = target.matchesInput(_inputCtrl.text);
    await _recordResult(target, right);
    setState(() {
      _answered = true;
      _isRight = right;
      if (right) _correct += 1;
    });
  }

  Future<void> _recordResult(JaCoreWord target, bool right) async {
    final store = AppScope.read(context);
    final oldStatus = store.jaProgress.statusOfWord(target.id);
    final nextStatus = right
        ? (oldStatus == JaMasteryStatus.mastered
            ? JaMasteryStatus.mastered
            : JaMasteryStatus.mastered)
        : JaMasteryStatus.learning;
    await store.recordJaWordReview(
      wordId: target.id,
      status: nextStatus,
      isCorrect: right,
    );
  }

  void _next() {
    setState(() {
      _index += 1;
      _prepareQuestion();
    });
    if (_index < _questions.length) {
      AppScope.read(context)
          .speakText(_questions[_index].speakText, locale: 'ja-JP');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    if (_index >= _questions.length) {
      final rate = _questions.isEmpty
          ? 0
          : (_correct / _questions.length * 100).round();
      return Scaffold(
        appBar: AppBar(
          backgroundColor: _navyPrimary,
          foregroundColor: Colors.white,
          title: Text(widget.title),
        ),
        body: Center(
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
                const SizedBox(height: 12),
                Text(
                  '测验完成：$rate%',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '答对 $_correct / ${_questions.length} 题（答错的词已自动标为「记忆中」供回炉）',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _navyPrimary),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('返回'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final q = _questions[_index];
    final hideRomaji = store.jaProgress.hideRomaji;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _navyPrimary,
        foregroundColor: Colors.white,
        title: Text('${widget.title}  ${_index + 1}/${_questions.length}'),
      ),
      body: Column(
        children: [
          LinearProgressIndicator(
            value: (_index + 1) / _questions.length,
            minHeight: 4,
            valueColor: const AlwaysStoppedAnimation<Color>(_navyPrimary),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF3F8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      children: [
                        _MiniTag('${q.day} · ${q.topic}', _navyPrimary),
                        const SizedBox(height: 14),
                        if (widget.mode == JaQuizMode.choice) ...[
                          Text(
                            q.kana,
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFE11D48),
                            ),
                          ),
                          if (q.kanji.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              q.kanji,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: _navyPrimary,
                              ),
                            ),
                          ],
                          if (!hideRomaji) ...[
                            const SizedBox(height: 4),
                            Text(
                              '[${q.romaji}]',
                              style: const TextStyle(
                                color: Colors.black54,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ] else ...[
                          Text(
                            q.meaning,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              color: _navyPrimary,
                            ),
                          ),
                          if (q.note.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              q.note,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 12),
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              store.speakText(q.speakText, locale: 'ja-JP'),
                          icon: const Icon(Icons.volume_up_rounded),
                          label: const Text('听日语读音'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  if (widget.mode == JaQuizMode.choice)
                    ...List.generate(_options.length, (i) {
                      final opt = _options[i];
                      final isTarget = opt.id == q.id;
                      final isPicked = _pickedOptionIndex == i;
                      Color? bg;
                      if (_answered) {
                        if (isTarget) {
                          bg = AppTheme.successColor.withAlpha(36);
                        } else if (isPicked) {
                          bg = AppTheme.dangerColor.withAlpha(36);
                        }
                      }
                      return Card(
                        color: bg,
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(
                            opt.meaning,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                            ),
                          ),
                          trailing: _answered && isTarget
                              ? const Icon(
                                  Icons.check_circle_rounded,
                                  color: AppTheme.successColor,
                                )
                              : (_answered && isPicked && !isTarget
                                  ? const Icon(
                                      Icons.cancel_rounded,
                                      color: AppTheme.dangerColor,
                                    )
                                  : null),
                          onTap: () => _submitChoice(i),
                        ),
                      );
                    })
                  else ...[
                    TextField(
                      controller: _inputCtrl,
                      enabled: !_answered,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submitDictation(),
                      decoration: InputDecoration(
                        labelText: '输入罗马音（如 arigatou）或假名 / 汉字',
                        hintText: '没装日语输入法也能直接敲罗马音！',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (!_answered)
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _navyPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _submitDictation,
                        child: const Text(
                          '提交核对',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                  ],

                  if (_answered) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _isRight
                            ? AppTheme.successColor.withAlpha(24)
                            : AppTheme.dangerColor.withAlpha(24),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isRight ? '✓ 回答正确！' : '✗ 记住了再试一次：',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: _isRight
                                  ? AppTheme.successColor
                                  : AppTheme.dangerColor,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${q.kana}${q.kanji.isNotEmpty ? '（${q.kanji}）' : ''}   [${q.romaji}]   ${q.meaning}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          if (q.note.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              q.note,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: _navyPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _next,
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text(
                        _index + 1 >= _questions.length ? '查看成绩' : '下一题',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
