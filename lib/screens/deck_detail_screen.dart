import 'package:flutter/material.dart';

import '../models/study_stats.dart';
import '../models/vocab_card.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/card_form_dialog.dart';
import '../widgets/daily_count_dialog.dart';
import '../widgets/deck_form_dialog.dart';
import '../widgets/import_export_sheet.dart';
import 'choice_quiz_screen.dart';
import 'flashcard_study_screen.dart';
import 'spelling_quiz_screen.dart';

/// 单个词库详情页：展示词库统计、三种训练入口及卡片增删改查列表
class DeckDetailScreen extends StatefulWidget {
  final String deckId;

  const DeckDetailScreen({super.key, required this.deckId});

  @override
  State<DeckDetailScreen> createState() => _DeckDetailScreenState();
}

class _DeckDetailScreenState extends State<DeckDetailScreen> {
  String _search = '';

  Future<void> _confirmDeleteDeck(String deckId, String deckName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除词库组'),
        content: Text('确定删除《$deckName》及其中的全部卡片吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.dangerColor,
            ),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await AppScope.read(context).deleteDeck(deckId);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final deck = store.deckById(widget.deckId);
    final cs = Theme.of(context).colorScheme;

    if (deck == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('词库不存在')),
        body: const Center(child: Text('该词库已被删除')),
      );
    }

    final allCards = store.cardsInDeck(deck.id);
    final dueCount = store.dueCountForDeck(deck.id);
    final masteredCount = store.masteredCountForDeck(deck.id);
    final batchStatus = store.dailyBatchStatusForDeck(deck.id);
    final accent = Color(deck.colorValue);

    final filtered = _search.trim().isEmpty
        ? allCards
        : allCards.where((c) {
            final q = _search.trim().toLowerCase();
            return c.word.toLowerCase().contains(q) ||
                c.meaning.toLowerCase().contains(q) ||
                c.phonetic.toLowerCase().contains(q);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(deck.name),
        actions: [
          IconButton(
            tooltip: '导入 / 导出',
            onPressed: () => showImportExportSheet(context, focusedDeck: deck),
            icon: const Icon(Icons.import_export_rounded),
          ),
          IconButton(
            tooltip: '编辑词库',
            onPressed: () => showDeckFormDialog(context, existing: deck),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: '删除此词库组',
            onPressed: () => _confirmDeleteDeck(deck.id, deck.name),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppTheme.dangerColor,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showCardFormDialog(context, deckId: deck.id),
        icon: const Icon(Icons.add_rounded),
        label: const Text('添加卡片'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 92),
        children: [
          // 词库概览卡片
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: accent.withAlpha(32),
                        child: Icon(
                          AppTheme.deckIcon(deck.iconKey),
                          color: accent,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${deck.language.label} · ${deck.category.label}',
                              style: TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              deck.description.isNotEmpty
                                  ? deck.description
                                  : '自定义词汇卡片集合',
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _MetricCell(label: '总词数', value: '${allCards.length}'),
                      _MetricCell(
                        label: '待复习',
                        value: '$dueCount',
                        highlightColor: AppTheme.warningColor,
                      ),
                      _MetricCell(
                        label: '已掌握',
                        value: '$masteredCount',
                        highlightColor: AppTheme.successColor,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: allCards.isEmpty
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
                          icon: const Icon(Icons.style_rounded, size: 18),
                          label: const Text('翻卡学习'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: allCards.length < 2
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => ChoiceQuizScreen(
                                        deckId: deck.id,
                                        title: '${deck.name} · 选词',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.quiz_outlined, size: 18),
                          label: const Text('选词测试'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: allCards.isEmpty
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => SpellingQuizScreen(
                                        deckId: deck.id,
                                        title: '${deck.name} · 拼写',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.keyboard_outlined, size: 18),
                          label: const Text('拼写'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // 每日自动更新词池控制台（针对 6000 英语词池 / 3000 日语词池）
          if (batchStatus != null) ...[
            Card(
              color: (batchStatus.isCompleted ? AppTheme.successColor : accent)
                  .withAlpha(20),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          batchStatus.isCompleted
                              ? Icons.check_circle_rounded
                              : Icons.autorenew_rounded,
                          color: batchStatus.isCompleted
                              ? AppTheme.successColor
                              : accent,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            batchStatus.isCompleted
                                ? '本批已完成！明日将自动更新 +${batchStatus.batchSize} 词'
                                : '每日自动更新：完成本批 (${batchStatus.doneCount}/${batchStatus.totalCount}) 后次日更新',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: batchStatus.isCompleted
                                  ? AppTheme.successColor
                                  : accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: batchStatus.totalCount == 0
                            ? 0
                            : (batchStatus.doneCount / batchStatus.totalCount)
                                .clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: cs.surfaceContainerHighest,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          batchStatus.isCompleted
                              ? AppTheme.successColor
                              : accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '离线大词池进度：已解锁 ${batchStatus.releasedTotal} / ${batchStatus.poolTotal} 词',
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () async {
                            final res = await showDailyCountDialog(
                              context,
                              title: '设置《${deck.name}》每日学习词量',
                              subtitle: '支持自由设置 1–200 词，修改后将实时同步当前批次词数，完成本批后次日按此数量自动更新。',
                              initialValue: batchStatus.batchSize,
                              minValue: 1,
                              maxValue: 200,
                              presets: const [10, 15, 20, 30, 50, 80],
                            );
                            if (res != null && context.mounted) {
                              await store.updateDeckDailySettings(
                                deck.id,
                                dailyBatchSize: res.count,
                              );
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surface.withAlpha(180),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: cs.outlineVariant.withAlpha(140),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '每日 ${batchStatus.batchSize} 词',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 3),
                                Icon(
                                  Icons.edit_rounded,
                                  size: 13,
                                  color: accent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: const InputDecoration(
              hintText: '在当前词库中筛选单词或释义...',
              prefixIcon: Icon(Icons.search_rounded),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),

          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  allCards.isEmpty ? '暂无单词卡片，点击右下角添加或导入' : '未找到匹配的单词',
                  style: TextStyle(color: cs.onSurfaceVariant),
                ),
              ),
            )
          else
            ...filtered.map((card) => _DeckWordTile(card: card)),
        ],
      ),
    );
  }
}

class _MetricCell extends StatelessWidget {
  final String label;
  final String value;
  final Color? highlightColor;

  const _MetricCell({
    required this.label,
    required this.value,
    this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: highlightColor ?? Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _DeckWordTile extends StatelessWidget {
  final VocabCard card;

  const _DeckWordTile({required this.card});

  Color _statusColor(CardMasteryStatus status) {
    switch (status) {
      case CardMasteryStatus.newCard:
        return Colors.blueGrey;
      case CardMasteryStatus.learning:
        return AppTheme.warningColor;
      case CardMasteryStatus.review:
        return AppTheme.infoColor;
      case CardMasteryStatus.mastered:
        return AppTheme.successColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.read(context);
    final cs = Theme.of(context).colorScheme;
    final isEn = store.isEnglishCard(card);
    final statusCol = _statusColor(card.status);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        card.word,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (card.partOfSpeech.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: cs.secondaryContainer,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            card.partOfSpeech,
                            style: TextStyle(
                              fontSize: 11,
                              color: cs.onSecondaryContainer,
                            ),
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: statusCol.withAlpha(28),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          card.status.label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: statusCol,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (isEn) ...[
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(34, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: () => store.speakCardWord(
                      card,
                      accentOverride: EnglishAccent.us,
                    ),
                    child: const Text('美', style: TextStyle(fontSize: 12)),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(34, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    onPressed: () => store.speakCardWord(
                      card,
                      accentOverride: EnglishAccent.uk,
                    ),
                    child: const Text('英', style: TextStyle(fontSize: 12)),
                  ),
                ] else
                  IconButton(
                    tooltip: '朗读',
                    icon: const Icon(Icons.volume_up_rounded, size: 20),
                    onPressed: () => store.speakCardWord(card),
                  ),
                IconButton(
                  tooltip: card.isStarred ? '取消星标' : '收藏到生词本',
                  icon: Icon(
                    card.isStarred
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: card.isStarred ? AppTheme.warningColor : null,
                    size: 21,
                  ),
                  onPressed: () => store.toggleStar(card.id),
                ),
                PopupMenuButton<String>(
                  iconSize: 20,
                  onSelected: (v) async {
                    if (v == 'edit') {
                      await showCardFormDialog(
                        context,
                        deckId: card.deckId,
                        existing: card,
                      );
                    } else if (v == 'delete') {
                      await store.deleteCard(card.id);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('编辑卡片')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        '删除卡片',
                        style: TextStyle(color: AppTheme.dangerColor),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (card.phonetic.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  card.phonetic,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ),
            const SizedBox(height: 6),
            Text(
              card.meaning,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            if (card.example.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.example,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        if (card.exampleTranslation.isNotEmpty)
                          Text(
                            card.exampleTranslation,
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '朗读例句',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.record_voice_over_outlined, size: 18),
                    onPressed: () => store.speakCardExample(card),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
