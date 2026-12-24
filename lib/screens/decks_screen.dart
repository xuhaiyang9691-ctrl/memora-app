import 'package:flutter/material.dart';

import '../models/vocab_card.dart';
import '../models/vocab_deck.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_deck_generator_sheet.dart';
import '../widgets/app_refresh_wrapper.dart';
import '../widgets/card_form_dialog.dart';
import '../widgets/deck_form_dialog.dart';
import '../widgets/gemini_bridge_sheet.dart';
import '../widgets/import_export_sheet.dart';
import 'deck_detail_screen.dart';
import 'flashcard_study_screen.dart';
import 'notebook_screen.dart';

/// 词库管理页面：我的词库组 + 分类筛选 + 自由增删改 + 批量导入导出 + 生词错题本入口
class DecksScreen extends StatefulWidget {
  const DecksScreen({super.key});

  @override
  State<DecksScreen> createState() => _DecksScreenState();
}

class _DecksScreenState extends State<DecksScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  String _selectedFilter = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmDeleteDeck(VocabDeck deck) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除词库组'),
        content: Text(
          '确定删除《${deck.name}》及其中的全部卡片吗？该操作会同步到其他云同步设备；内置词库可随时在「统计 -> 恢复内置词库」找回。',
        ),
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
      await AppScope.read(context).deleteDeck(deck.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已删除词库《${deck.name}》')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final trimmed = _query.trim().toLowerCase();

    final matchedCards = trimmed.isEmpty
        ? const <VocabCard>[]
        : store.cards.where((c) {
            return c.word.toLowerCase().contains(trimmed) ||
                c.meaning.toLowerCase().contains(trimmed) ||
                c.phonetic.toLowerCase().contains(trimmed) ||
                c.example.toLowerCase().contains(trimmed);
          }).toList();

    final filteredDecks = store.decks.where((deck) {
      switch (_selectedFilter) {
        case 'en':
          return deck.language == DeckLanguage.english;
        case 'phrases':
          return deck.category == DeckCategory.phrases;
        case 'ja':
          return deck.language == DeckLanguage.japanese;
        case 'multi':
          return deck.language != DeckLanguage.english &&
              deck.language != DeckLanguage.japanese;
        case 'custom':
          return !deck.isBuiltIn;
        default:
          return true;
      }
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('词库管理'),
        actions: [
          IconButton(
            tooltip: '生词本 & 错题集',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NotebookScreen(),
                ),
              );
            },
            icon: Badge(
              isLabelVisible: store.notebookCards.isNotEmpty,
              label: Text('${store.notebookCards.length}'),
              child: const Icon(Icons.bookmarks_outlined),
            ),
          ),
          IconButton(
            tooltip: '导入 / 导出 CSV 或 JSON',
            onPressed: () => showImportExportSheet(context),
            icon: const Icon(Icons.import_export_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => triggerAppPullRefresh(context),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          children: [
          TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: '筛选我的词库内单词、词组、释义或造句...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 14),

          if (trimmed.isNotEmpty) ...[
            Text(
              '词库内匹配结果 (${matchedCards.length} 张卡片)',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 10),
            if (matchedCards.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    '我的词库内没有找到与“$_query”匹配的词条',
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                ),
              )
            else
              ...matchedCards.map((card) {
                final deck = store.deckById(card.deckId);
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            card.word,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (card.phonetic.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              card.phonetic,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 3),
                        Text(card.meaning),
                        if (deck != null)
                          Text(
                            '所属词库：${deck.name}',
                            style: TextStyle(fontSize: 11, color: cs.primary),
                          ),
                      ],
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '朗读发音',
                          icon: const Icon(Icons.volume_up_rounded),
                          onPressed: () => store.speakCardWord(card),
                        ),
                        IconButton(
                          tooltip: '编辑',
                          icon: const Icon(Icons.edit_outlined, size: 20),
                          onPressed: () => showCardFormDialog(
                            context,
                            deckId: card.deckId,
                            existing: card,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ] else ...[
            // ---- 我的词库组标题 + AI 生成词库 + 一键吸词 + 新增词库 ----
            Row(
              children: [
                Expanded(
                  child: Text(
                    '我的词库组',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => quickImportFromGeminiText(context),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.content_paste_go_rounded, size: 16),
                  label: const Text('吸词'),
                ),
                const SizedBox(width: 6),
                FilledButton.tonalIcon(
                  onPressed: () => showAiDeckGeneratorSheet(context),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('AI生成'),
                ),
                const SizedBox(width: 6),
                FilledButton.tonalIcon(
                  onPressed: () => showDeckFormDialog(context),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('新增'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterPill(
                    label: '全部 (${store.decks.length})',
                    selected: _selectedFilter == 'all',
                    onTap: () => setState(() => _selectedFilter = 'all'),
                  ),
                  _FilterPill(
                    label: '英语专栏',
                    selected: _selectedFilter == 'en',
                    onTap: () => setState(() => _selectedFilter = 'en'),
                  ),
                  _FilterPill(
                    label: '常见词组',
                    selected: _selectedFilter == 'phrases',
                    onTap: () => setState(() => _selectedFilter = 'phrases'),
                  ),
                  _FilterPill(
                    label: '日语专栏',
                    selected: _selectedFilter == 'ja',
                    onTap: () => setState(() => _selectedFilter = 'ja'),
                  ),
                  _FilterPill(
                    label: '多语种',
                    selected: _selectedFilter == 'multi',
                    onTap: () => setState(() => _selectedFilter = 'multi'),
                  ),
                  _FilterPill(
                    label: '自定义',
                    selected: _selectedFilter == 'custom',
                    onTap: () => setState(() => _selectedFilter = 'custom'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            if (filteredDecks.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    children: [
                      Icon(
                        Icons.folder_open_rounded,
                        size: 44,
                        color: cs.onSurfaceVariant,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '当前分类下暂无词库，点击右上角「新增词库」创建',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...filteredDecks.map(
                (deck) => _DeckCardItem(
                  deck: deck,
                  onDelete: () => _confirmDeleteDeck(deck),
                ),
              ),

            const SizedBox(height: 14),
            // 底部工具卡片：批量导入导出 & 生词错题本
            Card(
              color: cs.primaryContainer.withAlpha(100),
              child: ListTile(
                leading: Icon(Icons.swap_horiz_rounded, color: cs.primary),
                title: const Text(
                  '批量导入 / 导出词库',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('支持 JSON 全量备份与 CSV 表格粘贴/文件导入'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showImportExportSheet(context),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.bookmarks_rounded,
                  color: AppTheme.warningColor,
                ),
                title: Text(
                  '生词本 & 错题集 (${store.notebookCards.length} 词)',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('自动收录翻卡遗忘词、测验错题与星标生词'),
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
          ],
        ],
        ),
      ),
    );
  }
}

/// 自适应圆角胶囊筛选按钮，彻底避免 Flutter Web 下中文被裁切
class _FilterPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? cs.primary : cs.outlineVariant,
                width: selected ? 1.3 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  Icon(Icons.check_rounded, size: 15, color: cs.primary),
                  const SizedBox(width: 4),
                ],
                Text(
                  label,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? cs.onPrimaryContainer : cs.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeckCardItem extends StatelessWidget {
  final VocabDeck deck;
  final VoidCallback onDelete;

  const _DeckCardItem({required this.deck, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final total = store.cardsInDeck(deck.id).length;
    final due = store.dueCountForDeck(deck.id);
    final mastered = store.masteredCountForDeck(deck.id);
    final batchStatus = store.dailyBatchStatusForDeck(deck.id);
    final progress = total == 0 ? 0.0 : mastered / total;
    final accent = Color(deck.colorValue);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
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
          padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withAlpha(32),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      AppTheme.deckIcon(deck.iconKey),
                      color: accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                deck.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withAlpha(24),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                deck.language.label,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          deck.description.isNotEmpty
                              ? deck.description
                              : '${deck.category.label} · 共 $total 词',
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
                  const SizedBox(width: 6),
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
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: const Size(56, 34),
                    ),
                    child: Text(due > 0 ? '学 $due' : '复习'),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 20,
                    onSelected: (action) async {
                      if (action == 'edit') {
                        await showDeckFormDialog(context, existing: deck);
                      } else if (action == 'add_card') {
                        await showCardFormDialog(context, deckId: deck.id);
                      } else if (action == 'export') {
                        await showImportExportSheet(
                          context,
                          focusedDeck: deck,
                        );
                      } else if (action == 'reset') {
                        await store.resetDeckProgress(deck.id);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('已重置《${deck.name}》的学习进度'),
                            ),
                          );
                        }
                      } else if (action == 'delete') {
                        onDelete();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'add_card', child: Text('添加单词卡片')),
                      PopupMenuItem(value: 'edit', child: Text('编辑词库信息')),
                      PopupMenuItem(value: 'export', child: Text('导入 / 导出此词库')),
                      PopupMenuItem(value: 'reset', child: Text('重置学习进度')),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          '删除此词库组',
                          style: TextStyle(color: AppTheme.dangerColor),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (batchStatus != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: (batchStatus.isCompleted
                            ? AppTheme.successColor
                            : accent)
                        .withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        batchStatus.isCompleted
                            ? Icons.check_circle_rounded
                            : Icons.schedule_rounded,
                        size: 15,
                        color: batchStatus.isCompleted
                            ? AppTheme.successColor
                            : accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          batchStatus.isCompleted
                              ? '本批已完成 (${batchStatus.doneCount}/${batchStatus.totalCount}) · 明日自动更新 +${batchStatus.batchSize} 词'
                              : '每日自动更新：本批进度 ${batchStatus.doneCount}/${batchStatus.totalCount}（未学完不更新）',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: batchStatus.isCompleted
                                ? AppTheme.successColor
                                : accent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${batchStatus.releasedTotal}/${batchStatus.poolTotal}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 6,
                          backgroundColor: cs.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation<Color>(accent),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '已掌握 $mastered / $total',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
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
