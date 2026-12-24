import 'dart:math';

import 'package:flutter/material.dart';

import '../models/study_stats.dart';
import '../models/vocab_card.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../utils/date_utils.dart';
import '../widgets/app_refresh_wrapper.dart';
import '../widgets/daily_count_dialog.dart';
import '../widgets/import_export_sheet.dart';
import 'ai_settings_screen.dart';
import 'cloud_sync_screen.dart';

/// 学习数据统计与全局设置页面（打卡热力图、7日趋势、掌握分布、语音与主题配置）
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final settings = store.settings;
    final distribution = store.masteryDistribution;
    final totalCards = store.cards.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('学习统计与设置'),
      ),
      body: RefreshIndicator(
        onRefresh: () => triggerAppPullRefresh(context),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
          children: [
          // 1. 核心数据四宫格
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.75,
            children: [
              _StatBox(
                icon: Icons.local_fire_department_rounded,
                color: AppTheme.warningColor,
                label: '当前连击',
                value: '${store.currentStreak} 天',
              ),
              _StatBox(
                icon: Icons.military_tech_rounded,
                color: AppTheme.seedColor,
                label: '最长连击',
                value: '${store.longestStreak} 天',
              ),
              _StatBox(
                icon: Icons.layers_rounded,
                color: AppTheme.infoColor,
                label: '累计复习',
                value: '${store.totalReviewedAllTime} 次',
              ),
              _StatBox(
                icon: Icons.check_circle_rounded,
                color: AppTheme.successColor,
                label: '综合正确率',
                value: '${(store.overallAccuracy * 100).round()}%',
              ),
            ],
          ),

          const SizedBox(height: 16),

          // 2. 近 7 天学习柱状图
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '近 7 天复习趋势',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '目标 ${settings.dailyGoal} 词/天',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _WeeklyBarChart(
                    stats: store.stats,
                    dailyGoal: settings.dailyGoal,
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // 3. 近 12 周学习热力日历
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '近 12 周打卡热力图',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Row(
                        children: [
                          Text(
                            '少',
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 4),
                          ...List.generate(4, (lvl) {
                            return Container(
                              width: 10,
                              height: 10,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: _heatColor(cs, lvl),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            );
                          }),
                          const SizedBox(width: 4),
                          Text(
                            '多',
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _StudyHeatmapGrid(stats: store.stats),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // 4. 词汇掌握度分布
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '词库掌握度分布（共 $totalCards 词）',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 12,
                      child: Row(
                        children: [
                          _segment(
                            distribution[CardMasteryStatus.mastered] ?? 0,
                            AppTheme.successColor,
                          ),
                          _segment(
                            distribution[CardMasteryStatus.review] ?? 0,
                            AppTheme.infoColor,
                          ),
                          _segment(
                            distribution[CardMasteryStatus.learning] ?? 0,
                            AppTheme.warningColor,
                          ),
                          _segment(
                            distribution[CardMasteryStatus.newCard] ?? 0,
                            cs.surfaceContainerHighest,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    children: [
                      _LegendDot(
                        color: AppTheme.successColor,
                        label:
                            '已掌握 ${distribution[CardMasteryStatus.mastered]}',
                      ),
                      _LegendDot(
                        color: AppTheme.infoColor,
                        label: '复习中 ${distribution[CardMasteryStatus.review]}',
                      ),
                      _LegendDot(
                        color: AppTheme.warningColor,
                        label:
                            '学习中 ${distribution[CardMasteryStatus.learning]}',
                      ),
                      _LegendDot(
                        color: cs.outlineVariant,
                        label:
                            '未学习 ${distribution[CardMasteryStatus.newCard]}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // 5. 偏好设置面板
          Text(
            '学习与语音设置',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    Icons.auto_awesome_rounded,
                    color: store.aiConfig.isConfigured
                        ? AppTheme.successColor
                        : cs.primary,
                  ),
                  title: const Text(
                    'Gemini AI 与客户端联动设置',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    store.aiConfig.isConfigured
                        ? '已配置 · ${store.aiConfig.model}（一键联动默认：${store.aiConfig.defaultBridgeMode.label}）'
                        : '配置免费 Gemini API Key，解锁助记、精翻、AI 外教与生词库',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AiSettingsScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    store.syncConfig.isConfigured
                        ? Icons.cloud_done_rounded
                        : Icons.cloud_sync_rounded,
                    color: store.syncConfig.isConfigured
                        ? AppTheme.successColor
                        : cs.primary,
                  ),
                  title: const Text(
                    '多设备云端同步',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    store.syncConfig.isConfigured
                        ? '${store.syncConfig.provider.label} · ${store.syncConfig.lastSyncMessage}'
                        : '支持 WebDAV（坚果云/NAS）与 GitHub Gist 跨设备同步',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const CloudSyncScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.flag_rounded),
                  title: const Text('每天学习单词数量'),
                  subtitle: Text('当前每天学习 ${settings.dailyGoal} 词（点击自由修改）'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${settings.dailyGoal} 词',
                        style: TextStyle(
                          color: cs.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                  onTap: () async {
                    final res = await showDailyCountDialog(
                      context,
                      title: '设置每天学习单词数量',
                      subtitle: '可自由输入 1–500 之间的任意数量，同时作用于今日目标、每轮翻卡上限与每日自动更新词量。',
                      initialValue: settings.dailyGoal,
                      minValue: 1,
                      maxValue: 500,
                      showSyncPoolsOption: true,
                    );
                    if (res != null && context.mounted) {
                      await store.updateDailyLearningCount(
                        res.count,
                        syncToAutoUpdateDecks: res.syncToAutoUpdateDecks,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('已将每天学习数量设为 ${res.count} 词')),
                        );
                      }
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.record_voice_over_rounded),
                  title: const Text('英语发音口音与声线'),
                  subtitle: Text(
                    settings.englishAccent.label,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButton<EnglishAccent>(
                        value: settings.englishAccent,
                        underline: const SizedBox.shrink(),
                        items: EnglishAccent.values
                            .map(
                              (a) => DropdownMenuItem(
                                value: a,
                                child: Text(
                                  a.label,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) async {
                          if (v != null) {
                            await store.updateSettings(
                              settings.copyWith(englishAccent: v),
                            );
                            await store.speakText(
                              'Hello, welcome to Memora.',
                              locale: v.locale,
                            );
                          }
                        },
                      ),
                      IconButton(
                        tooltip: '试听当前英语声线',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => store.speakText(
                          'Hello, welcome to Memora.',
                          locale: settings.englishAccent.locale,
                        ),
                        icon: Icon(
                          Icons.volume_up_rounded,
                          size: 20,
                          color: cs.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.local_florist_rounded,
                    color: Color(0xFFE11D48),
                  ),
                  title: const Text('日语发音声线'),
                  subtitle: Text(
                    '${settings.japaneseVoice.label}（切换即试听）',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButton<JapaneseVoiceStyle>(
                        value: settings.japaneseVoice,
                        underline: const SizedBox.shrink(),
                        items: JapaneseVoiceStyle.values
                            .map(
                              (v) => DropdownMenuItem(
                                value: v,
                                child: Text(
                                  v.label,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) async {
                          if (v != null) {
                            await store.updateSettings(
                              settings.copyWith(japaneseVoice: v),
                            );
                            await store.speakText(
                              'ありがとう',
                              locale: 'ja-JP',
                            );
                          }
                        },
                      ),
                      IconButton(
                        tooltip: '试听当前日语声线',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => store.speakText(
                          'ありがとう',
                          locale: 'ja-JP',
                        ),
                        icon: const Icon(
                          Icons.volume_up_rounded,
                          size: 20,
                          color: Color(0xFFE11D48),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Row(
                    children: [
                      const Icon(Icons.speed_rounded, size: 22),
                      const SizedBox(width: 14),
                      const Text('语音朗读语速'),
                      const Spacer(),
                      Text(
                        '${(settings.speechRate / 0.5).toStringAsFixed(2)}x',
                        style: TextStyle(
                          color: cs.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Slider(
                  value: settings.speechRate.clamp(0.3, 0.75),
                  min: 0.3,
                  max: 0.75,
                  divisions: 9,
                  onChanged: (v) {
                    store.updateSettings(settings.copyWith(speechRate: v));
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.volume_up_rounded),
                  title: const Text('切卡自动朗读单词'),
                  subtitle: const Text('进入新卡片或下一题时自动播放发音'),
                  value: settings.autoPlayAudio,
                  onChanged: (v) {
                    store.updateSettings(settings.copyWith(autoPlayAudio: v));
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.view_week_rounded),
                  title: const Text('默认开启音节拆分与音标点读'),
                  subtitle: const Text('翻卡和拼写练习默认展示彩色音节积木与逐音标朗读'),
                  value: settings.showPhonicsBreakdown,
                  onChanged: (v) {
                    store.updateSettings(
                      settings.copyWith(showPhonicsBreakdown: v),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.dark_mode_outlined),
                  title: const Text('外观主题'),
                  trailing: DropdownButton<ThemeMode>(
                    value: settings.themeMode,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(
                        value: ThemeMode.system,
                        child: Text('跟随系统'),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.light,
                        child: Text('浅色模式'),
                      ),
                      DropdownMenuItem(
                        value: ThemeMode.dark,
                        child: Text('深色模式'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        store.updateSettings(settings.copyWith(themeMode: v));
                      }
                    },
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_rounded),
                  title: const Text('数据备份与导入恢复'),
                  subtitle: const Text('支持导出 JSON 全量备份与 CSV 词表'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showImportExportSheet(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_rounded),
                  title: const Text('补充 / 恢复内置精选词库'),
                  subtitle: const Text('不会覆盖自定义词库与现有记忆进度'),
                  onTap: () async {
                    final msg = await store.restoreBuiltInDecks();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(msg)));
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.asset(
                    'assets/images/memora_logo.png',
                    width: 22,
                    height: 22,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Memora V6.0.1 · DeepSeek / Gemini / OpenAI',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _segment(int flex, Color color) {
    if (flex <= 0) return const SizedBox.shrink();
    return Expanded(flex: flex, child: Container(color: color));
  }

  static Color _heatColor(ColorScheme cs, int level) {
    switch (level) {
      case 0:
        return cs.surfaceContainerHighest;
      case 1:
        return AppTheme.successColor.withAlpha(80);
      case 2:
        return AppTheme.successColor.withAlpha(155);
      default:
        return AppTheme.successColor;
    }
  }
}

class _StatBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;

  const _StatBox({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeeklyBarChart extends StatelessWidget {
  final Map<String, DailyStudyStat> stats;
  final int dailyGoal;

  const _WeeklyBarChart({required this.stats, required this.dailyGoal});

  @override
  Widget build(BuildContext context) {
    final days = StudyDateUtils.recentDays(7);
    final counts = days
        .map((d) => stats[StudyDateUtils.toDateKey(d)]?.reviewedCount ?? 0)
        .toList();
    final maxVal = max(dailyGoal, counts.fold<int>(1, max));
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      height: 132,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(days.length, (i) {
          final count = counts[i];
          final ratio = (count / maxVal).clamp(0.0, 1.0);
          final reached = count >= dailyGoal;
          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  count > 0 ? '$count' : '',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: reached ? AppTheme.successColor : cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 20,
                  height: max(6.0, 82.0 * ratio),
                  decoration: BoxDecoration(
                    color: count == 0
                        ? cs.surfaceContainerHighest
                        : (reached ? AppTheme.successColor : AppTheme.seedColor),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  StudyDateUtils.weekdayShort(days[i].weekday),
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _StudyHeatmapGrid extends StatelessWidget {
  final Map<String, DailyStudyStat> stats;

  const _StudyHeatmapGrid({required this.stats});

  int _levelForCount(int count) {
    if (count <= 0) return 0;
    if (count < 10) return 1;
    if (count < 25) return 2;
    return 3;
  }

  @override
  Widget build(BuildContext context) {
    final days = StudyDateUtils.recentDays(84); // 12 周 × 7 天
    final cs = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      reverse: true,
      child: Row(
        children: List.generate(12, (weekIdx) {
          return Padding(
            padding: const EdgeInsets.only(right: 5),
            child: Column(
              children: List.generate(7, (dayIdx) {
                final itemIndex = weekIdx * 7 + dayIdx;
                final date = days[itemIndex];
                final key = StudyDateUtils.toDateKey(date);
                final count = stats[key]?.reviewedCount ?? 0;
                final lvl = _levelForCount(count);
                return Tooltip(
                  message: '$key：复习 $count 词',
                  child: Container(
                    width: 16,
                    height: 16,
                    margin: const EdgeInsets.only(bottom: 5),
                    decoration: BoxDecoration(
                      color: StatsScreen._heatColor(cs, lvl),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }),
            ),
          );
        }),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}
