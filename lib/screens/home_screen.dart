import 'package:flutter/material.dart';

import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_deck_generator_sheet.dart';
import '../widgets/daily_count_dialog.dart';
import '../widgets/deck_form_dialog.dart';
import '../widgets/gemini_bridge_sheet.dart';
import '../widgets/import_export_sheet.dart';
import '../widgets/progress_ring.dart';
import 'choice_quiz_screen.dart';
import 'cloud_sync_screen.dart';
import 'deck_detail_screen.dart';
import 'decks_screen.dart';
import 'flashcard_study_screen.dart';
import 'japanese_beginner_screen.dart';
import 'notebook_screen.dart';
import 'spelling_quiz_screen.dart';
import 'stats_screen.dart';

/// 学习首页（V5.0.0）：今日学习主卡片 + 红底「巩固实战营」（仅考已学词）+ 今日每日更新计划（右上角 + 集成词库）+ 底部「我的词库」集成按钮
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Future<void> _openDailyGoalPicker() async {
    final store = AppScope.read(context);
    final res = await showDailyCountDialog(
      context,
      title: '设置每天学习单词数量',
      subtitle: '可自由输入 1–500 之间的任意数量，立即同步调整今日目标与全部每日更新词库的当批词数。',
      initialValue: store.settings.dailyGoal,
      minValue: 1,
      maxValue: 500,
      showSyncPoolsOption: true,
    );
    if (res != null && mounted) {
      await store.updateDailyLearningCount(
        res.count,
        syncToAutoUpdateDecks: res.syncToAutoUpdateDecks,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已将每天学习数量实时同步为 ${res.count} 词')),
        );
      }
    }
  }

  void _openDecksPage() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const DecksScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final today = store.todayStat;
    final dailyGoal = store.settings.dailyGoal;
    final goalProgress = dailyGoal > 0 ? today.reviewedCount / dailyGoal : 0.0;
    final dueTotal = store.totalDueCount;
    final learnedTotal = store.totalLearnedCount;
    final notebookTotal = store.notebookCards.length;
    final syncConfigured = store.syncConfig.isConfigured;

    final dailyPlanDecks = store.decks
        .where((d) => d.hasWordPool && d.dailyAutoUpdate)
        .toList();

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
                  '${store.currentStreak} 天',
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
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
        children: [
          // 每日自动更新横幅通知
          if (store.dailyUpdateBanner != null) ...[
            Card(
              color: AppTheme.successColor.withAlpha(28),
              child: ListTile(
                leading: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppTheme.successColor,
                ),
                title: Text(
                  store.dailyUpdateBanner!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: store.dismissDailyUpdateBanner,
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          // ---- 今日学习主视觉 Hero 卡片 ----
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF4F46E5).withAlpha(65),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dueTotal > 0 ? '今日待复习 $dueTotal 张' : '今日任务已全部清空',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: _openDailyGoalPicker,
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  '已复习 ${today.reviewedCount} / 目标 $dailyGoal 词 · 正确率 ${(today.accuracy * 100).round()}%',
                                  style: TextStyle(
                                    color: Colors.white.withAlpha(225),
                                    fontSize: 13,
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
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const FlashcardStudyScreen(
                                title: '全库智能复习',
                              ),
                            ),
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF4F46E5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          dueTotal > 0 ? '开始智能翻卡' : '巩固复习',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: _openDailyGoalPicker,
                  child: ProgressRing(
                    progress: goalProgress,
                    size: 86,
                    strokeWidth: 8,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(goalProgress.clamp(0.0, 1.0) * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        Text(
                          '$dailyGoal 词/天',
                          style: TextStyle(
                            color: Colors.white.withAlpha(220),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ---- V5.0 红底醒目合体板块：「🔥 巩固实战营」（选词快测 + 拼写听写 + 错题生词，严格联动已学词！）----
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFDF1F44),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFDF1F44).withAlpha(65),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.local_fire_department_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        '巩固实战营',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(42),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        learnedTotal > 0
                            ? '仅考已学 $learnedTotal 词'
                            : '先背词后解锁',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '严格联动下方每日更新计划 · 绝不出现未学过的生词',
                  style: TextStyle(
                    color: Colors.white.withAlpha(220),
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _RedCampActionTile(
                        icon: Icons.quiz_rounded,
                        title: '选词快测',
                        subtitle: '已学词四选一',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ChoiceQuizScreen(
                                title: '已学词选词快测',
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _RedCampActionTile(
                        icon: Icons.keyboard_rounded,
                        title: '拼写听写',
                        subtitle: '已学词分段拼写',
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SpellingQuizScreen(
                                title: '已学词拼写听写',
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _RedCampActionTile(
                        icon: Icons.bookmarks_rounded,
                        title: '错题生词',
                        subtitle: '当前 $notebookTotal 词',
                        badgeCount: notebookTotal,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const NotebookScreen(),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ---- 今日每日自动更新计划 + 右上角「+」小加号（快速管词库/加词库）----
          if (dailyPlanDecks.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '今日每日更新计划',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: () => showGeminiBridgeSheet(context),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                  label: const Text('联动', style: TextStyle(fontSize: 12)),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  onPressed: _openDailyGoalPicker,
                  icon: const Icon(Icons.tune_rounded, size: 15),
                  label: Text(
                    '每日 $dailyGoal 词',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                // V5.0 右上角更新旁的「+」小加号：一键管理全部词库 / 新增词库 / AI 生成词库
                PopupMenuButton<String>(
                  tooltip: '词库快捷菜单（管理 / 新增 / AI生成）',
                  onSelected: (action) {
                    if (action == 'manage') {
                      _openDecksPage();
                    } else if (action == 'new_deck') {
                      showDeckFormDialog(context);
                    } else if (action == 'ai_deck') {
                      showAiDeckGeneratorSheet(context);
                    } else if (action == 'import_gemini') {
                      quickImportFromGeminiText(context);
                    } else if (action == 'io') {
                      showImportExportSheet(context);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'manage',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.library_books_rounded, size: 20),
                        title: Text('进入全部词库管理'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'new_deck',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.create_new_folder_outlined, size: 20),
                        title: Text('新建自定义词库'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'ai_deck',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.auto_awesome_rounded, size: 20),
                        title: Text('AI 一键生成词库'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'import_gemini',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.content_paste_go_rounded, size: 20),
                        title: Text('从 Gemini 剪贴板吸词'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'io',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.import_export_rounded, size: 20),
                        title: Text('批量导入 / 导出 CSV·JSON'),
                      ),
                    ),
                  ],
                  child: Container(
                    width: 30,
                    height: 30,
                    margin: const EdgeInsets.only(left: 4),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      size: 20,
                      color: cs.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...dailyPlanDecks.map((deck) => _DailyPlanCard(deck: deck)),
          ],

          const SizedBox(height: 14),

          // ---- V5.0 学习页最下方：词库管理集成卡片按钮（替代原底部词库 Tab）----
          Card(
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.outlineVariant.withAlpha(140)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _openDecksPage,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: cs.primaryContainer,
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child: Icon(
                            Icons.library_books_rounded,
                            color: cs.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '我的词库与管理中心',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '共 ${store.decks.length} 个词库组 · 已解锁 ${store.cards.length} 词 · 自由分类/增删/导入导出',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _openDecksPage,
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.folder_open_rounded, size: 16),
                            label: const Text(
                              '全部词库',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => showDeckFormDialog(context),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text(
                              '新增词库',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => showAiDeckGeneratorSheet(context),
                            style: OutlinedButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                            label: const Text(
                              'AI生成',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 红底「🔥 巩固实战营」内部的高对比度半透明操作按钮
class _RedCampActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final int badgeCount;
  final VoidCallback onTap;

  const _RedCampActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withAlpha(36),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white.withAlpha(65)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, color: Colors.white, size: 20),
                  if (badgeCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$badgeCount',
                        style: const TextStyle(
                          color: Color(0xFFDF1F44),
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withAlpha(220),
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyPlanCard extends StatelessWidget {
  final VocabDeck deck;

  const _DailyPlanCard({required this.deck});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final batchStatus = store.dailyBatchStatusForDeck(deck.id);
    final due = store.dueCountForDeck(deck.id);
    final total = store.cardsInDeck(deck.id).length;
    final accent = Color(deck.colorValue);

    final ratio = batchStatus == null || batchStatus.totalCount == 0
        ? 0.0
        : batchStatus.doneCount / batchStatus.totalCount;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DeckDetailScreen(deckId: deck.id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: accent.withAlpha(30),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      AppTheme.deckIcon(deck.iconKey),
                      color: accent,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          deck.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          batchStatus == null
                              ? '已解锁 $total 词'
                              : (batchStatus.isCompleted
                                  ? '今日已完成 (${batchStatus.doneCount}/${batchStatus.totalCount}) · 明日自动更新'
                                  : '本批进度 ${batchStatus.doneCount}/${batchStatus.totalCount} · 词池 ${batchStatus.releasedTotal}/${batchStatus.poolTotal}'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: batchStatus?.isCompleted == true
                                ? AppTheme.successColor
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (deck.language == DeckLanguage.japanese) ...[
                    OutlinedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const JapaneseBeginnerScreen(),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent.withAlpha(130)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(0, 34),
                      ),
                      child: const Text(
                        '🌸 零基础',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  FilledButton.tonal(
                    onPressed: total == 0
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => FlashcardStudyScreen(
                                  deckId: deck.id,
                                  title: deck.name,
                                ),
                              ),
                            );
                          },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      minimumSize: const Size(60, 34),
                    ),
                    child: Text(due > 0 ? '学 $due' : '复习'),
                  ),
                ],
              ),
              if (batchStatus != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: ratio.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: cs.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      batchStatus.isCompleted ? AppTheme.successColor : accent,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => quickExportTodayToGemini(
                        context,
                        deckId: deck.id,
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(Icons.rocket_launch_rounded, size: 15),
                      label: const Text(
                        '一键发给 Gemini 练',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => quickImportFromGeminiText(
                        context,
                        defaultTargetDeckId: deck.id,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent.withAlpha(110)),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(
                        Icons.content_paste_go_rounded,
                        size: 15,
                      ),
                      label: const Text(
                        '一键吸入新词',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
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
    );
  }
}
