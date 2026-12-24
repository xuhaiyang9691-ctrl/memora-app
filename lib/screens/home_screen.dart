import 'package:flutter/material.dart';

import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_deck_generator_sheet.dart';
import '../widgets/app_refresh_wrapper.dart';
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

  /// 打开「自由筛选今日学习与测试词库」弹窗（如今天不学日语，可直接取消勾选移出今日计划与测验，随时可恢复）
  Future<void> _openDailyPlanFilterDialog() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final store = AppScope.of(ctx);
        final cs = Theme.of(ctx).colorScheme;
        final allPoolDecks = store.allDailyPoolDecks;
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.filter_alt_rounded, color: AppTheme.seedColor),
              SizedBox(width: 8),
              Expanded(child: Text('自由筛选今日学习与测试')),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '取消勾选今天不想学的词库（例如暂时不学日语），它不会占用今日待学数、不会阻塞测验，也不会混入测验题目；原有进度完整保留，随时可重新勾选。',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                ...allPoolDecks.map((d) {
                  final st = store.dailyBatchStatusForDeck(d.id);
                  final done = st?.doneCount ?? 0;
                  final total = st?.totalCount ?? d.dailyBatchSize;
                  final enabled = d.dailyAutoUpdate;
                  return CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: enabled,
                    onChanged: (v) async {
                      if (v == null) return;
                      await store.setDeckDailyPlanEnabled(d.id, v);
                    },
                    title: Text(
                      d.name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        decoration:
                            enabled ? null : TextDecoration.lineThrough,
                        color: enabled ? null : cs.onSurfaceVariant,
                      ),
                    ),
                    subtitle: Text(
                      enabled
                          ? '已参与今日计划 · 本批 $done / $total 词'
                          : '已移出今日计划与测试（进度已保留）',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: enabled
                            ? AppTheme.successColor
                            : cs.onSurfaceVariant,
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('完成'),
            ),
          ],
        );
      },
    );
  }

  /// 首页顶部紫色卡片「重置今日」确认弹窗
  Future<void> _confirmResetToday() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.restart_alt_rounded, color: AppTheme.warningColor),
            SizedBox(width: 8),
            Text('重置今日复习进度'),
          ],
        ),
        content: const Text(
          '手滑误触或想重新开始今天的背词？\n• 「重置今日统计与新词」：将今日已复习数、正确率、进度环归零，并把本批今日词全部恢复未学。\n• 「仅清零今日统计」：仅归零顶部今日复习次数与进度环，保留已学记录。',
          style: TextStyle(fontSize: 13.5, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(ctx).pop('stats_only'),
            child: const Text('仅清零今日统计'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.warningColor,
            ),
            onPressed: () => Navigator.of(ctx).pop('all_today'),
            child: const Text('重置今日统计与新词'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    final store = AppScope.read(context);
    if (choice == 'stats_only') {
      await store.resetTodayProgress(resetBatchCards: false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已清零今日复习统计与进度环')),
        );
      }
    } else if (choice == 'all_today') {
      await store.resetTodayProgress(resetBatchCards: true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已重置今日复习统计与本批今日新词')),
        );
      }
    }
  }

  /// 校验每日闭环门禁：必须先完成今日翻卡学习，才能开启选词快测 / 拼写听写通关
  /// 支持在弹窗内直接自由勾选/移出今天不想学的词库（例如临时去掉日语）
  void _handleStartDailyQuiz({required bool isSpelling}) {
    final store = AppScope.read(context);
    if (!store.canStartDailyQuiz()) {
      showDialog<void>(
        context: context,
        builder: (ctx) {
          final liveStore = AppScope.of(ctx);
          final cs = Theme.of(ctx).colorScheme;
          final allPoolDecks = liveStore.allDailyPoolDecks;
          final activeDailyDecks = liveStore.autoUpdateDecks;
          final canStartNow = liveStore.canStartDailyQuiz();
          final firstUnfinished = activeDailyDecks.isNotEmpty
              ? activeDailyDecks.first
              : null;

          return AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.lock_clock_rounded, color: Color(0xFFDF1F44)),
                SizedBox(width: 8),
                Expanded(child: Text('请先完成今日背词计划')),
              ],
            ),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '当前学习闭环规则：\n① 背完本批每日新词 → ② 选词快测通关 → ③ 拼写听写通关 → 次日解锁新一轮更新。',
                    style: TextStyle(fontSize: 13, height: 1.5),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '💡 可直接取消勾选今天不想学的词库（如暂时不学日语），取消后不阻塞且不考该词库，随时可恢复。',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.45,
                      color: cs.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...allPoolDecks.map((d) {
                    final st = liveStore.dailyBatchStatusForDeck(d.id);
                    final done = st?.doneCount ?? 0;
                    final total = st?.totalCount ?? d.dailyBatchSize;
                    final enabled = d.dailyAutoUpdate;
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: enabled,
                      onChanged: (v) async {
                        if (v == null) return;
                        await liveStore.setDeckDailyPlanEnabled(d.id, v);
                      },
                      title: Text(
                        d.name,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          decoration:
                              enabled ? null : TextDecoration.lineThrough,
                          color: enabled ? null : cs.onSurfaceVariant,
                        ),
                      ),
                      secondary: Text(
                        enabled ? '已学 $done/$total' : '已移出',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: enabled
                              ? (done >= total && total > 0
                                  ? AppTheme.successColor
                                  : const Color(0xFFDF1F44))
                              : cs.onSurfaceVariant,
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('稍后再说'),
              ),
              if (canStartNow)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => isSpelling
                            ? const SpellingQuizScreen(title: '已学词拼写听写')
                            : const ChoiceQuizScreen(title: '已学词选词快测'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(isSpelling ? '立即拼写听写' : '立即选词快测'),
                )
              else if (firstUnfinished != null)
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FlashcardStudyScreen(
                          deckId: firstUnfinished.id,
                          title: firstUnfinished.name,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('立即去背词'),
                ),
            ],
          );
        },
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => isSpelling
            ? const SpellingQuizScreen(title: '已学词拼写听写')
            : const ChoiceQuizScreen(title: '已学词选词快测'),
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
    final activeMistakeTotal = store.activeMistakeCards.length;
    final pendingSecondCheckTotal = store.pendingSecondCheckCards.length;
    final weeklyMistakeTotal = store.weeklyMistakeCards().length;
    final canQuizToday = store.canStartDailyQuiz();
    final choiceDoneToday = store.isDailyChoiceQuizDone;
    final spellingDoneToday = store.isDailySpellingQuizDone;
    final syncConfigured = store.syncConfig.isConfigured;

    final allPoolDecks = store.allDailyPoolDecks;
    final dailyPlanDecks = store.autoUpdateDecks;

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
      body: RefreshIndicator(
        onRefresh: () => triggerAppPullRefresh(context),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
          children: [
          // 英语学习频道标题栏（与日语学习统一风格）
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color(0xFF4F46E5),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'Aa',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  '英语学习',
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
                    color: const Color(0xFF4F46E5).withAlpha(24),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'CEFR A1',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF4F46E5),
                    ),
                  ),
                ),
              ],
            ),
          ),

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
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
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
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _confirmResetToday,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor: Colors.white.withAlpha(28),
                              side: BorderSide(
                                color: Colors.white.withAlpha(140),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                            ),
                            icon: const Icon(
                              Icons.restart_alt_rounded,
                              size: 18,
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
                  '背完本批新词 → 选词快测 + 拼写听写通关后，次日自动解锁新一轮（含往期概率回顾）',
                  style: TextStyle(
                    color: Colors.white.withAlpha(225),
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 10),
                // 三关进度条（背词 -> 选词快测 -> 拼写听写）
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _CampGatePill(
                      label: canQuizToday ? '① 背词已完' : '① 待背完新词',
                      done: canQuizToday,
                    ),
                    _CampGatePill(
                      label: choiceDoneToday
                          ? '② 选词已通关'
                          : (canQuizToday ? '② 选词待测' : '② 选词未解锁'),
                      done: choiceDoneToday,
                    ),
                    _CampGatePill(
                      label: spellingDoneToday
                          ? '③ 拼写已通关'
                          : (canQuizToday ? '③ 拼写待测' : '③ 拼写未解锁'),
                      done: spellingDoneToday,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _RedCampActionTile(
                        icon: choiceDoneToday
                            ? Icons.check_circle_rounded
                            : (canQuizToday
                                ? Icons.quiz_rounded
                                : Icons.lock_outline_rounded),
                        title: '选词快测',
                        subtitle: choiceDoneToday
                            ? '今日已通关 · 可再练'
                            : (canQuizToday ? '含往期回顾抽考' : '背完本批词解锁'),
                        onTap: () => _handleStartDailyQuiz(isSpelling: false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _RedCampActionTile(
                        icon: spellingDoneToday
                            ? Icons.check_circle_rounded
                            : (canQuizToday
                                ? Icons.keyboard_rounded
                                : Icons.lock_outline_rounded),
                        title: '拼写听写',
                        subtitle: spellingDoneToday
                            ? '今日已通关 · 可再练'
                            : (canQuizToday ? '分段拼写含回顾' : '背完本批词解锁'),
                        onTap: () => _handleStartDailyQuiz(isSpelling: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _RedCampActionTile(
                        icon: Icons.shield_outlined,
                        title: '错题监控',
                        subtitle: pendingSecondCheckTotal > 0
                            ? '待二核 $pendingSecondCheckTotal 词'
                            : '监控中 $activeMistakeTotal 词',
                        badgeCount: activeMistakeTotal,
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
                if (weeklyMistakeTotal > 0) ...[
                  const SizedBox(height: 10),
                  Material(
                    color: Colors.white.withAlpha(32),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const NotebookScreen(
                              initialFilter: 'weekly',
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.event_repeat_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '本周错题周期回顾 · 近 7 天积累 $weeklyMistakeTotal 词待统一重测',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),

          // ---- 今日每日自动更新计划 + 自由筛选词库 + 右上角「+」小加号 ----
          if (allPoolDecks.isNotEmpty) ...[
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
                  onPressed: _openDailyPlanFilterDialog,
                  icon: const Icon(Icons.filter_alt_outlined, size: 15),
                  label: Text(
                    dailyPlanDecks.length < allPoolDecks.length
                        ? '筛选 ${dailyPlanDecks.length}/${allPoolDecks.length}'
                        : '筛选',
                    style: const TextStyle(fontSize: 12),
                  ),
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
            if (dailyPlanDecks.isEmpty)
              Card(
                child: ListTile(
                  leading: Icon(Icons.pause_circle_outline_rounded,
                      color: cs.onSurfaceVariant),
                  title: const Text(
                    '当前未勾选任何今日更新词库',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    '点击右侧「筛选」可随时重新勾选英语单词、短语或日语词库',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: _openDailyPlanFilterDialog,
                    child: const Text('去筛选'),
                  ),
                ),
              )
            else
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
      ),
    );
  }
}

/// 红底「🔥 巩固实战营」顶部的每日三关进度胶囊
class _CampGatePill extends StatelessWidget {
  final String label;
  final bool done;

  const _CampGatePill({required this.label, required this.done});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: done ? Colors.white : Colors.white.withAlpha(32),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: done ? Colors.white : Colors.white.withAlpha(80),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 12,
            color: done ? const Color(0xFFDF1F44) : Colors.white,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: done ? const Color(0xFFDF1F44) : Colors.white,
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
                                  ? '今日三关已通关（背词+选词+拼写）· 明日自动更新'
                                  : (batchStatus.needsQuizToUnlockNext
                                      ? '翻卡已学完 · 尚差${!batchStatus.choiceQuizDone && !batchStatus.spellingQuizDone ? "选词+拼写" : (!batchStatus.choiceQuizDone ? "选词快测" : "拼写听写")}通关'
                                      : '本批进度 ${batchStatus.doneCount}/${batchStatus.totalCount} · 词池 ${batchStatus.releasedTotal}/${batchStatus.poolTotal}')),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: batchStatus?.isCompleted == true
                                ? AppTheme.successColor
                                : (batchStatus?.needsQuizToUnlockNext == true
                                    ? AppTheme.warningColor
                                    : cs.onSurfaceVariant),
                            fontWeight:
                                batchStatus?.needsQuizToUnlockNext == true
                                    ? FontWeight.w700
                                    : FontWeight.normal,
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
            ],
          ),
        ),
      ),
    );
  }
}
