import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/japanese_beginner_data.dart';
import '../models/ai_config.dart';
import '../models/vocab_card.dart';
import '../services/native_bridge_channel.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 🌸 日语零基础入门道场（五十音图点读助记 + 分行闯关测验 + 发音助词速成 + 生存 50 句）
class JapaneseBeginnerScreen extends StatefulWidget {
  const JapaneseBeginnerScreen({super.key});

  @override
  State<JapaneseBeginnerScreen> createState() => _JapaneseBeginnerScreenState();
}

class _JapaneseBeginnerScreenState extends State<JapaneseBeginnerScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  // Tab 1 五十音图状态
  String _kanaGroup = 'seion'; // seion | dakuon | yoon
  String _scriptMode = 'both'; // both | hira | kata

  // Tab 2 闯关测验状态
  final Set<String> _selectedRows = {'あ行', 'か行'};
  String _quizMode = 'listen'; // listen | hira2kata | kana2romaji
  final Random _rng = Random();
  List<KanaItem> _quizQuestions = [];
  int _quizIndex = 0;
  int _quizScore = 0;
  List<KanaItem> _quizOptions = [];
  String? _quizFeedback;
  bool _quizAnswered = false;
  bool _quizCorrect = false;
  bool _quizFinished = false;

  // Tab 4 生存 50 句筛选
  String _phraseCategory = '全部';

  static const _seionRows = [
    'あ行',
    'か行',
    'さ行',
    'た行',
    'な行',
    'は行',
    'ま行',
    'や行',
    'ら行',
    'わ行',
    '拨音',
  ];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  void _speakJa(String text) {
    AppScope.read(context).speakText(text, locale: 'ja-JP');
  }

  void _openKanaDetail(KanaItem item) {
    _speakJa(item.hiragana);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final store = AppScope.of(ctx);
        final cs = Theme.of(ctx).colorScheme;
        final mastered = store.masteredKana.contains(item.hiragana);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _BigKanaBox(
                    label: '平假名',
                    kana: item.hiragana,
                    color: const Color(0xFFEC4899),
                    onTap: () => _speakJa(item.hiragana),
                  ),
                  const SizedBox(width: 16),
                  _BigKanaBox(
                    label: '片假名',
                    kana: item.katakana,
                    color: cs.primary,
                    onTap: () => _speakJa(item.hiragana),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cs.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '罗马音：${item.romaji}  ·  字源：${item.origin}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSecondaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: '再读一遍',
                    onPressed: () => _speakJa(item.hiragana),
                    icon: const Icon(Icons.volume_up_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withAlpha(24),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lightbulb_rounded,
                      color: AppTheme.warningColor,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.mnemonic,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                color: cs.surfaceContainerLow,
                child: ListTile(
                  dense: true,
                  title: Text(
                    '例词：${item.sampleWord} (${item.sampleReading})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text('中文：${item.sampleMeaning}'),
                  trailing: IconButton(
                    icon: const Icon(Icons.volume_up_rounded),
                    onPressed: () => _speakJa(item.sampleWord),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => store.toggleMasteredKana(item.hiragana),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        mastered ? AppTheme.successColor : const Color(0xFFEC4899),
                  ),
                  icon: Icon(
                    mastered
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                  ),
                  label: Text(mastered ? '已掌握（点击可取消打卡）' : '点亮「我已记住这个假名」'),
                ),
              ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _startKanaQuiz() {
    final pool = JapaneseBeginnerData.seionList
        .where((k) => _selectedRows.contains(k.rowName))
        .toList();
    if (pool.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请至少勾选包含 4 个以上假名的行再开始测验')),
      );
      return;
    }

    final qs = <KanaItem>[];
    for (int i = 0; i < 10; i++) {
      qs.add(pool[_rng.nextInt(pool.length)]);
    }
    setState(() {
      _quizQuestions = qs;
      _quizIndex = 0;
      _quizScore = 0;
      _quizFinished = false;
      _prepareQuizStep(pool);
    });
  }

  void _prepareQuizStep(List<KanaItem> pool) {
    final target = _quizQuestions[_quizIndex];
    final opts = <KanaItem>[target];
    final candidates = List<KanaItem>.from(pool)..shuffle(_rng);
    for (final c in candidates) {
      if (opts.length >= 4) break;
      if (!opts.any((e) => e.hiragana == c.hiragana)) {
        opts.add(c);
      }
    }
    opts.shuffle(_rng);
    _quizOptions = opts;
    _quizAnswered = false;
    _quizFeedback = null;
    if (_quizMode == 'listen') {
      Future.delayed(const Duration(milliseconds: 180), () {
        if (mounted) _speakJa(target.hiragana);
      });
    }
  }

  void _answerQuiz(KanaItem picked) {
    if (_quizAnswered) return;
    final target = _quizQuestions[_quizIndex];
    final ok = picked.hiragana == target.hiragana;
    _speakJa(target.hiragana);
    setState(() {
      _quizAnswered = true;
      _quizCorrect = ok;
      if (ok) {
        _quizScore += 1;
        _quizFeedback =
            '答对啦！${target.hiragana} / ${target.katakana} (${target.romaji})';
      } else {
        _quizFeedback =
            '正确答案是 ${target.hiragana} / ${target.katakana} (${target.romaji}) · 助记：${target.mnemonic}';
      }
    });
  }

  void _nextQuizQuestion() {
    if (_quizIndex + 1 >= _quizQuestions.length) {
      setState(() => _quizFinished = true);
      return;
    }
    final pool = JapaneseBeginnerData.seionList
        .where((k) => _selectedRows.contains(k.rowName))
        .toList();
    setState(() {
      _quizIndex += 1;
      _prepareQuizStep(pool);
    });
  }

  Future<void> _importAllSurvivalPhrases() async {
    final store = AppScope.read(context);
    final items = JapaneseBeginnerData.survivalPhrases
        .map(
          (p) => AiGeneratedCardItem(
            word: p.japanese,
            phonetic: '${p.reading} · ${p.romaji}',
            partOfSpeech: p.category,
            meaning: p.chinese,
            note: '日语零基础高频生存句',
          ),
        )
        .toList();
    final res = await store.importAiCards(
      items: items,
      newDeckName: '日语零基础生存 50 句',
      newDeckDescription: '打招呼、自我介绍、点餐、交通购物与高频实用日语 50 句',
      language: DeckLanguage.japanese,
      colorValue: 0xFFEC4899,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已一键创建《${res.deck.name}》并导入 ${res.addedCount} 句，可在「词库」页随时翻卡复习！',
          ),
        ),
      );
    }
  }

  Future<void> _sendSurvivalToGemini() async {
    final list = _phraseCategory == '全部'
        ? JapaneseBeginnerData.survivalPhrases.take(15).toList()
        : JapaneseBeginnerData.survivalPhrases
            .where((p) => p.category == _phraseCategory)
            .toList();
    final buf = StringBuffer();
    buf.writeln('【Memora 日语零基础情景实战 · $_phraseCategory】');
    buf.writeln(
      '我是日语零基础新手，正在练习以下高频生存口语。请你当我的温柔日语外教，用极简慢速日语和我角色扮演对话（每句都附平假名、罗马音和中文翻译），每次引导我说出下面 1 句并温柔鼓励纠错：',
    );
    for (int i = 0; i < list.length; i++) {
      final p = list[i];
      buf.writeln('${i + 1}. ${p.japanese} (${p.romaji}) — ${p.chinese}');
    }
    await Clipboard.setData(ClipboardData(text: buf.toString().trim()));
    final opened = await NativeBridgeChannel.openOfficialGeminiApp();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          opened
              ? '已复制 ${list.length} 句日语实战指令并唤起 Gemini，粘贴即可开聊！'
              : '已复制 ${list.length} 句日语实战指令，切到 Gemini 粘贴即可开聊！',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🌸 日语零基础入门道场'),
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: '五十音图'),
            Tab(text: '闯关测验'),
            Tab(text: '发音 & 助词'),
            Tab(text: '生存 50 句'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          _buildKanaChartTab(context),
          _buildQuizTab(context),
          _buildRulesAndParticlesTab(context),
          _buildSurvivalPhrasesTab(context),
        ],
      ),
    );
  }

  Widget _buildKanaChartTab(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final masteredSet = store.masteredKana;
    final seionMastered = JapaneseBeginnerData.seionList
        .where((k) => masteredSet.contains(k.hiragana))
        .length;

    final int crossAxisCount = _kanaGroup == 'yoon' ? 3 : 5;
    final List<KanaItem?> cells = _kanaGroup == 'seion'
        ? JapaneseBeginnerData.seionGrid
        : (_kanaGroup == 'dakuon'
            ? JapaneseBeginnerData.dakuonList
            : JapaneseBeginnerData.yoonList);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // 顶部清音掌握进度卡
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFEC4899), Color(0xFFF43F5E)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '五十音核心清音掌握进度',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    '$seionMastered / 46',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: seionMastered / 46,
                  minHeight: 7,
                  backgroundColor: Colors.white.withAlpha(65),
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '轻点任意假名格子：立即标准发音 + 弹出谐音助记卡与打卡点亮！',
                style: TextStyle(
                  color: Colors.white.withAlpha(235),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 分组与假名切换胶囊
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pill('清音 (46)', _kanaGroup == 'seion',
                () => setState(() => _kanaGroup = 'seion')),
            _pill('浊音/半浊音 (25)', _kanaGroup == 'dakuon',
                () => setState(() => _kanaGroup = 'dakuon')),
            _pill('拗音 (33)', _kanaGroup == 'yoon',
                () => setState(() => _kanaGroup = 'yoon')),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pill('平+片双显', _scriptMode == 'both',
                () => setState(() => _scriptMode = 'both')),
            _pill('仅平假名', _scriptMode == 'hira',
                () => setState(() => _scriptMode = 'hira')),
            _pill('仅片假名', _scriptMode == 'kata',
                () => setState(() => _scriptMode = 'kata')),
          ],
        ),
        const SizedBox(height: 12),

        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 680;
            final ratio = _kanaGroup == 'yoon'
                ? (isWide ? 2.2 : 1.35)
                : (isWide ? 1.85 : 0.95);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: ratio,
              ),
              itemCount: cells.length,
          itemBuilder: (_, idx) {
            final item = cells[idx];
            if (item == null) {
              return const SizedBox.shrink();
            }
            final isDone = masteredSet.contains(item.hiragana);
            return Material(
              color: isDone
                  ? AppTheme.successColor.withAlpha(24)
                  : cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _openKanaDetail(item),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDone
                          ? AppTheme.successColor
                          : cs.outlineVariant.withAlpha(140),
                      width: isDone ? 1.4 : 1,
                    ),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: Stack(
                    children: [
                      Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_scriptMode == 'both')
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text(
                                    item.hiragana,
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    item.katakana,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: cs.primary,
                                    ),
                                  ),
                                ],
                              )
                            else
                              Text(
                                _scriptMode == 'hira'
                                    ? item.hiragana
                                    : item.katakana,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              item.romaji,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isDone)
                        const Positioned(
                          top: 2,
                          right: 2,
                          child: Icon(
                            Icons.check_circle_rounded,
                            size: 13,
                            color: AppTheme.successColor,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
            );
          },
        ),
      ],
    );
  }

  Widget _buildQuizTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (_quizQuestions.isEmpty || _quizFinished) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          if (_quizFinished) ...[
            Card(
              color: AppTheme.successColor.withAlpha(24),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    const Icon(
                      Icons.emoji_events_rounded,
                      size: 48,
                      color: AppTheme.warningColor,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '本轮得分：$_quizScore / ${_quizQuestions.length}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _quizScore >= 9
                          ? '太强了！这一批假名已经形成肌肉记忆，可以勾选下一行继续闯关！'
                          : '很棒的开始！再刷一轮就能彻底记牢这几行假名。',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          const Text(
            '第 1 步：选择测验模式',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pill('🔊 听音选假名（最推荐）', _quizMode == 'listen',
                  () => setState(() => _quizMode = 'listen')),
              _pill('平假名 ↔ 片假名', _quizMode == 'hira2kata',
                  () => setState(() => _quizMode = 'hira2kata')),
              _pill('看假名选罗马音', _quizMode == 'kana2romaji',
                  () => setState(() => _quizMode = 'kana2romaji')),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '第 2 步：勾选要测的行（学几行测几行）',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    if (_selectedRows.length == _seionRows.length) {
                      _selectedRows
                        ..clear()
                        ..addAll(const ['あ行', 'か行']);
                    } else {
                      _selectedRows.addAll(_seionRows);
                    }
                  });
                },
                child: Text(
                  _selectedRows.length == _seionRows.length ? '只选前2行' : '全选46音',
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _seionRows.map((row) {
              final selected = _selectedRows.contains(row);
              return _pill(row, selected, () {
                setState(() {
                  if (selected) {
                    _selectedRows.remove(row);
                  } else {
                    _selectedRows.add(row);
                  }
                });
              });
            }).toList(),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _startKanaQuiz,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: const Color(0xFFEC4899),
            ),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text(
              '开始 10 题闯关测验',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ],
      );
    }

    final target = _quizQuestions[_quizIndex];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (_quizIndex + 1) / _quizQuestions.length,
                    minHeight: 7,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${_quizIndex + 1} / ${_quizQuestions.length} · 得分 $_quizScore',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              child: Column(
                children: [
                  if (_quizMode == 'listen') ...[
                    FilledButton.tonalIcon(
                      onPressed: () => _speakJa(target.hiragana),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 14,
                        ),
                      ),
                      icon: const Icon(Icons.volume_up_rounded, size: 28),
                      label: const Text(
                        '点击播放发音，选出对应假名',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ] else ...[
                    Text(
                      target.hiragana,
                      style: const TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _quizMode == 'hira2kata'
                          ? '请选出对应的【片假名】'
                          : '请选出对应的【罗马音】',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.0,
            children: _quizOptions.map((opt) {
              final isTarget = opt.hiragana == target.hiragana;
              Color? bg;
              if (_quizAnswered && isTarget) {
                bg = AppTheme.successColor.withAlpha(42);
              }
              final display = _quizMode == 'hira2kata'
                  ? opt.katakana
                  : (_quizMode == 'kana2romaji'
                      ? opt.romaji
                      : '${opt.hiragana} / ${opt.katakana}');
              return Card(
                color: bg,
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _answerQuiz(opt),
                  child: Center(
                    child: Text(
                      display,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          if (_quizFeedback != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: (_quizCorrect
                        ? AppTheme.successColor
                        : AppTheme.dangerColor)
                    .withAlpha(24),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _quizFeedback!,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _quizCorrect
                      ? AppTheme.successColor
                      : AppTheme.dangerColor,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _nextQuizQuestion,
                child: Text(
                  _quizIndex + 1 >= _quizQuestions.length ? '查看成绩' : '下一题',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRulesAndParticlesTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Card(
          color: cs.primaryContainer.withAlpha(90),
          child: const Padding(
            padding: EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🌸 日语零基础 4 阶段通关路线',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                SizedBox(height: 6),
                Text(
                  '第 1 周：点读五十音图 + 分行闯关测验，点亮 46 清音\n'
                  '第 2 周：3 分钟看懂下方发音规则与 6 大助词 + 刷生存 50 句\n'
                  '第 3 周起：每天背 10–20 个《日语常用核心词汇》自动更新\n'
                  '每天 5 分钟：点「一键发给 Gemini 练」和日语外教慢速对话！',
                  style: TextStyle(fontSize: 12, height: 1.6),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          '一、3 大特殊发音法则（必看）',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 8),
        ...JapaneseBeginnerData.pronunciationRules
            .map((t) => _buildTipCard(context, t, const Color(0xFFEC4899))),
        const SizedBox(height: 16),
        const Text(
          '二、6 大核心助词极简口诀（看懂 80% 简单句）',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
        ),
        const SizedBox(height: 8),
        ...JapaneseBeginnerData.coreParticles
            .map((t) => _buildTipCard(context, t, cs.primary)),
      ],
    );
  }

  Widget _buildTipCard(
    BuildContext context,
    JapaneseGrammarTip tip,
    Color accent,
  ) {
    final cs = Theme.of(context).colorScheme;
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: accent.withAlpha(28),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    tip.badge,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tip.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              tip.rule,
              style: TextStyle(
                fontSize: 13,
                color: cs.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tip.exampleJa,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${tip.exampleReading} · ${tip.exampleZh}',
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '朗读示范',
                    icon: const Icon(Icons.volume_up_rounded, size: 20),
                    onPressed: () => _speakJa(tip.exampleJa),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSurvivalPhrasesTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const categories = ['全部', '日常问候', '自我介绍', '美食点餐', '交通购物', '高频实用'];
    final list = _phraseCategory == '全部'
        ? JapaneseBeginnerData.survivalPhrases
        : JapaneseBeginnerData.survivalPhrases
            .where((p) => p.category == _phraseCategory)
            .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _importAllSurvivalPhrases,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFEC4899),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
                icon: const Icon(Icons.library_add_rounded, size: 17),
                label: const Text(
                  '一键建库背 50 句',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: _sendSurvivalToGemini,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                ),
                icon: const Icon(Icons.rocket_launch_rounded, size: 17),
                label: const Text(
                  '发给 Gemini 练口语',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: categories
                .map(
                  (c) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _pill(
                      c,
                      _phraseCategory == c,
                      () => setState(() => _phraseCategory = c),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(height: 12),
        ...list.map(
          (p) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              title: Text(
                p.japanese,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 2),
                  Text(
                    '${p.reading}  (${p.romaji})',
                    style: TextStyle(fontSize: 12, color: cs.primary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    p.chinese,
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              trailing: IconButton(
                tooltip: '标准日语朗读',
                icon: const Icon(Icons.volume_up_rounded),
                onPressed: () => _speakJa(p.japanese),
              ),
              onTap: () => _speakJa(p.japanese),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pill(String label, bool selected, VoidCallback onTap) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? const Color(0xFFEC4899).withAlpha(32) : cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? const Color(0xFFEC4899) : cs.outlineVariant,
            ),
          ),
          child: Text(
            label,
            softWrap: false,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? const Color(0xFFDB2777) : cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _BigKanaBox extends StatelessWidget {
  final String label;
  final String kana;
  final Color color;
  final VoidCallback onTap;

  const _BigKanaBox({
    required this.label,
    required this.kana,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withAlpha(22),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: 112,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withAlpha(90)),
          ),
          child: Column(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                kana,
                style: TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
