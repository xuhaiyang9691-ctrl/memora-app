import 'package:flutter/material.dart';

import '../models/ai_config.dart';
import '../models/vocab_card.dart';
import '../screens/ai_settings_screen.dart';
import '../state/app_scope.dart';
import '../theme/app_theme.dart';

/// 背词卡片 / 查词页通用「✨ 问 Gemini 助记」弹窗（支持一键写入卡片记忆笔记，离线永久可见）
Future<void> showAiWordInsightSheet(
  BuildContext context, {
  required String word,
  required String meaning,
  required DeckLanguage language,
  String? existingCardId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _AiWordInsightSheet(
      word: word,
      meaning: meaning,
      language: language,
      existingCardId: existingCardId,
    ),
  );
}

class _AiWordInsightSheet extends StatefulWidget {
  final String word;
  final String meaning;
  final DeckLanguage language;
  final String? existingCardId;

  const _AiWordInsightSheet({
    required this.word,
    required this.meaning,
    required this.language,
    this.existingCardId,
  });

  @override
  State<_AiWordInsightSheet> createState() => _AiWordInsightSheetState();
}

class _AiWordInsightSheetState extends State<_AiWordInsightSheet> {
  bool _loading = true;
  String? _error;
  AiWordInsight? _insight;
  bool _savedNote = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _fetch();
    }
  }

  Future<void> _fetch() async {
    final store = AppScope.read(context);
    if (!store.aiConfig.isConfigured) {
      setState(() {
        _loading = false;
        _error = '尚未配置 Gemini API Key，点击下方按钮 30 秒完成免费配置即可使用 AI 助记。';
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await store.gemini.explainWord(
        config: store.aiConfig,
        word: widget.word,
        meaning: widget.meaning,
        language: widget.language,
      );
      if (mounted) {
        setState(() {
          _insight = res;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.toString().replaceFirst('FormatException: ', '');
        });
      }
    }
  }

  Future<void> _saveToCardNote() async {
    if (_insight == null || widget.existingCardId == null) return;
    await AppScope.read(context).appendNoteToCard(
      widget.existingCardId!,
      _insight!.toCompactNote(),
    );
    if (mounted) {
      setState(() => _savedNote = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已写入该卡片的「记忆笔记」，下次离线复习也可直接查看！')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = AppScope.read(context);
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: cs.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Gemini 助记 · ${widget.word}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (!_loading && _insight != null)
                  IconButton(
                    tooltip: '重新生成',
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    onPressed: _fetch,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 12),
                      Text('Gemini 正在为你构思联想记忆法与场景例句...'),
                    ],
                  ),
                ),
              )
            else if (_error != null)
              Card(
                color: cs.errorContainer.withAlpha(110),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _error!,
                        style: TextStyle(color: cs.onErrorContainer),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          FilledButton.icon(
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const AiSettingsScreen(),
                                ),
                              );
                              if (mounted) _fetch();
                            },
                            icon: const Icon(Icons.settings_rounded, size: 17),
                            label: const Text('去配置 Gemini Key'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: _fetch,
                            child: const Text('重试'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            else if (_insight != null) ...[
              _SectionBox(
                icon: Icons.lightbulb_rounded,
                color: AppTheme.warningColor,
                title: '10 秒联想记忆法',
                body: _insight!.memoryTip,
              ),
              if (_insight!.examples.isNotEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  color: cs.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.chat_bubble_outline_rounded,
                                size: 16, color: cs.primary),
                            const SizedBox(width: 6),
                            Text(
                              '地道场景例句',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: cs.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ..._insight!.examples.map(
                          (ex) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        ex.en,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          height: 1.4,
                                        ),
                                      ),
                                      if (ex.zh.isNotEmpty)
                                        Text(
                                          ex.zh,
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
                                  icon: const Icon(
                                    Icons.volume_up_rounded,
                                    size: 19,
                                  ),
                                  onPressed: () => store.speakText(
                                    ex.en,
                                    locale: widget.language.defaultTtsLocale,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_insight!.nuanceAndPitfalls.isNotEmpty) ...[
                const SizedBox(height: 12),
                _SectionBox(
                  icon: Icons.compare_arrows_rounded,
                  color: AppTheme.infoColor,
                  title: '近义辨析 & 避坑提醒',
                  body: _insight!.nuanceAndPitfalls,
                ),
              ],
              if (widget.existingCardId != null) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _savedNote ? null : _saveToCardNote,
                    icon: Icon(
                      _savedNote
                          ? Icons.check_circle_rounded
                          : Icons.bookmark_added_rounded,
                    ),
                    label: Text(
                      _savedNote ? '已写入记忆笔记（离线可用）' : '一键写入卡片记忆笔记（离线可看）',
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionBox extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String body;

  const _SectionBox({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(fontWeight: FontWeight.w800, color: color),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(body, style: const TextStyle(height: 1.5)),
        ],
      ),
    );
  }
}
