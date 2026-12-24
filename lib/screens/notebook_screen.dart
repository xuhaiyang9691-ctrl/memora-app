import 'package:flutter/material.dart';

import '../models/vocab_card.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/app_refresh_wrapper.dart';
import 'choice_quiz_screen.dart';
import 'flashcard_study_screen.dart';
import 'spelling_quiz_screen.dart';

/// 错题监控中心 & 生词本页面：
/// 1. 错题双重核对白名单监控（错题做对 1 次仅进入待二次复核 1/2，后续再做对 1 次才给白名单 2/2；再错即撤销白名单）
/// 2. 每周错题周期回顾（把近 7 天积累的全部错题统一重新测试一遍）
class NotebookScreen extends StatefulWidget {
  final String initialFilter;

  const NotebookScreen({
    super.key,
    this.initialFilter = 'monitoring',
  });

  @override
  State<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends State<NotebookScreen> {
  late String _filter;

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
  }

  Widget _buildFilterPill({
    required String keyName,
    required String label,
    required Color activeColor,
  }) {
    final selected = _filter == keyName;
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? activeColor : cs.surfaceContainerHighest.withAlpha(110),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => setState(() => _filter = keyName),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;

    final activeMistakes = store.activeMistakeCards;
    final pendingSecond = store.pendingSecondCheckCards;
    final weeklyMistakes = store.weeklyMistakeCards();
    final whitelisted = store.whitelistedMistakeCards;
    final starred = store.cards.where((c) => c.isStarred).toList();
    final weeklyDue = store.isWeeklyMistakeReviewDue();
    final lastWeeklyKey = store.settings.lastWeeklyMistakeReviewDateKey;

    final List<VocabCard> items;
    switch (_filter) {
      case 'pending2':
        items = pendingSecond;
        break;
      case 'weekly':
        items = weeklyMistakes;
        break;
      case 'whitelist':
        items = whitelisted;
        break;
      case 'starred':
        items = starred;
        break;
      case 'monitoring':
      default:
        items = activeMistakes;
        break;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('错题监控 & 生词本'),
      ),
      body: RefreshIndicator(
        onRefresh: () => triggerAppPullRefresh(context),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
          // ---- 模块 1：每周错题周期回顾（把一星期积累的错题重新再做一次）----
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFDF1F44), Color(0xFFF97316)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFDF1F44).withAlpha(55),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.event_repeat_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        '每周错题周期回顾',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withAlpha(45),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        weeklyMistakes.isEmpty
                            ? '近7天 0 错题'
                            : (weeklyDue ? '本周待回顾' : '近7天 ${weeklyMistakes.length} 词'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  weeklyMistakes.isEmpty
                      ? '近 7 天暂无错题积累，继续保持！产生错题后将自动汇总到此进行每周统一重测。'
                      : '将近 7 天积累的 ${weeklyMistakes.length} 个错题（含本周已核对词）统一重新再做一遍，彻底清零遗忘。${lastWeeklyKey != null ? " 上次回顾：$lastWeeklyKey" : ""}',
                  style: TextStyle(
                    color: Colors.white.withAlpha(235),
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFFDF1F44),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: weeklyMistakes.isEmpty
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const ChoiceQuizScreen(
                                      weeklyMistakeOnly: true,
                                      title: '本周错题周期回顾 · 选词',
                                    ),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.quiz_rounded, size: 16),
                        label: const Text(
                          '周期选词重测',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white.withAlpha(45),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        onPressed: weeklyMistakes.isEmpty
                            ? null
                            : () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const SpellingQuizScreen(
                                      weeklyMistakeOnly: true,
                                      title: '本周错题周期回顾 · 拼写',
                                    ),
                                  ),
                                );
                              },
                        icon: const Icon(Icons.keyboard_rounded, size: 16),
                        label: const Text(
                          '周期拼写重测',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ---- 模块 2：错题双重核对白名单监控面板 ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.shield_rounded,
                        color: AppTheme.warningColor,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          '错题双重核对白名单监控',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '白名单 ${whitelisted.length} 词',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.successColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '防假会规则：错题做对第 1 次不会直接给白名单（显示 1/2 待二次复核），必须后续再次核对答对（2/2）才正式加入白名单；若再次出错立即撤出白名单重新监控。',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: activeMistakes.isEmpty
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const ChoiceQuizScreen(
                                        activeMistakeOnly: true,
                                        title: '错题核对 · 选词复核',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.fact_check_outlined, size: 16),
                          label: const Text('选词核对', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: activeMistakes.isEmpty
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const SpellingQuizScreen(
                                        activeMistakeOnly: true,
                                        title: '错题核对 · 拼写复核',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.keyboard_outlined, size: 16),
                          label: const Text('拼写核对', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: activeMistakes.isEmpty
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const FlashcardStudyScreen(
                                        activeMistakeOnly: true,
                                        title: '错题翻卡复核',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.style_outlined, size: 16),
                          label: const Text('翻卡', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // ---- 分组筛选胶囊（自定义圆角胶囊，彻底避免中文截断）----
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildFilterPill(
                keyName: 'monitoring',
                label: '监控中 (${activeMistakes.length})',
                activeColor: AppTheme.dangerColor,
              ),
              _buildFilterPill(
                keyName: 'pending2',
                label: '待二次复核 (${pendingSecond.length})',
                activeColor: AppTheme.warningColor,
              ),
              _buildFilterPill(
                keyName: 'weekly',
                label: '本周错题 (${weeklyMistakes.length})',
                activeColor: const Color(0xFFDF1F44),
              ),
              _buildFilterPill(
                keyName: 'whitelist',
                label: '白名单 (${whitelisted.length})',
                activeColor: AppTheme.successColor,
              ),
              _buildFilterPill(
                keyName: 'starred',
                label: '星标收藏 (${starred.length})',
                activeColor: cs.primary,
              ),
            ],
          ),

          const SizedBox(height: 12),

          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(
                    Icons.verified_rounded,
                    size: 52,
                    color: AppTheme.successColor.withAlpha(180),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _filter == 'whitelist'
                        ? '还没有通过二次核对的白名单错题'
                        : (_filter == 'pending2'
                            ? '当前没有待二次复核的错题'
                            : '当前分类下暂无单词'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '测验或翻卡答错的词会自动进入监控，连续独立核对答对 2 次后晋升白名单',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            )
          else
            ...items.map((card) {
              final deck = store.deckById(card.deckId);
              final statusBadge = _buildMistakeStatusBadge(card);
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Text(
                                  card.word,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (statusBadge != null) statusBadge,
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '朗读单词',
                            icon: const Icon(Icons.volume_up_rounded),
                            onPressed: () => store.speakCardWord(card),
                          ),
                          if (card.isStarred)
                            IconButton(
                              tooltip: '取消星标收藏',
                              icon: const Icon(
                                Icons.star_rounded,
                                color: AppTheme.warningColor,
                              ),
                              onPressed: () async {
                                await store.removeFromNotebook(card.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('已取消“${card.word}”的星标收藏'),
                                    ),
                                  );
                                }
                              },
                            ),
                        ],
                      ),
                      if (card.phonetic.isNotEmpty)
                        Text(
                          card.phonetic,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        card.meaning,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (card.example.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          card.example,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                      if (deck != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          '来自词库：${deck.name}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(deck.colorValue),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
        ),
      ),
    );
  }

  Widget? _buildMistakeStatusBadge(VocabCard card) {
    if (card.isMistakeWhitelisted) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: AppTheme.successColor.withAlpha(26),
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Text(
          '✅ 白名单 (2/2)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.successColor,
          ),
        ),
      );
    }
    if (card.isPendingSecondCheck) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: AppTheme.warningColor.withAlpha(30),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '待二次复核 1/2 · 错×${card.lapseCount}',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.warningColor,
          ),
        ),
      );
    }
    if (card.isActiveMistake) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: AppTheme.dangerColor.withAlpha(28),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '监控中 0/2 · 错×${card.lapseCount}',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.dangerColor,
          ),
        ),
      );
    }
    return null;
  }
}
