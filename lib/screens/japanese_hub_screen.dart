import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/japanese_course.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/app_refresh_wrapper.dart';
import '../widgets/progress_ring.dart';
import 'cloud_sync_screen.dart';
import 'japanese_200_words_screen.dart';
import 'japanese_kana_center_screen.dart';
import 'stats_screen.dart';

/// 🌸 日语独立学习主页（底部导航第 2 栏「日语」，完全独立于英语板块，互不阻塞）
/// 包含两大专属学习板块：
/// 1. 五十音图 5 天速记与全景中心（清音46 + 6条避坑红线 + 全景图 + 浊/半浊/拗/促/长音 + 8组易混辨析 & 20题自测）
/// 2. 200 零基础必背核心词（Day 1–Day 10 专题打卡、专属日语翻卡、选词/罗马音听写、第5/10/15天防遗忘节点）
class JapaneseHubScreen extends StatefulWidget {
  const JapaneseHubScreen({super.key});

  @override
  State<JapaneseHubScreen> createState() => _JapaneseHubScreenState();
}

class _JapaneseHubScreenState extends State<JapaneseHubScreen> {
  static const Color _pinePrimary = Color(0xFF2D4F43);
  static const Color _pineAccent = Color(0xFF3E7260);
  static const Color _navyPrimary = Color(0xFF2B4162);
  static const Color _sakuraColor = Color(0xFFE11D48);

  JaKanaGuideData? _kanaData;
  Ja200CoreData? _wordsData;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCourses());
  }

  Future<void> _loadCourses() async {
    final store = AppScope.read(context);
    final results = await Future.wait<Object>([
      store.jaCourse.loadKanaGuide(),
      store.jaCourse.load200Core(),
    ]);
    if (!mounted) return;
    setState(() {
      _kanaData = results[0] as JaKanaGuideData;
      _wordsData = results[1] as Ja200CoreData;
    });
  }

  /// 独立设置日语每日学习目标（绝不影响英语的每日词数）
  Future<void> _openJaGoalDialog() async {
    final store = AppScope.read(context);
    final current = store.jaProgress.dailyGoal;
    final ctrl = TextEditingController(text: '$current');
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.tune_rounded, color: _pinePrimary),
            SizedBox(width: 8),
            Text('设置日语每日目标'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '仅作用于日语学习板块，与英语每日目标完全独立。',
              style: TextStyle(fontSize: 12.5, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: '每日日语目标词数（5 ~ 200）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [10, 20, 30, 40]
                  .map(
                    (n) => ActionChip(
                      label: Text('$n 词/天'),
                      onPressed: () => ctrl.text = '$n',
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _pinePrimary),
            onPressed: () {
              final v = int.tryParse(ctrl.text.trim());
              if (v != null && v >= 5 && v <= 200) {
                Navigator.of(ctx).pop(v);
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (chosen != null && mounted) {
      await store.setJaDailyGoal(chosen);
    }
  }

  /// 日语专属独立重置弹窗（绝不影响英语任何记录）
  Future<void> _confirmResetJapanese() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.restart_alt_rounded, color: AppTheme.warningColor),
            SizedBox(width: 8),
            Text('重置日语学习进度'),
          ],
        ),
        content: const Text(
          '仅影响日语板块，英语词库与打卡记录丝毫不受影响：\n• 「仅清零今日统计」：归零今日日语复习数与进度环。\n• 「重置 200 必背词」：清空 200 词掌握状态重新打卡。\n• 「全部重置」：同时清空五十音与 200 词进度。',
          style: TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(ctx).pop('today'),
            child: const Text('仅清零今日统计'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(ctx).pop('words'),
            child: const Text('重置 200 词'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.warningColor,
            ),
            onPressed: () => Navigator.of(ctx).pop('all'),
            child: const Text('全部重置'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    final store = AppScope.read(context);
    if (choice == 'today') {
      await store.resetJaProgress(resetTodayStatOnly: true);
    } else if (choice == 'words') {
      await store.resetJaProgress(
        resetTodayStatOnly: false,
        resetAllWords: true,
        resetAllKana: false,
      );
    } else if (choice == 'all') {
      await store.resetJaProgress(
        resetTodayStatOnly: false,
        resetAllWords: true,
        resetAllKana: true,
      );
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已重置日语学习进度（英语进度保持不变）')),
      );
    }
  }

  /// 一键把今天/当前阶段的日语词复制发给 Gemini 练日语对话
  Future<void> _copyJapaneseGeminiPrompt() async {
    final wordsData = _wordsData;
    if (wordsData == null) return;
    final store = AppScope.read(context);
    final prog = store.jaProgress;
    // 优先挑选「记忆中」或最近已学词；若刚开始学习则挑 Day 1 前 15 词
    var picked = wordsData.words
        .where((w) => prog.statusOfWord(w.id) != JaMasteryStatus.unlearned)
        .take(20)
        .toList();
    if (picked.isEmpty) {
      picked = wordsData.words.take(15).toList();
    }
    final wordLines = picked
        .map((w) =>
            '- ${w.kana}${w.kanji.isNotEmpty ? '（${w.kanji}）' : ''} [${w.romaji}]：${w.meaning}')
        .join('\n');

    final prompt = '''我是日语零基础学习者（目标 JLPT N5→N2），请用下面这些我最近在背的日语核心词，陪我做一段生活场景对话练习：
要求：
1. 每句日语都要标注平假名与罗马音，并附中文翻译；
2. 用最自然的礼貌体（です / ます形），句子简短；
3. 每次只说 1~2 句，引导我用刚学的词回复并帮我温和纠错。

本次练习词汇：
$wordLines''';

    await Clipboard.setData(ClipboardData(text: prompt));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制 ${picked.length} 个日语词的 Gemini 专属口语指令，直接粘贴到 Gemini 即可开练！'),
      ),
    );
  }

  /// 智能选取今日日语翻卡队列（优先未学习与记忆中，严格按 Day 1–10 顺序）
  void _startTodayJaFlashcards() {
    final wordsData = _wordsData;
    if (wordsData == null) return;
    final store = AppScope.read(context);
    final prog = store.jaProgress;
    final goal = prog.dailyGoal;

    final unmastered = wordsData.words
        .where((w) => prog.statusOfWord(w.id) != JaMasteryStatus.mastered)
        .take(goal)
        .toList();
    final queue =
        unmastered.isNotEmpty ? unmastered : wordsData.words.take(goal).toList();

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => JapaneseWordFlashcardScreen(
          title: '今日日语必背翻卡',
          words: queue,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final prog = store.jaProgress;
    final today = store.jaTodayStat;
    final goal = prog.dailyGoal;
    final goalProgress = goal > 0 ? today.reviewedCount / goal : 0.0;
    final syncConfigured = store.syncConfig.isConfigured;

    final kanaData = _kanaData;
    final wordsData = _wordsData;

    final masteredKana = kanaData == null
        ? prog.masteredKanaCount
        : kanaData.seion
            .where((k) => prog.statusOfKana(k.hira) == JaMasteryStatus.mastered)
            .length;
    final learningKana = kanaData == null
        ? prog.learningKanaCount
        : kanaData.seion
            .where((k) => prog.statusOfKana(k.hira) == JaMasteryStatus.learning)
            .length;

    final masteredWords = wordsData == null
        ? prog.masteredWordCount
        : wordsData.words
            .where((w) => prog.statusOfWord(w.id) == JaMasteryStatus.mastered)
            .length;
    final learningWords = wordsData == null
        ? prog.learningWordCount
        : wordsData.words
            .where((w) => prog.statusOfWord(w.id) == JaMasteryStatus.learning)
            .length;
    final unlearnedWords = (200 - masteredWords - learningWords).clamp(0, 200);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.asset(
                'assets/images/memora_logo.png',
                width: 32,
                height: 32,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Memora',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: syncConfigured ? '立即同步或配置多设备同步' : '配置多设备云端同步',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CloudSyncScreen(),
                ),
              );
            },
            icon: store.isSyncing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    syncConfigured
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_sync_outlined,
                    color: syncConfigured ? AppTheme.successColor : null,
                  ),
          ),
          IconButton(
            tooltip: '学习统计与全局设置',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const StatsScreen(),
                ),
              );
            },
            icon: const Icon(Icons.insights_rounded),
          ),
          Container(
            margin: const EdgeInsets.only(right: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppTheme.warningColor.withAlpha(32),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.local_fire_department_rounded,
                  color: AppTheme.warningColor,
                  size: 16,
                ),
                const SizedBox(width: 3),
                Text(
                  '${store.jaCurrentStreak} 天',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: AppTheme.warningColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadCourses();
          if (context.mounted) {
            await triggerAppPullRefresh(context);
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
          children: [
            // 日语学习频道标题栏（保持原图样式）
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _pinePrimary,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'あ',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    '日语学习',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: _sakuraColor.withAlpha(24),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      '零基础 → N2',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _sakuraColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ---- 1. 日语专属 Hero 进度卡（和风青黛渐变，完全独立于英语） ----
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_pinePrimary, _pineAccent],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: _pinePrimary.withAlpha(65),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '日语独立学习计划',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: _openJaGoalDialog,
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    '今日已练 ${today.reviewedCount} / 目标 $goal 词 · 正确率 ${(today.accuracy * 100).round()}%',
                                    style: TextStyle(
                                      color: Colors.white.withAlpha(230),
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.edit_rounded,
                                  size: 13,
                                  color: Colors.white.withAlpha(220),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _HeroBadge('清音 $masteredKana/46'),
                            _HeroBadge('必背词 $masteredWords/200'),
                            GestureDetector(
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const StatsScreen(),
                                  ),
                                );
                              },
                              child: _HeroBadge(
                                '🔊 ${store.settings.japaneseVoice.label.split(' · ').first}',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: _startTodayJaFlashcards,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: _pinePrimary,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 10,
                                ),
                              ),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text(
                                '开始日语翻卡',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _confirmResetJapanese,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor: Colors.white.withAlpha(26),
                                side: BorderSide(
                                  color: Colors.white.withAlpha(140),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 10,
                                ),
                              ),
                              icon: const Icon(
                                Icons.restart_alt_rounded,
                                size: 17,
                              ),
                              label: const Text(
                                '重置',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  GestureDetector(
                    onTap: _openJaGoalDialog,
                    child: ProgressRing(
                      progress: goalProgress,
                      size: 84,
                      strokeWidth: 8,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${(goalProgress.clamp(0.0, 1.0) * 100).round()}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 17,
                            ),
                          ),
                          Text(
                            '$goal 词/天',
                            style: TextStyle(
                              color: Colors.white.withAlpha(220),
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // ---- 2. 词组一：五十音图全套学习中心 ----
            const _SectionTitle(
              icon: Icons.grid_view_rounded,
              title: '词组一 · 五十音图 5 天速记与全景中心',
              subtitle: '清音46 · 6条避坑红线 · 浊/半浊/拗/促/长音 · 易混辨析 & 20题自测',
              color: _pinePrimary,
            ),
            const SizedBox(height: 10),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: _pinePrimary.withAlpha(55)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEDF4F0),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            '五十',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: _pinePrimary,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '五十音图全套速记与打卡',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '清音已掌握 $masteredKana/46 · 记忆中 $learningKana · 未学 ${46 - masteredKana - learningKana}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _pinePrimary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                          ),
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    const JapaneseKanaCenterScreen(),
                              ),
                            );
                          },
                          child: const Text('进入学习'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: masteredKana / 46,
                        minHeight: 7,
                        backgroundColor: const Color(0xFFEDF4F0),
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(_pinePrimary),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // 4 个直达子功能快捷入口
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 2.85,
                      children: [
                        _QuickTile(
                          icon: Icons.calendar_view_day_rounded,
                          title: '5天清音速记',
                          subtitle: '46音字源+6红线',
                          color: _pinePrimary,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const JapaneseKanaCenterScreen(
                                initialTabIndex: 0,
                              ),
                            ),
                          ),
                        ),
                        _QuickTile(
                          icon: Icons.table_chart_rounded,
                          title: '五十音全景图',
                          subtitle: '清音46+浊音25点读',
                          color: const Color(0xFF0F766E),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const JapaneseKanaCenterScreen(
                                initialTabIndex: 1,
                              ),
                            ),
                          ),
                        ),
                        _QuickTile(
                          icon: Icons.graphic_eq_rounded,
                          title: '浊音·拗音·促音',
                          subtitle: 'Day 6–7 进阶发音',
                          color: const Color(0xFFB45309),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const JapaneseKanaCenterScreen(
                                initialTabIndex: 2,
                              ),
                            ),
                          ),
                        ),
                        _QuickTile(
                          icon: Icons.fact_check_rounded,
                          title: '易混辨析 & 自测',
                          subtitle: '8组易混+20题判分',
                          color: _sakuraColor,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const JapaneseKanaCenterScreen(
                                initialTabIndex: 3,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // ---- 3. 词组二：200 零基础必背核心词（Day 1–Day 10） ----
            const _SectionTitle(
              icon: Icons.menu_book_rounded,
              title: '词组二 · 200 零基础必背核心词（Day 1 – 10）',
              subtitle: '每天 20 词专题通关 · 支持罗马音/假名双输入听写',
              color: _navyPrimary,
            ),
            const SizedBox(height: 10),
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: _navyPrimary.withAlpha(55)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEEF3F8),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            '200',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: _navyPrimary,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '日语零基础 → N2 必背 200 词',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '已掌握 $masteredWords · 记忆中 $learningWords · 未学习 $unlearnedWords  (${(masteredWords / 200 * 100).toStringAsFixed(1)}%)',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: LinearProgressIndicator(
                        value: masteredWords / 200,
                        minHeight: 7,
                        backgroundColor: const Color(0xFFEEF3F8),
                        valueColor:
                            const AlwaysStoppedAnimation<Color>(_navyPrimary),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: _navyPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const Japanese200WordsScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.list_alt_rounded, size: 17),
                            label: const Text('200词总表'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                            onPressed: wordsData == null
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => JapaneseWordQuizScreen(
                                          title: '200 词选词快测',
                                          words: wordsData.words,
                                          allPool: wordsData.words,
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
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                            onPressed: wordsData == null
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => JapaneseWordQuizScreen(
                                          title: '罗马音 / 假名听写',
                                          words: wordsData.words,
                                          allPool: wordsData.words,
                                          mode: JaQuizMode.dictation,
                                        ),
                                      ),
                                    );
                                  },
                            icon: const Icon(Icons.keyboard_rounded, size: 17),
                            label: const Text('听写特训'),
                          ),
                        ),
                      ],
                    ),

                    if (wordsData != null) ...[
                      const SizedBox(height: 14),
                      const Text(
                        '每日专题打卡地图（点击任意一天直达词表或翻卡）',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _navyPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...wordsData.dayTopics.map((d) {
                        final dayWords = wordsData.words
                            .where((w) => w.day == d.day)
                            .toList();
                        final done = dayWords
                            .where((w) =>
                                prog.statusOfWord(w.id) ==
                                JaMasteryStatus.mastered)
                            .length;
                        final learning = dayWords
                            .where((w) =>
                                prog.statusOfWord(w.id) ==
                                JaMasteryStatus.learning)
                            .length;
                        final pct =
                            dayWords.isEmpty ? 0.0 : done / dayWords.length;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: pct >= 1.0
                                  ? AppTheme.successColor.withAlpha(120)
                                  : Colors.grey.withAlpha(35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 48,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: pct >= 1.0
                                      ? AppTheme.successColor
                                      : _navyPrimary,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  d.day,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.topic,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(99),
                                            child: LinearProgressIndicator(
                                              value: pct,
                                              minHeight: 5,
                                              backgroundColor:
                                                  Colors.grey.withAlpha(38),
                                              valueColor:
                                                  AlwaysStoppedAnimation<Color>(
                                                pct >= 1.0
                                                    ? AppTheme.successColor
                                                    : _navyPrimary,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '$done/${dayWords.length}${learning > 0 ? ' (记$learning)' : ''}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.black54,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: '查看 ${d.day} 词表',
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => Japanese200WordsScreen(
                                        initialDayFilter: d.day,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.list_rounded,
                                  size: 20,
                                  color: _navyPrimary,
                                ),
                              ),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          JapaneseWordFlashcardScreen(
                                        title: '${d.day} · ${d.topic}',
                                        words: dayWords,
                                      ),
                                    ),
                                  );
                                },
                                child: const Text(
                                  '背词',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 18),

            // ---- 4. 防遗忘复习节点与 Gemini 联动 ----
            if (wordsData != null) ...[
              const _SectionTitle(
                icon: Icons.auto_awesome_rounded,
                title: '防遗忘复习节点 & Gemini 日语联动',
                subtitle: '严格配合第 5 天 / 第 10 天 / 第 15 天回炉验收',
                color: _sakuraColor,
              ),
              const SizedBox(height: 10),
              ...wordsData.reviewNodes.asMap().entries.map((entry) {
                final idx = entry.key;
                final node = entry.value;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: _sakuraColor.withAlpha(24),
                      foregroundColor: _sakuraColor,
                      child: Text(
                        idx == 0 ? 'D5' : (idx == 1 ? 'D10' : 'D15'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    title: Text(
                      node.milestone,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      node.advice,
                      style: const TextStyle(fontSize: 12, height: 1.4),
                    ),
                    trailing: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () {
                        List<JaCoreWord> targetWords;
                        String quizTitle;
                        if (idx == 0) {
                          targetWords = wordsData.words.take(100).toList();
                          quizTitle = '第5天 · 清音100词小测';
                        } else if (idx == 1) {
                          targetWords = wordsData.words;
                          quizTitle = '第10天 · 200词综合验收';
                        } else {
                          targetWords = wordsData.words
                              .where((w) =>
                                  prog.statusOfWord(w.id) !=
                                  JaMasteryStatus.mastered)
                              .toList();
                          if (targetWords.isEmpty) {
                            targetWords = wordsData.words;
                          }
                          quizTitle = '第15天 · 未掌握词回炉清零';
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => JapaneseWordQuizScreen(
                              title: quizTitle,
                              words: targetWords,
                              allPool: wordsData.words,
                              mode: idx == 2
                                  ? JaQuizMode.dictation
                                  : JaQuizMode.choice,
                            ),
                          ),
                        );
                      },
                      child: const Text(
                        '去验收',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                );
              }),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _sakuraColor,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _copyJapaneseGeminiPrompt,
                  icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                  label: const Text(
                    '一键发给 Gemini 练日语对话（含平假名与罗马音）',
                    style: TextStyle(fontWeight: FontWeight.w800),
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

class _HeroBadge extends StatelessWidget {
  final String text;
  const _HeroBadge(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(34),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  const _SectionTitle({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15.5,
                  color: color,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11.5, color: Colors.black54),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _QuickTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(13),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: color.withAlpha(18),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: color.withAlpha(55)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: color,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Colors.black54,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
