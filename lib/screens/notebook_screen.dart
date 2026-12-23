import 'package:flutter/material.dart';

import '../state/app_scope.dart';
import '../theme/app_theme.dart';
import 'choice_quiz_screen.dart';
import 'flashcard_study_screen.dart';
import 'spelling_quiz_screen.dart';

/// 生词本与错题本页面：自动收录遗忘词与星标收藏词，支持一键强化复习
class NotebookScreen extends StatefulWidget {
  const NotebookScreen({super.key});

  @override
  State<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends State<NotebookScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final store = AppScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final allNotebook = store.notebookCards;

    final items = allNotebook.where((c) {
      if (_filter == 'starred') return c.isStarred;
      if (_filter == 'lapsed') return c.lapseCount > 0;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('生词本 & 错题集'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // 顶部强化训练面板
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.bookmarks_rounded,
                        color: AppTheme.warningColor,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '已收录 ${allNotebook.length} 个重点生词',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '翻卡点“忘记”、测验答错或手动点击星标的单词都会自动进入这里，方便集中攻克薄弱项。',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: allNotebook.isEmpty
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const FlashcardStudyScreen(
                                        notebookOnly: true,
                                        title: '生词本翻卡强化',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.style_rounded, size: 18),
                          label: const Text('翻卡攻坚'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: allNotebook.length < 2
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const ChoiceQuizScreen(
                                        notebookOnly: true,
                                        title: '生词本选词强化',
                                      ),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.quiz_outlined, size: 18),
                          label: const Text('选词'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: allNotebook.isEmpty
                              ? null
                              : () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (_) => const SpellingQuizScreen(
                                        notebookOnly: true,
                                        title: '生词本拼写强化',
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

          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text('全部 (${allNotebook.length})'),
                selected: _filter == 'all',
                onSelected: (_) => setState(() => _filter = 'all'),
              ),
              ChoiceChip(
                label: Text(
                  '易错词 (${allNotebook.where((c) => c.lapseCount > 0).length})',
                ),
                selected: _filter == 'lapsed',
                onSelected: (_) => setState(() => _filter = 'lapsed'),
              ),
              ChoiceChip(
                label: Text(
                  '星标收藏 (${allNotebook.where((c) => c.isStarred).length})',
                ),
                selected: _filter == 'starred',
                onSelected: (_) => setState(() => _filter = 'starred'),
              ),
            ],
          ),

          const SizedBox(height: 12),

          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 56),
              child: Column(
                children: [
                  Icon(
                    Icons.verified_rounded,
                    size: 52,
                    color: AppTheme.successColor.withAlpha(180),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '生词本目前空空如也',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '在学习时点亮星标，或答错的难题会自动收集到这里',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            )
          else
            ...items.map((card) {
              final deck = store.deckById(card.deckId);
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
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    card.word,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (card.lapseCount > 0) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.dangerColor.withAlpha(28),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '易错 ×${card.lapseCount}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.dangerColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: '朗读单词',
                            icon: const Icon(Icons.volume_up_rounded),
                            onPressed: () => store.speakCardWord(card),
                          ),
                          IconButton(
                            tooltip: '移出生词本',
                            icon: const Icon(Icons.check_circle_outline_rounded),
                            onPressed: () async {
                              await store.removeFromNotebook(card.id);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('已将“${card.word}”移出生词本'),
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
    );
  }
}
