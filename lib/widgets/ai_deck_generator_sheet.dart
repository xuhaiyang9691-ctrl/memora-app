import 'package:flutter/material.dart';

import '../models/ai_config.dart';
import '../models/vocab_card.dart';
import '../screens/ai_settings_screen.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 词库页「✨ AI 一键生成专属词库」向导弹窗
Future<void> showAiDeckGeneratorSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _AiDeckGeneratorSheet(),
  );
}

class _AiDeckGeneratorSheet extends StatefulWidget {
  const _AiDeckGeneratorSheet();

  @override
  State<_AiDeckGeneratorSheet> createState() => _AiDeckGeneratorSheetState();
}

class _AiDeckGeneratorSheetState extends State<_AiDeckGeneratorSheet> {
  final _topicCtrl = TextEditingController();
  final _deckNameCtrl = TextEditingController();
  DeckLanguage _language = DeckLanguage.english;
  int _count = 20;
  String _difficulty = '进阶实用';

  bool _isGenerating = false;
  String? _error;
  List<AiGeneratedCardItem> _items = [];

  static const _presets = [
    ('程序员职场英语', DeckLanguage.english),
    ('出国点餐与酒店必备', DeckLanguage.english),
    ('美剧高频地道口语', DeckLanguage.english),
    ('跨境电商核心词汇', DeckLanguage.english),
    ('日本自由行必背短语', DeckLanguage.japanese),
  ];

  @override
  void dispose() {
    _topicCtrl.dispose();
    _deckNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final topic = _topicCtrl.text.trim();
    if (topic.isEmpty) {
      setState(() => _error = '请输入或点选一个想生成的词库主题');
      return;
    }

    final store = AppScope.read(context);
    if (!store.aiConfig.isConfigured) {
      setState(() => _error = '请先配置 Gemini API Key 才能使用 AI 一键生成词库');
      return;
    }

    setState(() {
      _isGenerating = true;
      _error = null;
      _items = [];
    });

    try {
      final list = await store.gemini.generateVocabDeck(
        config: store.aiConfig,
        topic: topic,
        language: _language,
        count: _count,
        difficulty: _difficulty,
      );
      if (mounted) {
        setState(() {
          _items = list;
          if (_deckNameCtrl.text.trim().isEmpty) {
            _deckNameCtrl.text = topic;
          }
          _isGenerating = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isGenerating = false;
          _error = e.toString().replaceFirst('FormatException: ', '');
        });
      }
    }
  }

  Future<void> _createDeck() async {
    final selected = _items.where((e) => e.selected).toList();
    if (selected.isEmpty) return;

    final store = AppScope.read(context);
    final name = _deckNameCtrl.text.trim().isEmpty
        ? _topicCtrl.text.trim()
        : _deckNameCtrl.text.trim();
    final res = await store.importAiCards(
      items: selected,
      newDeckName: name,
      newDeckDescription: 'Gemini AI 生成 · $_difficulty · ${selected.length} 词',
      language: _language,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '已创建词库《${res.deck.name}》并导入 ${res.addedCount} 张带音节拆分的卡片！',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final selectedCount = _items.where((e) => e.selected).length;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.86,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, color: cs.primary),
              const SizedBox(width: 8),
              const Text(
                'AI 一键生成专属词库',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _topicCtrl,
            decoration: const InputDecoration(
              labelText: '输入想背的主题或场景',
              hintText: '例如：咖啡点餐实用短语、外企面试高频表达、日本旅游...',
              prefixIcon: Icon(Icons.topic_rounded),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: _presets.map((p) {
              return Material(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    setState(() {
                      _topicCtrl.text = p.$1;
                      _deckNameCtrl.text = p.$1;
                      _language = p.$2;
                    });
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cs.outlineVariant),
                    ),
                    child: Text(
                      p.$1,
                      softWrap: false,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<DeckLanguage>(
                  initialValue: _language,
                  isDense: true,
                  decoration: const InputDecoration(labelText: '目标语种'),
                  items: const [
                    DropdownMenuItem(
                      value: DeckLanguage.english,
                      child: Text('英语'),
                    ),
                    DropdownMenuItem(
                      value: DeckLanguage.japanese,
                      child: Text('日语'),
                    ),
                    DropdownMenuItem(
                      value: DeckLanguage.french,
                      child: Text('法语'),
                    ),
                    DropdownMenuItem(
                      value: DeckLanguage.spanish,
                      child: Text('西班牙语'),
                    ),
                  ],
                  onChanged: (v) => setState(() => _language = v ?? _language),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _count,
                  isDense: true,
                  decoration: const InputDecoration(labelText: '生成词数'),
                  items: const [
                    DropdownMenuItem(value: 10, child: Text('10 词')),
                    DropdownMenuItem(value: 20, child: Text('20 词')),
                    DropdownMenuItem(value: 30, child: Text('30 词')),
                  ],
                  onChanged: (v) => setState(() => _count = v ?? 20),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _difficulty,
                  isDense: true,
                  decoration: const InputDecoration(labelText: '难度'),
                  items: const [
                    DropdownMenuItem(value: '入门基础', child: Text('入门基础')),
                    DropdownMenuItem(value: '进阶实用', child: Text('进阶实用')),
                    DropdownMenuItem(value: '高阶专业', child: Text('高阶专业')),
                  ],
                  onChanged: (v) =>
                      setState(() => _difficulty = v ?? '进阶实用'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _isGenerating ? null : _generate,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
            icon: _isGenerating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.auto_awesome_rounded),
            label: Text(
              _isGenerating ? 'Gemini 正在生成专属词库...' : '一键生成词库预览',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Card(
              color: cs.errorContainer.withAlpha(110),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _error!,
                      style: TextStyle(color: cs.onErrorContainer, fontSize: 13),
                    ),
                    if (!AppScope.read(context).aiConfig.isConfigured) ...[
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const AiSettingsScreen(),
                            ),
                          );
                        },
                        child: const Text('去配置 Gemini API Key'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (_items.isNotEmpty) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _deckNameCtrl,
              decoration: const InputDecoration(
                labelText: '新建词库名称',
                prefixIcon: Icon(Icons.folder_special_rounded),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: selectedCount == 0 ? null : _createDeck,
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.successColor,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              icon: const Icon(Icons.check_circle_rounded),
              label: Text(
                '一键创建词库（已选 $selectedCount 词，自动音节拆分）',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 10),
            ..._items.map(
              (item) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: CheckboxListTile(
                  dense: true,
                  value: item.selected,
                  onChanged: (v) => setState(() => item.selected = v ?? false),
                  title: Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.word,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (item.phonetic.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            item.phonetic,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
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
                      Text('${item.partOfSpeech} ${item.meaning}'.trim()),
                      if (item.example.isNotEmpty)
                        Text(
                          item.example,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
