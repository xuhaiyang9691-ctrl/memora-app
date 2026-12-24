import 'dart:math';

import 'package:flutter/material.dart';

import '../models/japanese_course.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import 'japanese_ai_tutor_screen.dart';

/// 🌸 五十音图全套学习中心（完整导入用户 Excel 5 张工作表：
/// 5天清音46音速记 + 6条避坑红线 + 五十音全景图 + 浊音/半浊音/拗音/促音/长音 + 8组易混辨析 & 20题自动判分自测）
class JapaneseKanaCenterScreen extends StatefulWidget {
  final int initialTabIndex;
  final String? initialDayFilter;

  const JapaneseKanaCenterScreen({
    super.key,
    this.initialTabIndex = 0,
    this.initialDayFilter,
  });

  @override
  State<JapaneseKanaCenterScreen> createState() =>
      _JapaneseKanaCenterScreenState();
}

class _JapaneseKanaCenterScreenState extends State<JapaneseKanaCenterScreen>
    with SingleTickerProviderStateMixin {
  static const Color _pinePrimary = Color(0xFF2D4F43);
  static const Color _pineLight = Color(0xFFEDF4F0);
  static const Color _pitfallBg = Color(0xFFFDF4E7);
  static const Color _pitfallBorder = Color(0xFFD97706);

  late TabController _tabCtrl;
  JaKanaGuideData? _data;
  String _selectedDay = '全部';
  bool _showRedLines = false;
  String _chartScriptMode = 'both'; // both | hira | kata

  // Tab 4：20 题自动判分自测状态
  List<JaSelfTestQuestion> _activeQuiz = [];
  final Map<int, TextEditingController> _quizControllers = {};
  final Map<int, String> _quizInputs = {};
  bool _showQuizAnswers = false;
  bool _isRandomQuiz = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 3),
    );
    if (widget.initialDayFilter != null &&
        widget.initialDayFilter!.isNotEmpty) {
      _selectedDay = widget.initialDayFilter!;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadData());
  }

  Future<void> _loadData() async {
    final store = AppScope.read(context);
    final loaded = await store.jaCourse.loadKanaGuide();
    if (!mounted) return;
    setState(() {
      _data = loaded;
      _resetQuiz(loaded.selfTest, isRandom: false);
    });
  }

  void _resetQuiz(List<JaSelfTestQuestion> items, {required bool isRandom}) {
    for (final c in _quizControllers.values) {
      c.dispose();
    }
    _quizControllers.clear();
    _quizInputs.clear();
    _activeQuiz = List<JaSelfTestQuestion>.from(items);
    _isRandomQuiz = isRandom;
    for (int i = 0; i < _activeQuiz.length; i++) {
      _quizControllers[i] = TextEditingController();
    }
  }

  void _generateRandom20() {
    final data = _data;
    if (data == null) return;
    final rng = Random();
    final pool = List<JaSeionItem>.from(data.seion)..shuffle(rng);
    final picked = pool.take(20).toList();
    final questions = <JaSelfTestQuestion>[];
    for (int i = 0; i < picked.length; i++) {
      final item = picked[i];
      final useKata = rng.nextBool();
      final ans = item.romaji.split(' ').first.toLowerCase();
      questions.add(
        JaSelfTestQuestion(
          id: i + 1,
          kana: useKata ? item.kata : item.hira,
          day: item.day,
          hint: '${useKata ? '片假名' : '平假名'} · ${item.row}',
          answer: ans,
        ),
      );
    }
    setState(() {
      _resetQuiz(questions, isRandom: true);
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    for (final c in _quizControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _speakJa(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    AppScope.read(context).speakText(clean, locale: 'ja-JP');
  }

  Color _statusColor(JaMasteryStatus status) {
    switch (status) {
      case JaMasteryStatus.mastered:
        return AppTheme.successColor;
      case JaMasteryStatus.learning:
        return AppTheme.warningColor;
      case JaMasteryStatus.unlearned:
        return Colors.blueGrey;
    }
  }

  void _openSeionDetailSheet(JaSeionItem item) {
    _speakJa(item.hira);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final store = AppScope.of(ctx);
        final status = store.jaProgress.statusOfKana(item.hira);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _KanaGlyphBox(
                      label: '平假名',
                      glyph: item.hira,
                      color: const Color(0xFFE11D48),
                      onTap: () => _speakJa(item.hira),
                    ),
                    const SizedBox(width: 16),
                    _KanaGlyphBox(
                      label: '片假名',
                      glyph: item.kata,
                      color: _pinePrimary,
                      onTap: () => _speakJa(item.hira),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Chip(
                      label: Text(
                        item.romaji,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      backgroundColor: _pineLight,
                    ),
                    Chip(label: Text('近似音：${item.approxZh}')),
                    Chip(label: Text('${item.day} · ${item.row}')),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _pineLight,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '字源与联想记忆法',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: _pinePrimary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.mnemonic,
                        style: const TextStyle(fontSize: 13.5, height: 1.55),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: item.isPitfall
                        ? _pitfallBg
                        : Theme.of(ctx).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                    border: item.isPitfall
                        ? Border.all(color: _pitfallBorder.withAlpha(140))
                        : null,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.isPitfall ? '⚠ 发音避坑提醒' : '发音要点',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: item.isPitfall
                              ? _pitfallBorder
                              : Theme.of(ctx).colorScheme.onSurface,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item.warning,
                        style: const TextStyle(fontSize: 13.5, height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  '打卡掌握状态（同步更新 5 天通关进度）',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Row(
                  children: JaMasteryStatus.values.map((st) {
                    final selected = status == st;
                    final col = _statusColor(st);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FilledButton(
                          onPressed: () {
                            store.setJaKanaStatus(
                              item.hira,
                              st,
                              countInTodayStat:
                                  st == JaMasteryStatus.mastered &&
                                      status != JaMasteryStatus.mastered,
                            );
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                selected ? col : col.withAlpha(26),
                            foregroundColor: selected ? Colors.white : col,
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                          child: Text(
                            st.label,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _speakJa(item.hira),
                  icon: const Icon(Icons.volume_up_rounded, size: 18),
                  label: const Text('再听一遍温柔女声发音'),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      showJapaneseKanaAiInsightSheet(context, item);
                    },
                    icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: const Text('问 AI 联想助记 & 辨析'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final data = _data;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: _pinePrimary,
        foregroundColor: Colors.white,
        title: const Text(
          '五十音图速记与打卡中心',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: const Color(0xFFFDE68A),
          indicatorWeight: 3,
          tabs: const [
            Tab(text: '5天清音速记'),
            Tab(text: '五十音全景图'),
            Tab(text: '浊音·拗音·促音'),
            Tab(text: '易混辨析 & 20题自测'),
          ],
        ),
      ),
      body: data == null
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                _buildSeionTab(data, store),
                _buildOverviewChartTab(data, store),
                _buildDakuonYoonTab(data),
                _buildConfusedAndQuizTab(data),
              ],
            ),
    );
  }

  // ===================== Tab 1: 5 天清音 46 音速记 =====================

  Widget _buildSeionTab(JaKanaGuideData data, dynamic store) {
    final jaProg = store.jaProgress;
    final masteredTotal = data.seion
        .where((e) => jaProg.statusOfKana(e.hira) == JaMasteryStatus.mastered)
        .length;
    final learningTotal = data.seion
        .where((e) => jaProg.statusOfKana(e.hira) == JaMasteryStatus.learning)
        .length;
    final filtered = _selectedDay == '全部'
        ? data.seion
        : data.seion.where((e) => e.day == _selectedDay).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        // 顶部 46 清音总进度卡
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _pineLight,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _pinePrimary.withAlpha(45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '清音 46 音 5 天通关进度',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: _pinePrimary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${(masteredTotal / 46 * 100).round()}%',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: _pinePrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: masteredTotal / 46,
                  minHeight: 8,
                  backgroundColor: Colors.white,
                  valueColor:
                      const AlwaysStoppedAnimation<Color>(_pinePrimary),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '已掌握 $masteredTotal · 记忆中 $learningTotal · 未学习 ${46 - masteredTotal - learningTotal}   （点击卡片右侧状态胶囊即可切换）',
                style: TextStyle(
                  fontSize: 12,
                  color: _pinePrimary.withAlpha(200),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 6 条发音避坑红线（可折叠）
        Card(
          color: _pitfallBg,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: _pitfallBorder.withAlpha(110)),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: _showRedLines,
              onExpansionChanged: (v) => setState(() => _showRedLines = v),
              leading: const Icon(
                Icons.warning_amber_rounded,
                color: _pitfallBorder,
              ),
              title: const Text(
                '零基础必看：6 条发音避坑红线',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: Color(0xFF92400E),
                ),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              children: data.redLines
                  .map(
                    (r) => Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _pitfallBorder.withAlpha(32),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              r.title,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              r.detail,
                              style: const TextStyle(
                                fontSize: 12.5,
                                height: 1.45,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Day 1 - Day 5 筛选条
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('全部 46'),
                  selected: _selectedDay == '全部',
                  onSelected: (_) => setState(() => _selectedDay = '全部'),
                ),
              ),
              ...data.dayPlans.map((plan) {
                final done = data.seion
                    .where((e) =>
                        e.day == plan.day &&
                        jaProg.statusOfKana(e.hira) ==
                            JaMasteryStatus.mastered)
                    .length;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${plan.day} ($done/${plan.count})'),
                    selected: _selectedDay == plan.day,
                    onSelected: (_) => setState(() => _selectedDay = plan.day),
                  ),
                );
              }),
            ],
          ),
        ),
        if (_selectedDay != '全部') ...[
          const SizedBox(height: 6),
          Text(
            data.dayPlans
                .firstWhere(
                  (p) => p.day == _selectedDay,
                  orElse: () => data.dayPlans.first,
                )
                .coverage,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: _pinePrimary.withAlpha(220),
            ),
          ),
        ],
        const SizedBox(height: 10),

        // 逐音速记卡片
        ...filtered.map((item) {
          final status = jaProg.statusOfKana(item.hira);
          final stColor = _statusColor(status);
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: item.isPitfall
                    ? _pitfallBorder.withAlpha(110)
                    : Colors.grey.withAlpha(38),
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openSeionDetailSheet(item),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 左侧：平/片假名 + 罗马音点读方块
                    InkWell(
                      onTap: () => _speakJa(item.hira),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 78,
                        padding: const EdgeInsets.symmetric(
                          vertical: 10,
                          horizontal: 6,
                        ),
                        decoration: BoxDecoration(
                          color: item.isPitfall ? _pitfallBg : _pineLight,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Text(
                                  item.hira,
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFE11D48),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  item.kata,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: _pinePrimary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.romaji,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Icon(
                              Icons.volume_up_rounded,
                              size: 15,
                              color: _pinePrimary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // 右侧：近似音 + 字源联想 + 避坑 + 三态打卡
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _pinePrimary.withAlpha(20),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${item.day} · ${item.row}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _pinePrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '近「${item.approxZh}」',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  final next = status.next;
                                  store.setJaKanaStatus(
                                    item.hira,
                                    next,
                                    countInTodayStat:
                                        next == JaMasteryStatus.mastered,
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: stColor.withAlpha(28),
                                    borderRadius: BorderRadius.circular(20),
                                    border:
                                        Border.all(color: stColor.withAlpha(110)),
                                  ),
                                  child: Text(
                                    status.label,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: stColor,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            item.mnemonic,
                            style: const TextStyle(fontSize: 13, height: 1.45),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: item.isPitfall
                                  ? _pitfallBg
                                  : Colors.grey.withAlpha(18),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              item.warning,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: item.isPitfall
                                    ? const Color(0xFF92400E)
                                    : Colors.black87,
                                fontWeight: item.isPitfall
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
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
                                  showJapaneseKanaAiInsightSheet(context, item),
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
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  // ===================== Tab 2: 五十音全景图（清音 46 + 浊/半浊音 25） =====================

  Widget _buildOverviewChartTab(JaKanaGuideData data, dynamic store) {
    final jaProg = store.jaProgress;
    final seionByHira = {for (final s in data.seion) s.hira: s};

    // 标准 11 行 × 5 段网格映射（与 Excel 五十音全景图完全一致）
    const seionRows = <(String label, List<String?> cells)>[
      ('あ行\nD1', ['あ', 'い', 'う', 'え', 'お']),
      ('か行\nD1', ['か', 'き', 'く', 'け', 'こ']),
      ('さ行\nD2', ['さ', 'し', 'す', 'せ', 'そ']),
      ('た行\nD2', ['た', 'ち', 'つ', 'て', 'と']),
      ('な行\nD3', ['な', 'に', 'ぬ', 'ね', 'の']),
      ('は行\nD3', ['は', 'ひ', 'ふ', 'へ', 'ほ']),
      ('ま行\nD4', ['ま', 'み', 'む', 'め', 'も']),
      ('や行\nD4', ['や', null, 'ゆ', null, 'よ']),
      ('ら行\nD5', ['ら', 'り', 'る', 'れ', 'ろ']),
      ('わ行\nD5', ['わ', null, null, null, 'を']),
      ('拨音\nD5', ['ん', null, null, null, null]),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      children: [
        // 顶部提示与字体切换
        Row(
          children: [
            const Expanded(
              child: Text(
                '点任意假名直接发声 + 看字源打卡（橙底为新手易错音）',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ),
            SegmentedButton<String>(
              showSelectedIcon: false,
              style: ButtonStyle(
                visualDensity: VisualDensity.compact,
                textStyle: WidgetStateProperty.all(
                  const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
              segments: const [
                ButtonSegment(value: 'both', label: Text('平+片')),
                ButtonSegment(value: 'hira', label: Text('平')),
                ButtonSegment(value: 'kata', label: Text('片')),
              ],
              selected: {_chartScriptMode},
              onSelectionChanged: (s) =>
                  setState(() => _chartScriptMode = s.first),
            ),
          ],
        ),
        const SizedBox(height: 12),

        const Text(
          '一、清音表（46 音 · Day 1 – Day 5）',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: _pinePrimary,
          ),
        ),
        const SizedBox(height: 8),

        // 表头段名
        Row(
          children: [
            const SizedBox(
              width: 46,
              child: Text(
                '行\\段',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
            ...['あ(a)', 'い(i)', 'う(u)', 'え(e)', 'お(o)'].map(
              (col) => Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: _pinePrimary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    col,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // 11 行清音
        ...seionRows.map((row) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 46,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: _pineLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      row.$1,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: _pinePrimary,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
                ...row.$2.map((hira) {
                  if (hira == null) {
                    return const Expanded(
                      child: SizedBox(height: 58),
                    );
                  }
                  final item = seionByHira[hira];
                  if (item == null) {
                    return const Expanded(child: SizedBox(height: 58));
                  }
                  final st = jaProg.statusOfKana(item.hira);
                  final isMastered = st == JaMasteryStatus.mastered;
                  final isLearning = st == JaMasteryStatus.learning;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _openSeionDetailSheet(item),
                        child: Container(
                          height: 58,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isMastered
                                ? AppTheme.successColor.withAlpha(24)
                                : item.isPitfall
                                    ? _pitfallBg
                                    : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isMastered
                                  ? AppTheme.successColor
                                  : isLearning
                                      ? AppTheme.warningColor
                                      : item.isPitfall
                                          ? _pitfallBorder.withAlpha(140)
                                          : Colors.grey.withAlpha(45),
                              width: isMastered || isLearning ? 1.6 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_chartScriptMode == 'both')
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        item.hira,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFFE11D48),
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        item.kata,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: _pinePrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                Text(
                                  _chartScriptMode == 'hira'
                                      ? item.hira
                                      : item.kata,
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                    color: _chartScriptMode == 'hira'
                                        ? const Color(0xFFE11D48)
                                        : _pinePrimary,
                                  ),
                                ),
                              Text(
                                '${item.romaji.split(' ').first}${item.isPitfall ? '⚠' : ''}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: item.isPitfall
                                      ? const Color(0xFFB45309)
                                      : Colors.black54,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        }),

        const SizedBox(height: 18),
        const Text(
          '二、浊音与半浊音速查（25 音 · Day 6）',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: _pinePrimary,
          ),
        ),
        const SizedBox(height: 8),

        ...data.dakuonRules.map((rule) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 46,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF436D5E).withAlpha(28),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      rule.targetRow.split(' ').first,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _pinePrimary,
                      ),
                    ),
                  ),
                ),
                ...rule.items.map((pair) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _speakJa(pair.hira),
                        child: Container(
                          height: 54,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.grey.withAlpha(45)),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  _chartScriptMode == 'both'
                                      ? '${pair.hira} ${pair.kata}'
                                      : (_chartScriptMode == 'hira'
                                          ? pair.hira
                                          : pair.kata),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: _pinePrimary,
                                  ),
                                ),
                              ),
                              Text(
                                pair.romaji,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: Colors.black54,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ===================== Tab 3: 浊音 / 半浊音 / 拗音 / 促音 / 长音 =====================

  Widget _buildDakuonYoonTab(JaKanaGuideData data) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        const Text(
          '一、浊音（20 音）与半浊音（5 音）变换规则',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15.5,
            color: _pinePrimary,
          ),
        ),
        const SizedBox(height: 8),
        ...data.dakuonRules.map((rule) {
          final isHandakuon = rule.category.contains('半');
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: isHandakuon
                              ? const Color(0xFFDB2777).withAlpha(24)
                              : _pineLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          rule.category,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: isHandakuon
                                ? const Color(0xFFDB2777)
                                : _pinePrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${rule.baseRow}  ${rule.mark}  →  ${rule.targetRow}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: rule.items
                        .map(
                          (it) => ActionChip(
                            backgroundColor: _pineLight,
                            avatar: const Icon(
                              Icons.volume_up_rounded,
                              size: 15,
                              color: _pinePrimary,
                            ),
                            label: Text(
                              '${it.hira}${it.kata} (${it.romaji})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            onPressed: () => _speakJa(it.hira),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    rule.tip,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),

        const SizedBox(height: 14),
        const Text(
          '二、拗音全表（33 音：い段 + 小ゃ/ゅ/ょ，合读成 1 拍）',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15.5,
            color: _pinePrimary,
          ),
        ),
        const SizedBox(height: 8),
        ...data.yoonRows.map((row) {
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _pinePrimary.withAlpha(20),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${row.category} · ${row.base}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: _pinePrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          row.examples,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: row.combos
                        .map(
                          (c) => Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                    horizontal: 4,
                                  ),
                                ),
                                onPressed: () => _speakJa(c.hira),
                                child: Column(
                                  children: [
                                    Text(
                                      '${c.hira} ${c.kata}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        color: _pinePrimary,
                                      ),
                                    ),
                                    Text(
                                      c.romaji,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.black54,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ),
            ),
          );
        }),

        const SizedBox(height: 14),
        const Text(
          '三、促音与长音核心规则（听懂语速与区分词义的关键）',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15.5,
            color: _pinePrimary,
          ),
        ),
        const SizedBox(height: 8),
        ...data.specialRules.map((rule) {
          // 从例词中提取日文词供点击对比朗读
          final jpSamples = RegExp(r'[\u3040-\u30FFー]{2,}')
              .allMatches(rule.examples)
              .map((m) => m.group(0)!)
              .toSet()
              .toList();
          return Card(
            margin: const EdgeInsets.only(bottom: 10),
            color: _pitfallBg,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        rule.kind,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          color: Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _pitfallBorder.withAlpha(32),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          rule.symbol,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    rule.rule,
                    style: const TextStyle(fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '对比与例词：${rule.examples}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  if (jpSamples.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: jpSamples
                          .map(
                            (w) => ActionChip(
                              backgroundColor: Colors.white,
                              avatar: const Icon(
                                Icons.volume_up_rounded,
                                size: 14,
                                color: _pinePrimary,
                              ),
                              label: Text(
                                w,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              onPressed: () => _speakJa(w),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  // ===================== Tab 4: 8 组易混辨析 & 20 题自动判分自测 =====================

  Widget _buildConfusedAndQuizTab(JaKanaGuideData data) {
    int correctCount = 0;
    for (int i = 0; i < _activeQuiz.length; i++) {
      final typed = (_quizInputs[i] ?? '').trim().toLowerCase();
      if (typed.isNotEmpty && typed == _activeQuiz[i].answer) {
        correctCount += 1;
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        const Text(
          '一、新手最易认混的 8 组假名辨析（点假名听音对比）',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: _pinePrimary,
          ),
        ),
        const SizedBox(height: 8),
        ...data.confusedGroups.map((g) {
          final kanas = g.individualKana;
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Wrap(
                        spacing: 6,
                        children: kanas
                            .map(
                              (k) => ActionChip(
                                backgroundColor: _pineLight,
                                label: Text(
                                  k,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFE11D48),
                                  ),
                                ),
                                onPressed: () => _speakJa(k),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          g.readings,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                            color: _pinePrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    g.tip,
                    style: const TextStyle(fontSize: 13, height: 1.45),
                  ),
                ],
              ),
            ),
          );
        }),

        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _pineLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _pinePrimary.withAlpha(60)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '二、打乱顺序 20 题自动判分自测',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: _pinePrimary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _pinePrimary,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '得分 $correctCount / ${_activeQuiz.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _isRandomQuiz
                    ? '当前题组：全清音随机抽取 20 题（平/片假名混合），输入罗马音即时判分'
                    : '当前题组：Excel 精选 20 道高频易错题，输入罗马音即时判分',
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        setState(() => _showQuizAnswers = !_showQuizAnswers),
                    icon: Icon(
                      _showQuizAnswers
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      size: 16,
                    ),
                    label: Text(_showQuizAnswers ? '隐藏答案' : '显示参考答案'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(
                      () => _resetQuiz(data.selfTest, isRandom: false),
                    ),
                    icon: const Icon(Icons.replay_rounded, size: 16),
                    label: const Text('重做原版20题'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _pinePrimary,
                    ),
                    onPressed: _generateRandom20,
                    icon: const Icon(Icons.shuffle_rounded, size: 16),
                    label: const Text('随机出新20题'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        ...List.generate(_activeQuiz.length, (i) {
          final q = _activeQuiz[i];
          final typed = (_quizInputs[i] ?? '').trim().toLowerCase();
          final isAnswered = typed.isNotEmpty;
          final isCorrect = isAnswered && typed == q.answer;
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 26,
                    child: Text(
                      '${q.id}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Colors.black45,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => _speakJa(q.kana),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: 50,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _pineLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        q.kana,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFE11D48),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${q.day} · ${q.hint}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 38,
                          child: TextField(
                            controller: _quizControllers[i],
                            decoration: InputDecoration(
                              hintText: '输入罗马音...',
                              isDense: true,
                              filled: true,
                              fillColor: _pineLight.withAlpha(150),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onChanged: (val) =>
                                setState(() => _quizInputs[i] = val),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: !isAnswered
                              ? Colors.grey.withAlpha(28)
                              : isCorrect
                                  ? AppTheme.successColor.withAlpha(28)
                                  : AppTheme.dangerColor.withAlpha(28),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          !isAnswered
                              ? '待作答'
                              : (isCorrect ? '✓ 正确' : '✗ 再想想'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: !isAnswered
                                ? Colors.black45
                                : isCorrect
                                    ? AppTheme.successColor
                                    : AppTheme.dangerColor,
                          ),
                        ),
                      ),
                      if (_showQuizAnswers) ...[
                        const SizedBox(height: 4),
                        Text(
                          '答案: ${q.answer}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _pinePrimary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _KanaGlyphBox extends StatelessWidget {
  final String label;
  final String glyph;
  final Color color;
  final VoidCallback onTap;

  const _KanaGlyphBox({
    required this.label,
    required this.glyph,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 112,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color.withAlpha(22),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withAlpha(90)),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              glyph,
              style: TextStyle(
                fontSize: 44,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
