import 'package:flutter/material.dart';

import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/daily_count_dialog.dart';
import '../widgets/gemini_bridge_sheet.dart';
import '../widgets/progress_ring.dart';
import 'choice_quiz_screen.dart';
import 'cloud_sync_screen.dart';
import 'deck_detail_screen.dart';
import 'flashcard_study_screen.dart';
import 'japanese_beginner_screen.dart';
import 'notebook_screen.dart';
import 'spelling_quiz_screen.dart';
import 'stats_screen.dart';

/// 学习首页：专注今日学习任务、智能翻卡、测验拼写与每日自动更新计划（词库组管理位于「词库」页）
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
      subtitle: '可自由输入 1–500 之间的任意数量，同时作用于今日目标、每轮翻卡上限与每日词池更新量。',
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
          SnackBar(content: Text('已将每天学习数量设为 ${res.count} 词')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final today = store.todayStat;
    final dailyGoal = store.settings.dailyGoal;
    final goalProgress = dailyGoal > 0 ? today.reviewedCount / dailyGoal : 0.0;
    final dueTotal = store.totalDueCount;
    final syncConfigured = store.syncConfig.isConfigured;

    // 每日自动更新核心学习计划（仅展示学习进度与直达背词按钮，不做词库增删管理）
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

          // ---- 多元学习模式快捷入口 ----
          Row(
            children: [
              Expanded(
                child: _QuickModeCard(
                  icon: Icons.quiz_rounded,
                  color: AppTheme.infoColor,
                  title: '选词快测',
                  subtitle: '看词 / 听音四选一',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ChoiceQuizScreen(
                          title: '全库选词测验',
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickModeCard(
                  icon: Icons.keyboard_rounded,
                  color: AppTheme.successColor,
                  title: '拼写听写',
                  subtitle: '听音拼写逐字纠错',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SpellingQuizScreen(
                          title: '全库拼写听写',
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // ---- 生词错题速刷入口 ----
          Card(
            child: ListTile(
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withAlpha(30),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.bookmarks_rounded,
                  color: AppTheme.warningColor,
                  size: 20,
                ),
              ),
              title: Text(
                '生词本 & 错题强化 (${store.notebookCards.length} 词)',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              subtitle: const Text(
                '集中攻克遗忘词、测验错题与星标生词',
                style: TextStyle(fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const NotebookScreen(),
                  ),
                );
              },
            ),
          ),

          // ---- 今日每日自动更新计划 ----
          if (dailyPlanDecks.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '今日每日更新计划',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => showGeminiBridgeSheet(context),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                      label: const Text('联动玩法'),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _openDailyGoalPicker,
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: Text('每日 $dailyGoal 词'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...dailyPlanDecks.map((deck) => _DailyPlanCard(deck: deck)),
          ],

          const SizedBox(height: 12),
          Center(
            child: Text(
              '全部词库组的新增、分类筛选与删除管理请前往下方「词库」页',
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickModeCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _QuickModeCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withAlpha(32),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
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
              // 每个每日计划独立内置的傻瓜式一键联动操作条（只针对本词库精准导出/精准吸词入库）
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
